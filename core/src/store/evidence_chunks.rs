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
pub(super) mod parallel_tests {
    use super::*;
    use crate::{
        plugin_package::{Package, proto::TransformHandler},
        task::{Invocation, Transform},
    };

    #[cfg(not(target_arch = "wasm32"))]
    #[test]
    fn distinct_parents_use_covering_indexes_and_preserve_link_failures() {
        let mut db = Connection::open_in_memory().unwrap();
        db.pragma_update(None, "foreign_keys", false).unwrap();
        db.execute_batch(super::super::evidence::SCHEMA).unwrap();
        db.execute_batch(SCHEMA).unwrap();
        assert!(!indexed_links(&db).unwrap());
        let tx = db.transaction().unwrap();
        assert!(indexed_links(&tx).unwrap());
        let plan = tx
            .prepare(&format!("EXPLAIN QUERY PLAN {CHECK_DISTINCT_LINKS}"))
            .unwrap()
            .query_map([], |r| r.get::<_, String>(3))
            .unwrap()
            .collect::<rusqlite::Result<Vec<_>>>()
            .unwrap()
            .join("\n");
        assert!(
            plan.contains("COVERING INDEX sqlite_autoindex_task_evidence_chunks_1"),
            "{plan}"
        );
        assert!(
            plan.contains("COVERING INDEX task_evidence_chunks_digest"),
            "{plan}"
        );
        assert!(!plan.contains("TEMP B-TREE"), "{plan}");

        let check = |missing| {
            for query in [CHECK_ALL_LINKS, CHECK_DISTINCT_LINKS] {
                let n: i64 = tx.query_row(query, [], |r| r.get(0)).unwrap();
                assert_eq!(n != 0, missing);
            }
        };
        check(false);
        tx.execute_batch(
            "INSERT INTO task_evidence_chunks VALUES
            (zeroblob(32),0,zeroblob(32)),(zeroblob(32),1,zeroblob(32)),
            (zeroblob(32),2,zeroblob(32));",
        )
        .unwrap();
        check(true);
        tx.execute("INSERT INTO task_evidence VALUES (zeroblob(32),x'00')", [])
            .unwrap();
        check(true);
        tx.execute(
            "INSERT INTO evidence_chunks VALUES (zeroblob(32),x'00')",
            [],
        )
        .unwrap();
        check(false);
        tx.execute(
            "INSERT INTO task_evidence_chunks VALUES (?1,0,zeroblob(32))",
            [[1u8; 32]],
        )
        .unwrap();
        check(true);
        assert_eq!(
            verify(&tx, |_, _| panic!("dangling reference")),
            Err(Error::Integrity)
        );
        tx.execute_batch("CREATE TEMP VIEW task_evidence AS SELECT * FROM main.task_evidence")
            .unwrap();
        assert!(!indexed_links(&tx).unwrap());
        tx.execute_batch("DROP VIEW temp.task_evidence; DROP INDEX task_evidence_chunks_digest")
            .unwrap();
        assert!(!indexed_links(&tx).unwrap());
    }

    // Synthetic observations qualify the verifier, not execution of a plugin.
    pub(in crate::store) fn fixture() -> ([u8; 32], Vec<u8>) {
        let module = b"\0asm\x01\0\0\0";
        let package = Package::build(
            Package::manifest_for_transform(
                "test.parallel-evidence",
                "1.0.0",
                module,
                vec![TransformHandler {
                    handler: "convert".into(),
                    input_type: "bytes".into(),
                    output_type: "bytes".into(),
                    max_input_bytes: 65536,
                    max_output_bytes: 65536,
                }],
            ),
            module,
        )
        .unwrap();
        let input = Invocation::new_transform(
            "parallel-evidence",
            Transform {
                handler: "convert".into(),
                input_type: "bytes".into(),
                output_type: "bytes".into(),
                input: vec![1],
            },
        )
        .unwrap();
        let evidence = task_evidence::encode(task_evidence::proto::TaskEvidence {
            schema_version: 1,
            package_archive: package.archive().to_vec(),
            invocation: input.bytes().to_vec(),
            budget: Some(task_evidence::proto::ExecutionBudget {
                fuel: 100000,
                memory_bytes: 65536,
                host_calls: 4,
            }),
            backend: task_evidence::BACKEND.into(),
            completion: input.output_completion(&[2]).unwrap(),
            fault: 0,
            exit_code: Some(0),
            observed_host_calls: 0,
            fuel_remaining: 90000,
            batch: None,
        })
        .unwrap();
        (evidence.digest(), evidence.container().to_vec())
    }

    fn assembled((id, bytes): ([u8; 32], Vec<u8>)) -> Assembled {
        let expected = Sha256::digest(&bytes).into();
        Assembled {
            id,
            bytes,
            expected,
        }
    }

    impl BatchVerifier {
        fn verify_batch(&mut self, batch: &mut [([u8; 32], Vec<u8>)]) -> Result<Vec<usize>> {
            let mut items = batch.iter().cloned().map(assembled);
            let mut costs = Vec::new();
            while let Some(first) = items.next() {
                self.verify_next(first, || Ok(items.next()), &mut |_, cost| costs.push(cost))?;
            }
            Ok(costs)
        }
    }

    fn verify_batch(batch: &[([u8; 32], Vec<u8>)], version: i64) -> Result<Vec<usize>> {
        with_verifier(version, 2, |verifier| {
            verifier.verify_batch(&mut batch.to_vec())
        })
    }

    #[test]
    fn scan_matches_owned_for_archive_order_unknown_fields_and_damage() {
        let version = super::super::SCHEMA_VERSION;
        let (id, bytes) = fixture();
        let original = task_evidence::decode(&bytes, id).unwrap();
        let mut data = original.data().clone();
        let archive = std::mem::take(&mut data.package_archive);
        let mut field = Vec::new();
        prost::encoding::bytes::encode(2, &archive, &mut field);
        let rest = data.encode_to_vec();
        let mut unknown = Vec::new();
        prost::encoding::bytes::encode(100, &vec![42; 65536], &mut unknown);
        let before = [&field[..], &rest].concat();
        let after = [&rest[..], &field].concat();
        let mut decoder = EvidenceDecoder::default();
        let mut compare = |raw: &[u8], valid: bool| {
            let id: [u8; 32] = Sha256::digest(raw).into();
            let mut bytes = envelope::pack(b"MORROWE1", raw, task_evidence::MAX_RAW_BYTES).unwrap();
            let owned = decode_container(&bytes, id, version, &mut EvidenceDecoder::default())
                .map(|e| e.raw().len() + e.container().len());
            assert_eq!(owned.is_ok(), valid);
            assert_eq!(scan_cost(&bytes, id, version, &mut decoder), owned);
            let mut wrong = id;
            wrong[31] ^= 1;
            assert_eq!(
                scan_cost(&bytes, wrong, version, &mut decoder),
                Err(Error::Integrity)
            );
            bytes[18] ^= 1;
            assert_eq!(
                scan_cost(&bytes, id, version, &mut decoder),
                Err(Error::Integrity)
            );
            bytes[18] ^= 1;
            assert_eq!(scan_cost(&bytes, id, version, &mut decoder), owned);
        };
        for raw in [original.raw(), &before, &after] {
            compare(raw, true);
            compare(&[&unknown[..], raw, &unknown].concat(), true);
        }
        compare(&rest, false); // no package
        compare(&[&before[..], &field].concat(), false); // duplicate after valid archive
        compare(&[&field[..], &rest, &[0x08, 1]].concat(), false); // duplicate version
        compare(&[&field[..], &rest, &[0x12, 0x81]].concat(), false);
        compare(&[&[0x12, 0][..], &rest].concat(), false); // empty
        compare(&[&[0x10, 0][..], &rest].concat(), false); // wrong wire type
        compare(&[&unknown[..], &before, &[0xff]].concat(), false);
        let mut corrupt = field.clone();
        *corrupt.last_mut().unwrap() ^= 1;
        compare(&[&unknown[..], &corrupt, &rest].concat(), false);
        data.fuel_remaining = u64::MAX;
        compare(
            &[&unknown[..], &field, &data.encode_to_vec()].concat(),
            false,
        );
        compare(&[&unknown[..], &before].concat(), true);
    }

    #[test]
    fn scan_preserves_batch_version_limits_after_digest_validation() {
        let (id, bytes) = fixture();
        let single = task_evidence::decode(&bytes, id).unwrap();
        let data = single.data();
        let limit = task_evidence::MAX_LEGACY_BATCH_INTENT_BYTES;
        for size in [limit, limit + 1] {
            let batch = task_evidence::encode(task_evidence::proto::TaskEvidence {
                schema_version: task_evidence::BATCH_VERSION,
                package_archive: data.package_archive.clone(),
                batch: Some(task_evidence::proto::Batch {
                    intent_type: "test.intent".into(),
                    intent: vec![1; size],
                    total_fuel: data.budget.as_ref().unwrap().fuel,
                    observations: vec![task_evidence::proto::Observation {
                        invocation: data.invocation.clone(),
                        budget: data.budget,
                        backend: data.backend.clone(),
                        completion: data.completion.clone(),
                        fault: data.fault,
                        exit_code: data.exit_code,
                        observed_host_calls: data.observed_host_calls,
                        fuel_remaining: data.fuel_remaining,
                    }],
                }),
                ..Default::default()
            })
            .unwrap();
            let mut decoder = EvidenceDecoder::default();
            let mut scan = |version, id| scan_cost(batch.container(), id, version, &mut decoder);
            let expected = Ok(batch.container().len() + batch.raw().len());
            assert_eq!(scan(8, id), Err(Error::Integrity));
            assert_eq!(scan(8, batch.digest()), Err(Error::UnsupportedVersion));
            if size > limit {
                assert_eq!(scan(9, batch.digest()), Err(Error::UnsupportedVersion));
            } else {
                assert_eq!(scan(9, batch.digest()), expected);
            }
            assert_eq!(scan(10, batch.digest()), expected);
        }
    }

    #[test]
    fn multiple_pairs_and_odd_tail_match_serial_costs_and_visit_order() {
        let mut db = Connection::open_in_memory().unwrap();
        db.execute_batch(super::super::evidence::SCHEMA).unwrap();
        db.execute_batch(SCHEMA).unwrap();
        let version = super::super::SCHEMA_VERSION;
        db.pragma_update(None, "user_version", version).unwrap();
        let tx = db.transaction().unwrap();
        let (id, bytes) = fixture();
        let mut data = task_evidence::decode(&bytes, id).unwrap().data().clone();
        for n in 1..=10 {
            data.fuel_remaining -= 1;
            let evidence = task_evidence::encode(data.clone()).unwrap();
            write(&tx, &evidence, false).unwrap();
            if n < 9 {
                continue;
            }
            let mut serial = Vec::new();
            with_verifier(version, 1, |v| {
                verify_rows(&tx, v, |id, cost| serial.push((id, cost)))
            })
            .unwrap();
            assert_eq!(serial.len(), n);
            let mut parallel = Vec::new();
            with_verifier(version, 2, |v| {
                verify_rows(&tx, v, |id, cost| parallel.push((id, cost)))?;
                #[cfg(not(target_arch = "wasm32"))]
                if let Some(worker) = &v.worker {
                    assert_eq!(worker.requests, n.div_ceil(2));
                }
                Ok(())
            })
            .unwrap();
            assert_eq!(parallel, serial);
            let mut observed = Vec::new();
            verify(&tx, |id, cost| observed.push((id, cost))).unwrap();
            assert_eq!(observed, serial);
        }
        // Even when the visitor invalidates the snapshot, the worker must
        // finish before the connection returns to its owner.
        let mut visited = 0;
        let result = with_verifier(version, 2, |v| {
            verify_rows(&tx, v, |_, _| {
                visited += 1;
                if visited == 1 {
                    tx.execute("UPDATE evidence_chunks SET payload=x'00'", [])
                        .unwrap();
                }
            })
        });
        assert_eq!(result, Err(Error::Integrity));
        assert_eq!(visited, 2);
    }

    #[test]
    fn physical_errors_precede_decodes_and_drain_every_pending_result() {
        let version = super::super::SCHEMA_VERSION;
        let good = fixture();
        let mut short = good.clone();
        short.1.truncate(12);
        let decode_error = task_evidence::decode(&short.1, short.0).unwrap_err();
        assert_ne!(decode_error, Error::Integrity);
        let damaged = || {
            let mut bad = assembled(good.clone());
            bad.expected[0] ^= 1;
            bad
        };
        let check = |v: &mut BatchVerifier| -> Result<()> {
            let mut visits = Vec::new();
            let mut visit = |id, cost| visits.push((id, cost));
            // First physical digest before a later SQL failure.
            assert_eq!(
                v.verify_next(damaged(), || Err(Error::Storage), &mut visit),
                Err(Error::Integrity)
            );
            // A later SQL or physical failure before a first logical error.
            assert_eq!(
                v.verify_next(assembled(short.clone()), || Err(Error::Storage), &mut visit),
                Err(Error::Storage)
            );
            assert_eq!(
                v.verify_next(assembled(short.clone()), || Ok(Some(damaged())), &mut visit),
                Err(Error::Integrity)
            );
            assert_eq!(
                v.verify_next(assembled(good.clone()), || Ok(Some(damaged())), &mut visit),
                Err(Error::Integrity)
            );
            assert_eq!(
                v.verify_next(assembled(short.clone()), || Ok(None), &mut visit),
                Err(decode_error.clone())
            );
            assert!(visits.is_empty());
            v.verify_next(
                assembled(good.clone()),
                || Ok(Some(assembled(good.clone()))),
                &mut |id, cost| visits.push((id, cost)),
            )?;
            assert_eq!(visits.len(), 2);
            assert_eq!(visits[0], visits[1]);
            assert_eq!(visits[0].0, good.0);
            Ok(())
        };
        with_verifier(version, 2, check).unwrap();
        check(&mut BatchVerifier {
            version,
            batch_size: 2,
            local: EvidenceDecoder::default(),
            #[cfg(not(target_arch = "wasm32"))]
            worker: None,
        })
        .unwrap();
    }

    #[test]
    fn reused_lanes_preserve_first_error_and_discard_bad_pair() {
        let version = super::super::SCHEMA_VERSION;
        let valid = fixture();
        let mut bad_id = valid.clone();
        bad_id.0[0] ^= 1;
        let mut truncated = valid.clone();
        truncated.1.truncate(12);
        let errors = [&bad_id, &truncated].map(|item| {
            decode_container(&item.1, item.0, version, &mut EvidenceDecoder::default()).unwrap_err()
        });
        assert_ne!(errors[0], errors[1]);
        let check = |v: &mut BatchVerifier| -> Result<()> {
            let pair = || [valid.clone(), valid.clone()];
            let costs = v.verify_batch(&mut pair())?;
            for (first, second, error) in [
                (&bad_id, &truncated, &errors[0]),
                (&truncated, &bad_id, &errors[1]),
                (&valid, &bad_id, &errors[0]),
                (&truncated, &valid, &errors[1]),
            ] {
                let mut damaged = [first.clone(), second.clone()];
                assert_eq!(&v.verify_batch(&mut damaged).unwrap_err(), error);
                assert_eq!(v.verify_batch(&mut pair())?, costs);
            }
            Ok(())
        };
        with_verifier(version, 2, check).unwrap();
        // Exercise the same two-entry serial path as failure to spawn.
        check(&mut BatchVerifier {
            version,
            batch_size: 2,
            local: EvidenceDecoder::default(),
            #[cfg(not(target_arch = "wasm32"))]
            worker: None,
        })
        .unwrap();
    }

    #[cfg(not(target_arch = "wasm32"))]
    #[test]
    fn early_return_and_unwind_disconnect_both_worker_waits() {
        let version = super::super::SCHEMA_VERSION;
        for submitted in [false, true] {
            let run = |unwind: bool| -> Result<()> {
                with_verifier(version, 2, |v| {
                    if submitted && let Some(worker) = &v.worker {
                        worker.input.send(assembled(fixture())).unwrap();
                    }
                    if unwind {
                        panic!("synthetic scan interruption");
                    }
                    Err(Error::Storage)
                })
            };
            assert_eq!(run(false), Err(Error::Storage));
            assert!(std::panic::catch_unwind(|| run(true)).is_err());
        }
    }

    #[test]
    fn same_package_never_reuses_observations_or_accepts_unverified_bytes() {
        let (id, container) = fixture();
        let mut decoder = EvidenceDecoder::default();
        let first = decoder.decode(&container, id).unwrap();
        let mut data = first.data().clone();
        data.fuel_remaining -= 1;
        let second = task_evidence::encode(data.clone()).unwrap();
        assert_ne!(second.digest(), id);
        let decoded = decoder.decode(second.container(), second.digest()).unwrap();
        assert_eq!(decoded.raw(), second.raw());
        assert_eq!(decoded.data().fuel_remaining, data.fuel_remaining);
        assert_eq!(
            decoder.decode(second.container(), id).unwrap_err(),
            Error::Integrity
        );
        let mut bad_header = second.container().to_vec();
        bad_header[18] ^= 1;
        assert_eq!(
            decoder.decode(&bad_header, second.digest()).unwrap_err(),
            Error::Integrity
        );
        for damage_package in [false, true] {
            let mut bad = data.clone();
            if damage_package {
                *bad.package_archive.last_mut().unwrap() ^= 1;
            } else {
                bad.fuel_remaining = bad.budget.as_ref().unwrap().fuel + 1;
            }
            let raw = bad.encode_to_vec();
            let bytes = envelope::pack(b"MORROWE1", &raw, task_evidence::MAX_RAW_BYTES).unwrap();
            let digest = Sha256::digest(&raw).into();
            assert_eq!(
                decoder.decode(&bytes, digest).unwrap_err(),
                task_evidence::decode(&bytes, digest).unwrap_err()
            );
        }
        assert!(decoder.decode(&container, id).is_ok());
    }

    #[test]
    fn borrowed_chunk_matches_owned_for_reordered_fields_and_damage() {
        fn owned(bytes: &[u8], id: [u8; 32]) -> Result<Vec<u8>> {
            let raw = envelope::unpack(CHUNK_MAGIC, bytes, MAX_CHUNK_RAW)?;
            preflight(&raw, false)?;
            let value = proto::Chunk::decode(raw.as_slice()).map_err(invalid)?;
            if value.schema_version != 1 {
                return Err(Error::UnsupportedVersion);
            }
            if value.payload.is_empty() || value.payload.len() > CHUNK_BYTES {
                return Err(Error::Limit);
            }
            if digest(&value.sha256)? != id || Sha256::digest(&value.payload).as_slice() != id {
                return Err(Error::Integrity);
            }
            Ok(value.payload)
        }
        let db = Connection::open_in_memory().unwrap();
        db.execute_batch(super::super::evidence::SCHEMA).unwrap();
        db.execute_batch(SCHEMA).unwrap();
        let mut buffer = Vec::new();
        let mut compare = |id: [u8; 32], raw: &[u8], expected: Result<&[u8]>| {
            let bytes = envelope::pack(CHUNK_MAGIC, raw, MAX_CHUNK_RAW).unwrap();
            db.execute(
                "INSERT OR REPLACE INTO evidence_chunks VALUES(?1,?2)",
                params![id.as_slice(), &bytes],
            )
            .unwrap();
            let actual = chunk(&db, id, &mut buffer).map(Option::unwrap);
            assert_eq!(actual, expected);
            assert_eq!(actual.map(<[u8]>::to_vec), owned(&bytes, id));
            assert!(buffer.capacity() <= MAX_CHUNK_RAW);
            buffer.as_ptr()
        };
        let full = vec![0x5a; CHUNK_BYTES];
        let key = Sha256::digest(&full);
        let raw = proto::Chunk {
            schema_version: 1,
            sha256: key.to_vec(),
            payload: full.clone(),
        }
        .encode_to_vec();
        let allocation = compare(key.into(), &raw, Ok(&full));
        let id: [u8; 32] = Sha256::digest(b"abc").into();
        let header = [&[8, 1, 18, 32][..], &id].concat();
        let field = &b"\x1a\x03abc"[..];
        let unknown = &[0x22, 1, 5][..];
        for raw in [
            [field, unknown, &header].concat(),
            [&header[..2], field, &header[2..], unknown].concat(),
            [unknown, &header, field].concat(),
        ] {
            assert_eq!(compare(id, &raw, Ok(b"abc")), allocation);
        }
        compare(id, &[], Err(Error::UnsupportedVersion));
        compare(id, &header, Err(Error::Limit));
        compare(id, &[8, 1, 26, 0], Err(Error::Limit));
        compare(
            id,
            &[&header[..], b"\x1a\x03abd"].concat(),
            Err(Error::Integrity),
        );
        compare(
            id,
            &[field, field].concat(),
            Err(Error::Invalid("duplicate physical field")),
        );
        compare(
            id,
            &[field, &[0x22, 2, 1]].concat(),
            Err(Error::Invalid("physical field length")),
        );
    }

    #[test]
    fn borrowed_chunk_distinguishes_missing_limit_storage_and_envelope_errors() {
        let db = Connection::open_in_memory().unwrap();
        db.execute_batch("CREATE TABLE evidence_chunks(digest BLOB PRIMARY KEY, payload)")
            .unwrap();
        let id = [1_u8; 32];
        let mut buffer = Vec::new();
        assert_eq!(chunk(&db, id, &mut buffer), Ok(None));
        db.execute(
            "INSERT INTO evidence_chunks VALUES(?1,NULL)",
            [id.as_slice()],
        )
        .unwrap();
        assert_eq!(chunk(&db, id, &mut buffer), Err(Error::Limit));
        db.execute(
            "UPDATE evidence_chunks SET payload=zeroblob(?1)",
            [(MAX_CHUNK_CONTAINER + 1) as i64],
        )
        .unwrap();
        assert_eq!(chunk(&db, id, &mut buffer), Err(Error::Limit));
        db.execute("UPDATE evidence_chunks SET payload='text'", [])
            .unwrap();
        assert_eq!(chunk(&db, id, &mut buffer), Err(Error::Storage));
        db.execute("UPDATE evidence_chunks SET payload=x'00'", [])
            .unwrap();
        assert_eq!(
            chunk(&db, id, &mut buffer),
            Err(Error::Invalid("container header"))
        );
    }

    #[test]
    fn scan_reads_prepare_lazily_and_rebind_after_errors() {
        let mut db = Connection::open_in_memory().unwrap();
        db.execute_batch(super::super::evidence::SCHEMA).unwrap();
        db.execute_batch(SCHEMA).unwrap();
        let tx = db.transaction().unwrap();
        let mut reads = Reads::default();
        let mut buffer = Vec::new();
        let mut scratch = reuse::Scratch::default();
        let (id, bytes) = fixture();
        assert!(
            assemble(&tx, &mut reads, id, None, &mut scratch, &mut buffer)
                .unwrap()
                .is_none()
        );
        assert!(reads.recipes.is_some() && reads.positions.is_none() && reads.chunks.is_none());
        let original = task_evidence::decode(&bytes, id).unwrap();
        write(&tx, &original, false).unwrap();
        let mut load = || {
            assemble(&tx, &mut reads, id, None, &mut scratch, &mut buffer)?
                .ok_or(Error::Integrity)?
                .check()
        };
        assert_eq!(load(), Ok(bytes.clone()));
        tx.execute("UPDATE task_evidence_chunks SET ordinal=2", [])
            .unwrap();
        assert_eq!(load(), Err(Error::Integrity));
        tx.execute("UPDATE task_evidence_chunks SET ordinal=0", [])
            .unwrap();
        assert_eq!(load(), Ok(bytes));
        assert!(reads.positions.is_some() && reads.chunks.is_some());
        assert_eq!(
            read_chunk(&tx, &mut reads.chunks, [0; 32], &mut buffer),
            Ok(None)
        );
    }

    #[test]
    fn nonmemoized_scan_still_requires_its_original_transaction() {
        let db = Connection::open_in_memory().unwrap();
        db.execute_batch(super::super::evidence::SCHEMA).unwrap();
        db.execute_batch(SCHEMA).unwrap();
        db.execute_batch(
            "CREATE TEMP VIEW evidence_chunks AS SELECT * FROM main.evidence_chunks; BEGIN",
        )
        .unwrap();
        assert!(!stable_chunks(&db));
        let result = scan_rows(&db, |_, _| {
            db.execute_batch("ROLLBACK").unwrap();
            Ok(())
        });
        assert_eq!(result, Err(Error::Integrity));
    }

    #[test]
    fn shadowed_table_metadata_disables_physical_reuse() {
        for schema in ["main", "temp"] {
            let mut db = Connection::open_in_memory().unwrap();
            db.execute_batch(super::super::evidence::SCHEMA).unwrap();
            db.execute_batch(SCHEMA).unwrap();
            let tx = db.transaction().unwrap();
            assert!(stable_chunks(&tx));
            tx.execute_batch(&format!(
                "CREATE TABLE {schema}.pragma_table_list(schema, name, type, strict);
                INSERT INTO {schema}.pragma_table_list VALUES('main','evidence_chunks','table',1)"
            ))
            .unwrap();
            assert!(!stable_chunks(&tx));
            #[cfg(not(target_arch = "wasm32"))]
            assert!(!indexed_links(&tx).unwrap());
            verify(&tx, |_, _| {}).unwrap();
        }
    }

    #[test]
    fn retained_chunks_are_bounded_and_every_position_is_still_checked() {
        let mut db = Connection::open_in_memory().unwrap();
        db.execute_batch(super::super::evidence::SCHEMA).unwrap();
        db.execute_batch(SCHEMA).unwrap();
        assert!(!stable_chunks(&db));
        let tx = db.transaction().unwrap();
        assert!(stable_chunks(&tx));
        let (id, bytes) = fixture();
        let original = task_evidence::decode(&bytes, id).unwrap();
        write(&tx, &original, false).unwrap();
        let mut cache = VerifiedChunks::new();
        for _ in 0..2 {
            assert_eq!(
                read_container(&tx, id, Some(&mut cache)).unwrap().unwrap(),
                bytes
            );
        }
        assert_eq!(cache.len(), 1);
        let key: [u8; 32] = Sha256::digest(&bytes).into();
        assert_eq!(&*cache[&key], bytes.as_slice());
        cache.insert(key, bytes[..bytes.len() - 1].into());
        assert_eq!(
            read_container(&tx, id, Some(&mut cache)),
            Err(Error::Integrity)
        );
        cache.insert(key, vec![0; bytes.len()].into_boxed_slice());
        assert_eq!(
            read_container(&tx, id, Some(&mut cache)),
            Err(Error::Integrity)
        );
        cache.clear();
        for i in 0..MAX_VERIFIED_CHUNKS {
            cache.insert([i as u8; 32], Box::new([0]));
        }
        assert_eq!(
            read_container(&tx, id, Some(&mut cache)).unwrap().unwrap(),
            bytes
        );
        assert_eq!(cache.len(), MAX_VERIFIED_CHUNKS);
        tx.execute("UPDATE evidence_chunks SET payload=x'00'", [])
            .unwrap();
        assert!(read_container(&tx, id, Some(&mut cache)).is_err());
        assert!(verify(&tx, |_, _| {}).is_err());
    }

    #[test]
    fn physical_scan_fails_on_a_visitor_write_and_never_reuses_an_older_transaction() {
        let mut db = Connection::open_in_memory().unwrap();
        db.execute_batch(super::super::evidence::SCHEMA).unwrap();
        db.execute_batch(SCHEMA).unwrap();
        let (id, bytes) = fixture();
        let tx = db.transaction().unwrap();
        write(&tx, &task_evidence::decode(&bytes, id).unwrap(), false).unwrap();
        verify(&tx, |_, _| {}).unwrap();
        tx.commit().unwrap();
        let tx = db.transaction().unwrap();
        assert_eq!(
            verify(&tx, |_, _| {
                tx.execute("UPDATE evidence_chunks SET payload=x'00'", [])
                    .unwrap();
            }),
            Err(Error::Integrity)
        );
        tx.commit().unwrap();
        let tx = db.transaction().unwrap();
        assert!(verify(&tx, |_, _| {}).is_err());
        tx.execute_batch("CREATE TEMP VIEW evidence_chunks AS SELECT * FROM main.evidence_chunks")
            .unwrap();
        assert!(!stable_chunks(&tx));
    }

    #[test]
    fn parallel_batch_matches_serial_and_rejects_errors_on_either_lane() {
        let valid = fixture();
        assert!(verify_batch(&[], super::super::SCHEMA_VERSION).is_ok());
        assert!(verify_batch(std::slice::from_ref(&valid), super::super::SCHEMA_VERSION).is_ok());
        assert!(
            verify_batch(
                &[valid.clone(), valid.clone()],
                super::super::SCHEMA_VERSION
            )
            .is_ok()
        );
        for index in 0..2 {
            for truncated in [false, true] {
                let mut batch = [valid.clone(), valid.clone()];
                if truncated {
                    batch[index].1.truncate(12);
                } else {
                    batch[index].0[0] ^= 1;
                }
                let expected = decode_container(
                    &batch[index].1,
                    batch[index].0,
                    super::super::SCHEMA_VERSION,
                    &mut EvidenceDecoder::default(),
                )
                .err()
                .unwrap();
                assert_eq!(
                    verify_batch(&batch, super::super::SCHEMA_VERSION),
                    Err(expected)
                );
            }
        }
        // Failure must not poison a future batch or leave work running against it.
        assert!(verify_batch(&[valid.clone(), valid], super::super::SCHEMA_VERSION).is_ok());
    }
}
