//! The optional timestamp belongs to the outer Core card. The frozen Core
//! summary does not expose it, so read just field 11 of content.proto.
use crate::{Result, draft_bridge, err};
use morrow_core::content::CardRecord;
use prost::Message;
use serde::{Deserialize, Deserializer, Serialize, Serializer, de::Error};

#[derive(Message)]
struct CardMetadata {
    #[prost(int64, optional, tag = "11")]
    created_at_unix_ms: Option<i64>,
}

#[derive(Clone, Copy, Debug)]
pub(crate) struct CreationTime(i64);

impl CreationTime {
    const MAX_MS: i64 = 253_402_300_799_999;

    // Missing is the historical wire. An explicit null, a JSON number or a
    // noncanonical decimal must never be treated as an omitted field.
    pub(crate) fn supplied<'de, D: Deserializer<'de>>(
        input: D,
    ) -> std::result::Result<Option<Self>, D::Error> {
        let raw = String::deserialize(input)?;
        let ms = draft_bridge::number(&raw).map_err(D::Error::custom)?;
        if !(1..=Self::MAX_MS as u64).contains(&ms) {
            return Err(D::Error::custom("Invalid card creation time"));
        }
        Ok(Some(Self(ms as i64)))
    }

    pub(crate) fn read(encoded_card: &[u8]) -> Option<Self> {
        CardMetadata::decode(encoded_card)
            .ok()?
            .created_at_unix_ms
            .filter(|ms| (1..=Self::MAX_MS).contains(ms))
            .map(Self)
    }

    // Only used on the newly constructed card before hashing the command.
    // Append the field to the complete record, never re-encode the partial view.
    pub(crate) fn stamp_new(self, card: CardRecord) -> Result<CardRecord> {
        let mut bytes = card.encode();
        if CardMetadata::decode(bytes.as_slice())
            .map_err(err)?
            .created_at_unix_ms
            .is_some()
        {
            return Err("CardAlreadyTimestamped".into());
        }
        CardMetadata {
            created_at_unix_ms: Some(self.0),
        }
        .encode(&mut bytes)
        .map_err(err)?;
        CardRecord::decode(&bytes).map_err(err)
    }
}

impl Serialize for CreationTime {
    fn serialize<S: Serializer>(&self, serializer: S) -> std::result::Result<S::Ok, S::Error> {
        serializer.collect_str(&self.0)
    }
}
