//! Studio preference transfers, fonts and locale.
use super::{Result, WorkbenchState, text, wire};
use sha2::{Digest, Sha256};

pub(super) fn handle(
    host: &mut WorkbenchState,
    action: wire::Action,
    r: wire::request::Reader<'_>,
    mut out: wire::response::Builder<'_>,
) -> Result<()> {
    match action {
        wire::Action::ReadUiFont | wire::Action::SaveUiFont => {
            let (font, revision) = if action == wire::Action::SaveUiFont {
                let value = r.get_ui_font()?;
                let font = crate::ui_preferences::FontPreference {
                    family: text(value.get_family())?,
                    asset: text(value.get_asset())?,
                    name: text(value.get_name())?,
                };
                let revision =
                    host.save_ui_font(&text(r.get_operation())?, r.get_revision(), &font)?;
                (font, revision)
            } else {
                host.read_ui_font()?
            };
            out.set_revision(revision);
            let mut value = out.reborrow().init_ui_font();
            value.set_family(&font.family);
            value.set_asset(&font.asset);
            value.set_name(&font.name);
        }
        wire::Action::ReadUiLocale => {
            let (locale, revision) = host.read_ui_locale()?;
            out.set_payload(locale.as_bytes());
            out.set_revision(revision);
        }
        wire::Action::SaveUiLocale => {
            let locale = std::str::from_utf8(r.get_payload()?)?;
            let revision =
                host.save_ui_locale(&text(r.get_operation())?, r.get_revision(), locale)?;
            out.set_payload(locale.as_bytes());
            out.set_revision(revision);
        }
        wire::Action::ReadPreferences => {
            if let Some(bytes) = host.read_preferences()? {
                let part = host.transfers.open(bytes, crate::now(host.start))?;
                write_chunk(out.reborrow(), &part);
            }
        }
        wire::Action::PendingPreferences => {
            if let Some((operation, bytes)) = host.pending_preferences()? {
                let part = host.transfers.open(bytes, crate::now(host.start))?;
                write_chunk(out.reborrow(), &part);
                out.set_preferences_operation(operation.as_str());
                out.set_preferences_committed(host.preferences_proposal_committed()?);
                out.set_preferences_conflict(host.preferences_proposal_conflict()?);
            }
        }
        wire::Action::AcknowledgePreferences => {
            host.acknowledge_preferences(&text(r.get_operation())?, r.get_sha256()?)?;
        }
        wire::Action::AbandonPreferences => {
            host.abandon_preferences(&text(r.get_operation())?, r.get_sha256()?)?;
        }
        wire::Action::ReadPreferencesPart => {
            let part = host.transfers.read(
                &text(r.get_transfer())?,
                r.get_offset(),
                crate::now(host.start),
            )?;
            write_chunk(out.reborrow(), &part);
        }
        wire::Action::BeginPreferences => {
            host.prepare_preferences_write()?;
            let token = host.transfers.begin(
                text(r.get_operation())?,
                r.get_total_length(),
                r.get_sha256()?,
                crate::now(host.start),
            )?;
            out.set_transfer(token.as_str());
        }
        wire::Action::AppendPreferences => {
            let token = text(r.get_transfer())?;
            let offset = host.transfers.append(
                &token,
                r.get_offset(),
                r.get_payload()?,
                crate::now(host.start),
            )?;
            out.set_transfer(token.as_str());
            out.set_offset(offset as u64);
        }
        wire::Action::FinishPreferences => {
            let token = text(r.get_transfer())?;
            let (operation, bytes) = host.transfers.finish(&token, crate::now(host.start))?;
            let bytes = host.submit_preferences(&operation, bytes)?;
            // A committed result is acknowledged by its full digest; download is a separate snapshot.
            out.set_sha256(&Sha256::digest(&bytes));
            out.set_total_length(bytes.len() as u64);
        }
        wire::Action::AbortPreferences => {
            host.transfers.abort(&text(r.get_transfer())?);
        }
        wire::Action::SavePreferences => {
            // Retain the small-message route for internal callers only.
            let input = r.get_payload()?;
            if input.len() > 65536 {
                return Err("inline preferences budget".into());
            }
            out.set_payload(&host.submit_preferences(&text(r.get_operation())?, input.to_vec())?);
        }
        _ => return Err("unexpected preferences action".into()),
    }
    Ok(())
}

fn write_chunk(mut out: wire::response::Builder<'_>, part: &crate::transfer::Chunk) {
    out.set_transfer(part.token.as_str());
    out.set_offset(part.offset as u64);
    out.set_total_length(part.total as u64);
    out.set_sha256(&part.sha);
    out.set_payload(&part.bytes);
}
