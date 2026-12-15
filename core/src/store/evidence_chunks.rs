//! Physical chunk sharing, never a new evidence identity or a runtime grant.
//! All writes are part of the caller's content/migration transaction.
use super::{boundary, sql};
use crate::{
    Error, Result, envelope,
    task_evidence::{self, Evidence, EvidenceDecoder},
};
use prost::{
    Message,
    encoding::{DecodeContext, WireType, decode_key, decode_varint, skip_field},
};
use rusqlite::{Connection, OptionalExtension, params};
use sha2::{Digest, Sha256};
#[cfg(not(target_arch = "wasm32"))]
mod pipeline;
mod reuse;
mod proto {
    include!(concat!(env!("OUT_DIR"), "/morrow.evidence_storage.v1.rs"));
}
pub(super) const CHUNK_BYTES: usize = 32 * 1024;
const MAX_CHUNKS: usize = task_evidence::MAX_CONTAINER_BYTES.div_ceil(CHUNK_BYTES);
const MAX_RECIPE_RAW: usize = 64 * 1024;
const MAX_RECIPE_CONTAINER: usize = MAX_RECIPE_RAW + MAX_RECIPE_RAW / 255 + 128;
const MAX_CHUNK_RAW: usize = CHUNK_BYTES + 256;
const MAX_CHUNK_CONTAINER: usize = MAX_CHUNK_RAW + MAX_CHUNK_RAW / 255 + 128;
const RECIPE_MAGIC: &[u8; 8] = b"MORROWQ1";
const CHUNK_MAGIC: &[u8; 8] = b"MORROWH1";
pub(super) const SCHEMA: &str = "
CREATE TABLE evidence_chunks (digest BLOB PRIMARY KEY CHECK(length(digest)=32), payload BLOB NOT NULL) STRICT;
CREATE TABLE task_evidence_chunks (evidence_digest BLOB NOT NULL REFERENCES task_evidence(digest), ordinal INTEGER NOT NULL CHECK(ordinal>=0), digest BLOB NOT NULL REFERENCES evidence_chunks(digest), PRIMARY KEY(evidence_digest,ordinal)) STRICT;
CREATE INDEX task_evidence_chunks_digest ON task_evidence_chunks(digest);";
fn invalid<T>(_: T) -> Error {
    Error::Invalid("evidence physical protobuf")
}
fn transaction(connection: &Connection) -> Result<()> {
    if connection.is_autocommit() {
        return Err(Error::Invalid("evidence chunks require transaction"));
    }
    Ok(())
}
fn digest(bytes: &[u8]) -> Result<[u8; 32]> {
    bytes.try_into().map_err(|_| Error::Integrity)
}
// A Chunk has at most one opaque payload. The other fields may precede
// or follow it. With no payload, prost still sees the entire message.
struct ChunkParts<'a> {
    before: &'a [u8],
    payload: &'a [u8],
    after: &'a [u8],
}

// No nested messages. Check spans/counts/wire types and duplicate known fields before prost allocates.
fn preflight(input: &[u8], recipe: bool) -> Result<ChunkParts<'_>> {
    let mut raw = input;
    let mut parts = ChunkParts {
        before: input,
        payload: &[],
        after: &[],
    };
    let mut count = 0usize;
    let mut chunks = 0usize;
    let mut seen = 0u8;
    while !raw.is_empty() {
        count += 1;
        if count > MAX_CHUNKS + 32 {
            return Err(Error::Limit);
        }
        let start = input.len() - raw.len();
        let (field, wire) = decode_key(&mut raw).map_err(invalid)?;
        let known = field <= if recipe { 5 } else { 3 };
        if known {
            if recipe && field == 5 {
                chunks += 1;
                if chunks > MAX_CHUNKS {
                    return Err(Error::Limit);
                }
            } else {
                let bit = 1u8 << field;
                if seen & bit != 0 {
                    return Err(Error::Invalid("duplicate physical field"));
                }
                seen |= bit;
            }
            let expected = if field == 1 || recipe && field == 4 {
                WireType::Varint
            } else {
                WireType::LengthDelimited
            };
            if wire != expected {
                return Err(Error::Invalid("physical wire type"));
            }
        }
        match wire {
            WireType::Varint => {
                let value = decode_varint(&mut raw).map_err(invalid)?;
                if known && field == 1 && value != 1 {
                    return Err(Error::UnsupportedVersion);
                }
                if recipe && field == 4 && value > task_evidence::MAX_CONTAINER_BYTES as u64 {
                    return Err(Error::Limit);
                }
            }
            WireType::LengthDelimited => {
                let length = usize::try_from(decode_varint(&mut raw).map_err(invalid)?)
                    .map_err(|_| Error::Limit)?;
                let limit = if known {
                    if !recipe && field == 3 {
                        CHUNK_BYTES
                    } else {
                        32
                    }
                } else {
                    MAX_RECIPE_RAW.max(MAX_CHUNK_RAW)
                };
                if length > limit {
                    return Err(Error::Limit);
                }
                if length > raw.len() {
                    return Err(Error::Invalid("physical field length"));
                }
                if !recipe && field == 3 {
                    parts = ChunkParts {
                        before: &input[..start],
                        payload: &raw[..length],
                        after: &raw[length..],
                    };
                }
                raw = &raw[length..];
            }
            WireType::StartGroup | WireType::EndGroup => {
                return Err(Error::Invalid("physical protobuf group"));
            }
            _ => skip_field(wire, field, &mut raw, DecodeContext::default()).map_err(invalid)?,
        }
    }
    Ok(parts)
}
// Lazily prepare in the same order as the physical reads, including for
// empty scans and malformed recipes. Each statement stays on the SQL owner
// and every use binds all parameters. Returning it to SQLite's statement
// cache only once per scan avoids allocating a new cache key for each row.
#[derive(Default)]
struct Reads<'db> {
    recipes: Option<rusqlite::CachedStatement<'db>>,
    positions: Option<rusqlite::CachedStatement<'db>>,
    chunks: Option<rusqlite::CachedStatement<'db>>,
}

fn statement<'s, 'db>(
    connection: &'db Connection,
    slot: &'s mut Option<rusqlite::CachedStatement<'db>>,
    query: &'static str,
) -> Result<&'s mut rusqlite::CachedStatement<'db>> {
    Ok(match slot {
        Some(current) => current,
        None => slot.insert(sql(connection.prepare_cached(query))?),
    })
}

fn bounded_payload<'db, T>(
    connection: &'db Connection,
    slot: &mut Option<rusqlite::CachedStatement<'db>>,
    query: &'static str,
    id: [u8; 32],
    limit: usize,
    decode: impl FnOnce(&[u8]) -> Result<T>,
) -> Result<Option<T>> {
    // Borrow the SQLite blob only for this row. Keep decode failures out
    // of the SQLite error mapping.
    sql(statement(connection, slot, query)?
        .query_row(params![id.as_slice(), limit as i64], |r| {
            let value = r.get_ref(0)?;
            if matches!(value, rusqlite::types::ValueRef::Null) {
                return Ok(Err(Error::Limit));
            }
            let raw = value.as_blob()?;
            if raw.len() > limit {
                return Ok(Err(Error::Limit));
            }
            Ok(decode(raw))
        })
        .optional())?
    .transpose()
}
fn chunk<'a>(
    connection: &Connection,
    id: [u8; 32],
    buffer: &'a mut Vec<u8>,
) -> Result<Option<&'a [u8]>> {
    read_chunk(connection, &mut None, id, buffer)
}
fn read_chunk<'a, 'db>(
    connection: &'db Connection,
    slot: &mut Option<rusqlite::CachedStatement<'db>>,
    id: [u8; 32],
    buffer: &'a mut Vec<u8>,
) -> Result<Option<&'a [u8]>> {
    let Some((raw, _)) = bounded_payload(
        connection,
        slot,
        "SELECT CASE WHEN length(payload)<=?2 THEN payload ELSE NULL END FROM evidence_chunks WHERE digest=?1",
        id,
        MAX_CHUNK_CONTAINER,
        |bytes| {
            envelope::unpack_reusing(
                CHUNK_MAGIC,
                bytes,
                MAX_CHUNK_RAW,
                None,
                std::mem::take(buffer),
            )
        },
    )?
    else {
        return Ok(None);
    };
    *buffer = raw;
    let parts = preflight(buffer, false)?;
    let mut value = proto::Chunk::decode(parts.before).map_err(invalid)?;
    value.merge(parts.after).map_err(invalid)?;
    if value.schema_version != 1 {
        return Err(Error::UnsupportedVersion);
    }
    if parts.payload.is_empty() || parts.payload.len() > CHUNK_BYTES {
        return Err(Error::Limit);
    }
    if digest(&value.sha256)? != id || Sha256::digest(parts.payload).as_slice() != id {
        return Err(Error::Integrity);
    }
    Ok(Some(parts.payload))
}
fn recipe(bytes: &[u8], id: [u8; 32]) -> Result<proto::Recipe> {
    let raw = envelope::unpack(RECIPE_MAGIC, bytes, MAX_RECIPE_RAW)?;
    preflight(&raw, true)?;
    // Prost splits Bytes for each repeated digest. A slice would first
    // allocate a temporary copy of every field before filling its Vec.
    let value = proto::Recipe::decode(prost::bytes::Bytes::from(raw)).map_err(invalid)?;
    if value.schema_version != 1 {
        return Err(Error::UnsupportedVersion);
    }
    if digest(&value.evidence_sha256)? != id {
        return Err(Error::Integrity);
    }
    digest(&value.container_sha256)?;
    let length = usize::try_from(value.container_length).map_err(|_| Error::Limit)?;
    if length == 0
        || length > task_evidence::MAX_CONTAINER_BYTES
        || value.chunk_sha256.len() > MAX_CHUNKS
        || value.chunk_sha256.len() != length.div_ceil(CHUNK_BYTES)
    {
        return Err(Error::Limit);
    }
    for id in &value.chunk_sha256 {
        digest(id)?;
    }
    Ok(value)
}
pub(super) fn read(connection: &Connection, id: [u8; 32]) -> Result<Option<Evidence>> {
    let Some(container) = read_container(connection, id, None)? else {
        return Ok(None);
    };
    let version: i64 = sql(connection.query_row("PRAGMA user_version", [], |r| r.get(0)))?;
    decode_container(&container, id, version, &mut EvidenceDecoder::default()).map(Some)
}
// Retain at most 2 MiB of verified payloads in a single read transaction.
// Every recipe still checks the ordinal, expected digest and length of each
// position and the digest of its complete reconstructed container.
const MAX_VERIFIED_CHUNKS: usize = 64;
type VerifiedChunks = std::collections::HashMap<[u8; 32], Box<[u8]>>;

fn stable_chunks(connection: &Connection) -> bool {
    // Do not memoize rows from views, virtual tables or shadowing temp objects.
    !connection.is_autocommit()
        && connection
            .query_row(
                "SELECT count(*)=1 AND min(schema='main' AND type='table' AND strict=1)
             AND NOT EXISTS(SELECT 1 FROM main.sqlite_schema WHERE name='pragma_table_list' COLLATE NOCASE)
             AND NOT EXISTS(SELECT 1 FROM temp.sqlite_schema WHERE name='pragma_table_list' COLLATE NOCASE)
             FROM pragma_table_list WHERE schema IN ('main','temp')
             AND name COLLATE NOCASE='evidence_chunks'",
                [],
                |row| row.get::<_, bool>(0),
            )
            .unwrap_or(false)
}

// The database owner alone reads and verifies physical chunks in its transaction.
// Only the resulting owned bytes can be handed to a computation worker.
fn read_container(
    connection: &Connection,
    id: [u8; 32],
    verified: Option<&mut VerifiedChunks>,
) -> Result<Option<Vec<u8>>> {
    assemble(
        connection,
        &mut Reads::default(),
        id,
        verified,
        &mut reuse::Scratch::default(),
        &mut Vec::new(),
    )?
    .map(Assembled::check)
    .transpose()
}

// Only assembly runs on the database thread. No decode can start until
// the complete container is compared with the recipe's digest.
struct Assembled {
    id: [u8; 32],
    bytes: Vec<u8>,
    expected: [u8; 32],
}

impl Assembled {
    fn check_digest(&self) -> Result<()> {
        if Sha256::digest(&self.bytes).as_slice() != self.expected {
            return Err(Error::Integrity);
        }
        Ok(())
    }

    fn check(self) -> Result<Vec<u8>> {
        self.check_digest()?;
        Ok(self.bytes)
    }

    #[cfg(not(target_arch = "wasm32"))]
    fn scan(&self, version: i64, decoder: &mut EvidenceDecoder) -> Result<Checked> {
        self.check_digest()?;
        Ok(Checked {
            id: self.id,
            cost: scan_cost(&self.bytes, self.id, version, decoder),
        })
    }
}

fn assemble<'db>(
    connection: &'db Connection,
    reads: &mut Reads<'db>,
    id: [u8; 32],
    mut verified: Option<&mut VerifiedChunks>,
    scratch: &mut reuse::Scratch,
    chunk_raw: &mut Vec<u8>,
) -> Result<Option<Assembled>> {
    let Some(recipe) = bounded_payload(
        connection,
        &mut reads.recipes,
        "SELECT CASE WHEN length(payload)<=?2 THEN payload ELSE NULL END FROM task_evidence WHERE digest=?1",
        id,
        MAX_RECIPE_CONTAINER,
        |bytes| recipe(bytes, id),
    )?
    else {
        return Ok(None);
    };
    let positions = statement(
        connection,
        &mut reads.positions,
        "SELECT ordinal,digest FROM task_evidence_chunks WHERE evidence_digest=?1 ORDER BY ordinal",
    )?;
    let mut rows = sql(positions.query([id.as_slice()]))?;
    let mut count = 0usize;
    scratch.begin(recipe.container_length as usize);
    while let Some(row) = sql(rows.next())? {
        let ordinal: i64 = sql(row.get(0))?;
        let id = sql(row.get_ref(1))?
            .as_blob()
            .map_err(|_| Error::Integrity)?;
        if count >= recipe.chunk_sha256.len()
            || ordinal != count as i64
            || id != recipe.chunk_sha256[count]
        {
            return Err(Error::Integrity);
        }
        let key = digest(id)?;
        if let Some(bytes) = verified.as_deref().and_then(|cache| cache.get(&key)) {
            scratch.put(count, Some(key), bytes)?;
            count += 1;
            continue;
        }
        let bytes =
            read_chunk(connection, &mut reads.chunks, key, chunk_raw)?.ok_or(Error::Integrity)?;
        if let Some(cache) = verified.as_deref_mut()
            && cache.len() < MAX_VERIFIED_CHUNKS
        {
            scratch.put(count, Some(key), bytes)?;
            cache.insert(key, Box::from(bytes));
        } else {
            scratch.put(count, None, bytes)?;
        }
        count += 1;
    }
    if count != recipe.chunk_sha256.len() {
        return Err(Error::Integrity);
    }
    Ok(Some(Assembled {
        id,
        bytes: scratch.finish()?,
        expected: digest(&recipe.container_sha256)?,
    }))
}
fn decode_container(
    container: &[u8],
    id: [u8; 32],
    version: i64,
    decoder: &mut EvidenceDecoder,
) -> Result<Evidence> {
    let evidence = decoder.decode(container, id)?;
    check_version(
        version,
        evidence.data().schema_version,
        evidence.data().batch.as_ref().map_or(0, |b| b.intent.len()),
    )?;
    Ok(evidence)
}
fn check_version(version: i64, schema: u32, intent_bytes: usize) -> Result<()> {
    if version < 9 && schema != task_evidence::VERSION {
        return Err(Error::UnsupportedVersion);
    }
    if version < 10 && intent_bytes > task_evidence::MAX_LEGACY_BATCH_INTENT_BYTES {
        return Err(Error::UnsupportedVersion);
    }
    Ok(())
}
fn write(connection: &Connection, evidence: &Evidence, replace: bool) -> Result<()> {
    transaction(connection)?;
    let id = evidence.digest();
    let pieces = evidence.container().chunks(CHUNK_BYTES);
    let recipe = proto::Recipe {
        schema_version: 1,
        evidence_sha256: id.to_vec(),
        container_sha256: Sha256::digest(evidence.container()).to_vec(),
        container_length: evidence.container().len() as u64,
        chunk_sha256: pieces.clone().map(|p| Sha256::digest(p).to_vec()).collect(),
    };
    if recipe.encoded_len() > MAX_RECIPE_RAW || recipe.chunk_sha256.len() > MAX_CHUNKS {
        return Err(Error::Limit);
    }
    let raw = envelope::pack(RECIPE_MAGIC, &recipe.encode_to_vec(), MAX_RECIPE_RAW)?;
    if replace {
        if sql(connection.execute(
            "UPDATE task_evidence SET payload=?2 WHERE digest=?1",
            params![id.as_slice(), raw],
        ))? != 1
        {
            return Err(Error::Integrity);
        }
    } else {
        let exists: bool = sql(connection.query_row(
            "SELECT EXISTS(SELECT 1 FROM task_evidence WHERE digest=?1)",
            [id.as_slice()],
            |r| r.get(0),
        ))?;
        if exists {
            return Err(Error::Integrity);
        }
        sql(connection.execute(
            "INSERT INTO task_evidence(digest,payload) VALUES(?1,?2)",
            params![id.as_slice(), raw],
        ))?;
    }
    let mut chunk_raw = Vec::new();
    for (ordinal, piece) in pieces.enumerate() {
        let chunk_id: [u8; 32] = Sha256::digest(piece).into();
        if let Some(previous) = chunk(connection, chunk_id, &mut chunk_raw)? {
            let referenced: bool = sql(connection.query_row(
                "SELECT EXISTS(SELECT 1 FROM task_evidence_chunks WHERE digest=?1)",
                [chunk_id.as_slice()],
                |r| r.get(0),
            ))?;
            if !referenced || previous != piece {
                return Err(Error::Integrity);
            }
        } else {
            let chunk = proto::Chunk {
                schema_version: 1,
                sha256: chunk_id.to_vec(),
                payload: piece.to_vec(),
            };
            let raw = envelope::pack(CHUNK_MAGIC, &chunk.encode_to_vec(), MAX_CHUNK_RAW)?;
            sql(connection.execute(
                "INSERT INTO evidence_chunks(digest,payload) VALUES(?1,?2)",
                params![chunk_id.as_slice(), raw],
            ))?;
        }
        sql(connection.execute(
            "INSERT INTO task_evidence_chunks(evidence_digest,ordinal,digest) VALUES(?1,?2,?3)",
            params![id.as_slice(), ordinal as i64, chunk_id.as_slice()],
        ))?;
    }
    boundary("after-evidence-chunks");
    Ok(())
}
pub(super) fn insert(connection: &Connection, evidence: &Evidence) -> Result<()> {
    write(connection, evidence, false)
}
pub(super) fn verify_schema(connection: &Connection) -> Result<()> {
    let version: i64 = sql(connection.query_row("PRAGMA user_version", [], |r| r.get(0)))?;
    let count:i64=sql(connection.query_row("SELECT count(*) FROM sqlite_schema WHERE name IN ('evidence_chunks','task_evidence_chunks','task_evidence_chunks_digest')",[],|r|r.get(0)))?;
    if version < 8 && count != 0 || version >= 8 && count != 3 {
        return Err(Error::Integrity);
    }
    Ok(())
}
const CHECK_ALL_LINKS: &str = "SELECT count(*) FROM task_evidence_chunks c
     LEFT JOIN task_evidence e ON c.evidence_digest=e.digest
     LEFT JOIN evidence_chunks p ON c.digest=p.digest
     WHERE e.digest IS NULL OR p.digest IS NULL";

// A missing parent makes every occurrence of that BLOB key invalid. Check
// both sets of distinct keys through their covering indexes. Only zero versus
// nonzero is significant. This never replaces the per-position checks in
// assemble, the orphan check below, or the database-wide foreign key check.
#[cfg(not(target_arch = "wasm32"))]
const CHECK_DISTINCT_LINKS: &str = "SELECT
    (SELECT count(*) FROM (SELECT DISTINCT evidence_digest FROM task_evidence_chunks) c
      LEFT JOIN task_evidence e ON c.evidence_digest=e.digest WHERE e.digest IS NULL)
  + (SELECT count(*) FROM (SELECT DISTINCT digest FROM task_evidence_chunks) c
      LEFT JOIN evidence_chunks p ON c.digest=p.digest WHERE p.digest IS NULL)";

#[cfg(not(target_arch = "wasm32"))]
fn indexed_links(connection: &Connection) -> Result<bool> {
    // Preserve the original query for legacy layouts, non-BLOB comparison
    // rules, views, missing indexes and temp shadows. A schema spelling
    // difference only disables the optimization.
    if connection.is_autocommit() {
        return Ok(false);
    }
    if !pipeline::stable_tables(connection) {
        // A failed metadata query may have ended our transaction. Never
        // start the fallback scan on another snapshot in that case.
        transaction(connection)?;
        return Ok(false);
    }
    let ddl = |prefix: &str| {
        SCHEMA
            .split(';')
            .map(str::trim)
            .find(|s| s.starts_with(prefix))
    };
    let (Some(table), Some(index)) = (
        ddl("CREATE TABLE task_evidence_chunks "),
        ddl("CREATE INDEX task_evidence_chunks_digest "),
    ) else {
        return Ok(false);
    };
    sql(connection.query_row(
        "SELECT count(*)=2 FROM main.sqlite_schema WHERE
         (type='table' AND name='task_evidence_chunks' AND sql=?1) OR
         (type='index' AND name='task_evidence_chunks_digest' AND sql=?2)",
        [table, index],
        |row| row.get(0),
    ))
}

pub(super) fn verify(connection: &Connection, visit: impl FnMut([u8; 32], usize)) -> Result<()> {
    let check = CHECK_ALL_LINKS;
    #[cfg(not(target_arch = "wasm32"))]
    let check = if indexed_links(connection)? {
        CHECK_DISTINCT_LINKS
    } else {
        check
    };
    let invalid: i64 = sql(connection.query_row(check, [], |r| r.get(0)))?;
    if invalid != 0 {
        return Err(Error::Integrity);
    }
    let orphan:i64=sql(connection.query_row("SELECT count(*) FROM evidence_chunks c WHERE NOT EXISTS(SELECT 1 FROM task_evidence_chunks r WHERE r.digest=c.digest)",[],|r|r.get(0)))?;
    if orphan != 0 {
        return Err(Error::Integrity);
    }
    let version: i64 = sql(connection.query_row("PRAGMA user_version", [], |r| r.get(0)))?;
    // Small libraries and Web retain the sequential path. On larger systems
    // the SQL owner can read ahead up to two more pairs during this immutable scan.
    #[cfg(not(target_arch = "wasm32"))]
    let batch_size = {
        let count: i64 =
            sql(connection.query_row("SELECT count(*) FROM task_evidence", [], |r| r.get(0)))?;
        let cpus = std::thread::available_parallelism().map_or(1, |n| n.get());
        let eligible = count >= 128 && cpus >= 5 && version == super::SCHEMA_VERSION;
        let active = !connection.is_autocommit();
        let parallel = eligible && active && pipeline::stable_tables(connection);
        if eligible && active {
            // A metadata failure must not switch the serial fallback to a new snapshot.
            transaction(connection)?;
        }
        if parallel {
            let mut visit = visit;
            return scan_rows(connection, |next, unchanged| {
                if let Some(outcome) =
                    pipeline::run(cpus, version, &mut *next, unchanged, &mut visit)
                {
                    return outcome;
                }
                // Thread startup failed before the first row was requested.
                with_verifier(version, 2, |v| v.scan_pairs(next, &mut visit))
            });
        }
        if count >= 8 && cpus >= 2 { 2 } else { 1 }
    };
    #[cfg(target_arch = "wasm32")]
    let batch_size = 1;
    with_verifier(version, batch_size, |verifier| {
        verify_rows(connection, verifier, visit)
    })
}

type NextRow<'a> = dyn FnMut(&mut reuse::Scratch) -> Result<Option<Assembled>> + 'a;

fn verify_rows(
    connection: &Connection,
    verifier: &mut BatchVerifier,
    mut visit: impl FnMut([u8; 32], usize),
) -> Result<()> {
    scan_rows(connection, |next, _| verifier.scan_pairs(next, &mut visit))
}

fn scan_rows(
    connection: &Connection,
    scan: impl FnOnce(&mut NextRow<'_>, &dyn Fn() -> Result<()>) -> Result<()>,
) -> Result<()> {
    let mut verified = VerifiedChunks::new();
    // The SQL owner consumes each verified payload before reading another.
    // Retain just one MAX_CHUNK_RAW buffer across all lanes in this scan.
    let mut chunk_raw = Vec::new();
    let changes = connection.total_changes();
    let active = !connection.is_autocommit();
    let memoize = stable_chunks(connection);
    if active {
        transaction(connection)?;
    }
    let mut reads = Reads::default();
    let mut statement = sql(connection.prepare("SELECT digest FROM task_evidence"))?;
    let mut rows = sql(statement.query([]))?;
    let unchanged = || {
        if (active && connection.is_autocommit())
            || (memoize && connection.total_changes() != changes)
        {
            return Err(Error::Integrity);
        }
        Ok(())
    };
    let mut next = |scratch: &mut reuse::Scratch| -> Result<Option<Assembled>> {
        let Some(row) = sql(rows.next())? else {
            return Ok(None);
        };
        let id = digest(
            sql(row.get_ref(0))?
                .as_blob()
                .map_err(|_| Error::Integrity)?,
        )?;
        unchanged()?;
        let cache = memoize.then_some(&mut verified);
        let assembled = assemble(connection, &mut reads, id, cache, scratch, &mut chunk_raw)?
            .ok_or(Error::Integrity)?;
        Ok(Some(assembled))
    };
    scan(&mut next, &unchanged)?;
    unchanged()
}

// A physical error in either row precedes both decode errors, exactly
// as when both containers were checked before starting either decoder.
struct Checked {
    id: [u8; 32],
    cost: Result<usize>,
}

struct BatchVerifier {
    version: i64,
    batch_size: usize,
    local: EvidenceDecoder,
    #[cfg(not(target_arch = "wasm32"))]
    worker: Option<Worker>,
}

#[cfg(not(target_arch = "wasm32"))]
struct Worker {
    input: std::sync::mpsc::SyncSender<Assembled>,
    output: std::sync::mpsc::Receiver<Result<Checked>>,
    #[cfg(test)]
    requests: usize,
}

fn scan_cost(
    container: &[u8],
    id: [u8; 32],
    version: i64,
    decoder: &mut EvidenceDecoder,
) -> Result<usize> {
    let scan = decoder.scan(container, id)?;
    check_version(version, scan.version, scan.intent_bytes)?;
    Ok(scan.cost)
}

fn with_verifier<T>(
    version: i64,
    batch_size: usize,
    scan: impl FnOnce(&mut BatchVerifier) -> Result<T>,
) -> Result<T> {
    let serial = || BatchVerifier {
        version,
        batch_size,
        local: EvidenceDecoder::default(),
        #[cfg(not(target_arch = "wasm32"))]
        worker: None,
    };
    #[cfg(not(target_arch = "wasm32"))]
    if batch_size == 2 {
        return std::thread::scope(|scope| {
            // Move one owned container, never a database handle. Neither lane
            // can queue a subsequent pair behind an unconsumed result.
            let (input, jobs) = std::sync::mpsc::sync_channel::<Assembled>(0);
            let (results, output) = std::sync::mpsc::sync_channel(0);
            let worker = std::thread::Builder::new()
                .name("evidence-check".into())
                .spawn_scoped(scope, move || {
                    let mut decoder = EvidenceDecoder::default();
                    while let Ok(first) = jobs.recv() {
                        let result = first.scan(version, &mut decoder);
                        if results.send(result).is_err() {
                            break;
                        }
                    }
                });
            let Ok(worker) = worker else {
                // Keep the same pair boundaries and error ordering even here.
                return scan(&mut serial());
            };
            // Both endpoints drop before join, even on an early return or
            // unwind. This releases a worker waiting for either send or recv.
            let outcome = {
                let mut verifier = BatchVerifier {
                    worker: Some(Worker {
                        input,
                        output,
                        #[cfg(test)]
                        requests: 0,
                    }),
                    ..serial()
                };
                scan(&mut verifier)
            };
            worker.join().map_err(|_| Error::Integrity)?;
            outcome
        });
    }
    scan(&mut serial())
}

impl BatchVerifier {
    fn scan_pairs(
        &mut self,
        source: &mut NextRow<'_>,
        visit: &mut impl FnMut([u8; 32], usize),
    ) -> Result<()> {
        let mut next = || source(&mut reuse::Scratch::default());
        while let Some(first) = next()? {
            self.verify_next(first, &mut next, visit)?;
        }
        Ok(())
    }

    fn verify_next(
        &mut self,
        first: Assembled,
        mut next: impl FnMut() -> Result<Option<Assembled>>,
        visit: &mut impl FnMut([u8; 32], usize),
    ) -> Result<()> {
        // The database owner can assemble the next row during the costly
        // first container hash. Even a failed second read must drain the
        // worker before returning. At most one pair can be in flight.
        #[cfg(not(target_arch = "wasm32"))]
        if let Some(worker) = &mut self.worker {
            worker.input.send(first).map_err(|_| Error::Integrity)?;
            #[cfg(test)]
            {
                worker.requests += 1;
            }
            let second_result = next().and_then(|item| {
                item.map(|item| item.scan(self.version, &mut self.local))
                    .transpose()
            });
            let checked = worker.output.recv().map_err(|_| Error::Integrity)??;
            return publish(checked, second_result?, visit);
        }

        // Serial fallback retains the two-entry error and visitor boundary.
        let id = first.id;
        let bytes = first.check()?;
        let other = if self.batch_size == 2 {
            next()?
                .map(|item| {
                    let id = item.id;
                    item.check().map(|bytes| (id, bytes))
                })
                .transpose()?
        } else {
            None
        };
        let cost = scan_cost(&bytes, id, self.version, &mut self.local)?;
        let other = other.map(|(id, bytes)| Checked {
            id,
            cost: scan_cost(&bytes, id, self.version, &mut self.local),
        });
        publish(Checked { id, cost: Ok(cost) }, other, visit)
    }
}

fn publish(
    first: Checked,
    other: Option<Checked>,
    visit: &mut impl FnMut([u8; 32], usize),
) -> Result<()> {
    let cost = first.cost?;
    let other = other
        .map(|item| item.cost.map(|cost| (item.id, cost)))
        .transpose()?;
    visit(first.id, cost);
    if let Some((id, cost)) = other {
        visit(id, cost);
    }
    Ok(())
}

/// Caller verifies the complete legacy v7 database first, then invokes this in the same transaction.
/// This function neither commits nor changes user_version. Every original container is preserved.
pub(super) fn migrate(connection: &Connection) -> Result<()> {
    transaction(connection)?;
    let version: i64 = sql(connection.query_row("PRAGMA user_version", [], |r| r.get(0)))?;
    if version != 7 {
        return Err(Error::UnsupportedVersion);
    }
    verify_schema(connection)?;
    sql(connection.execute_batch(SCHEMA))?;
    let mut previous: Option<[u8; 32]> = None;
    loop {
        let next=sql(connection.query_row("SELECT digest,CASE WHEN length(payload)<=?2 THEN payload ELSE NULL END FROM task_evidence WHERE (?1 IS NULL OR digest>?1) ORDER BY digest LIMIT 1",params![previous.as_ref().map(|v|v.as_slice()),task_evidence::MAX_CONTAINER_BYTES as i64],|r|{
            let id=r.get_ref(0)?.as_blob()?;
            if id.len()!=32 {return Ok(None);}
            let value=r.get_ref(1)?;if matches!(value,rusqlite::types::ValueRef::Null) {return Ok(None);}
            let bytes=value.as_blob()?;
            Ok(Some((<[u8;32]>::try_from(id).expect("checked digest"),bytes.to_vec())))
        }).optional())?;
        let Some(next) = next else {
            break;
        };
        let (id, container) = next.ok_or(Error::Integrity)?;
        let evidence = task_evidence::decode(&container, id)?;
        write(connection, &evidence, true)?;
        let recovered = read(connection, id)?.ok_or(Error::Integrity)?;
        if recovered.container() != container || recovered.raw() != evidence.raw() {
            return Err(Error::Integrity);
        }
        previous = Some(id);
    }
    Ok(())
}

#[cfg(test)]
pub(super) mod parallel_tests;
