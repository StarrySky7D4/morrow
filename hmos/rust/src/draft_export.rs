use crate::{Request, Result, draft_bridge, editor_draft, err, file_stream::FileMetadata};
use morrow_core::dispatch::HostRuntime;
use prost::Message;
use serde::Serialize;
use serde_json::json;
use sha2::{Digest, Sha256};
use std::io::{self, Write};
use zip::{
    CompressionMethod, ZipWriter,
    write::{SimpleFileOptions, StreamWriter},
};

#[derive(Serialize)]
struct Entry {
    file: String,
    bytes: u64,
    sha256: String,
}

#[derive(Serialize)]
struct Asset<'a> {
    file: String,
    id: &'a str,
    name: &'a str,
    media_type: &'a str,
    aliases: &'a [String],
    origin: u32,
}

#[derive(Serialize)]
struct RawValues<'a> {
    #[serde(flatten)]
    values: draft_bridge::Values,
    assets: Vec<Asset<'a>>,
}

struct ArchiveWriter<W> {
    inner: W,
    digest: Sha256,
    bytes: u64,
}

impl<W: Write> Write for ArchiveWriter<W> {
    fn write(&mut self, data: &[u8]) -> io::Result<usize> {
        let count = self.inner.write(data)?;
        self.digest.update(&data[..count]);
        self.bytes += count as u64;
        Ok(count)
    }

    fn flush(&mut self) -> io::Result<()> {
        self.inner.flush()
    }
}

fn current_slot(
    host: &HostRuntime,
    requested: &Request,
    generation: u64,
) -> Result<editor_draft::proto::Slot> {
    let record = editor_draft::read(host, &requested.id, &requested.draft_id)?
        .ok_or("DraftExportSnapshotChanged")?;
    let request = record.slot.request.as_ref().ok_or("DraftRequestMissing")?;
    if !record.current_active
        || record.current_generation != generation
        || request.operation_id != requested.draft_operation
        || editor_draft::request_sha256(request) != requested.draft_request_sha256
    {
        return Err("DraftExportSnapshotChanged".into());
    }
    Ok(record.slot)
}

fn options() -> SimpleFileOptions {
    SimpleFileOptions::default().compression_method(CompressionMethod::Stored)
}

fn write_entry<W: Write>(
    zip: &mut ZipWriter<StreamWriter<W>>,
    name: &str,
    data: &[u8],
) -> Result<Entry> {
    zip.start_file(name, options()).map_err(err)?;
    zip.write_all(data).map_err(err)?;
    Ok(Entry {
        file: name.into(),
        bytes: data.len() as u64,
        sha256: crate::hex(&Sha256::digest(data)),
    })
}

pub(crate) fn export_to(
    host: &HostRuntime,
    requested: &Request,
    writer: &mut impl Write,
) -> Result<FileMetadata> {
    editor_draft::identity(
        &requested.id,
        &requested.draft_id,
        &requested.draft_operation,
    )?;
    let generation = draft_bridge::number(&requested.generation)?;
    let slot = current_slot(host, requested, generation)?;
    let request = slot.request.as_ref().ok_or("DraftRequestMissing")?;
    let values = request.values.as_ref().ok_or("DraftValuesMissing")?;
    let journal = editor_draft::key(&request.card_id, &request.draft_id);
    let mut output = ArchiveWriter {
        inner: writer,
        digest: Sha256::new(),
        bytes: 0,
    };
    let mut zip = ZipWriter::new_stream(&mut output);
    let mut entries = vec![write_entry(
        &mut zip,
        "request.pb",
        &request.encode_to_vec(),
    )?];
    let mut assets = Vec::with_capacity(slot.assets.len());

    for (index, pin) in slot.assets.iter().enumerate() {
        let name = format!("asset-{index}.bin");
        let selection = pin.selection.as_ref().ok_or("DraftAssetSelectionMissing")?;
        zip.start_file(&name, options()).map_err(err)?;
        let info = editor_draft::verify_pin(host, &journal, pin, &mut zip)?;
        entries.push(Entry {
            file: name.clone(),
            bytes: info.byte_length,
            sha256: crate::hex(&info.sha256),
        });
        assets.push(Asset {
            file: name,
            id: &selection.asset_id,
            name: &pin.display_name,
            media_type: &pin.media_type,
            aliases: &selection.aliases,
            origin: selection.origin,
        });
    }

    let raw = serde_json::to_vec_pretty(&RawValues {
        values: values.into(),
        assets,
    })
    .map_err(err)?;
    entries.push(write_entry(&mut zip, "raw-values.json", &raw)?);
    // Recheck the live generation after streaming all pins. A partial archive
    // never receives the complete manifest or a successful export receipt.
    current_slot(host, requested, generation)?;
    let manifest = serde_json::to_vec_pretty(&json!({
        "schema": 1,
        "complete": true,
        "read_only_recovery_copy": true,
        "request_format": "morrow.workbench.editor_draft.v1.WriteRequest/protobuf",
        "card_id": request.card_id,
        "draft_id": request.draft_id,
        "generation": generation.to_string(),
        "save_operation": request.operation_id,
        "request_sha256": requested.draft_request_sha256,
        "absence_proves_rollback": false,
        "files": entries,
    }))
    .map_err(err)?;
    write_entry(&mut zip, "manifest.json", &manifest)?;
    zip.finish().map_err(err)?;
    output.flush().map_err(err)?;
    Ok(FileMetadata::new(output.bytes, &output.digest.finalize()))
}
