//! Bounded local tags, observed while the store verifies the audio stream.
use encoding_rs::{UTF_16BE, UTF_16LE};
use std::{
    borrow::Cow,
    io::{self, Read, Write},
};

const METADATA_BYTES: usize = 8 * 1024 * 1024;
// A music page carries up to 16 tracks alongside their import receipts.
const LABEL_BYTES: usize = 4096;
const LYRIC_BYTES: usize = 49152;
const MAX_DURATION_MS: u64 = 1 << 40;

#[derive(Default)]
pub(crate) struct AudioMetadata {
    pub title: String,
    pub artist: String,
    pub lyrics: String,
    pub duration_ms: u64,
}

impl AudioMetadata {
    fn fill_missing(&mut self, other: Self) {
        if self.title.is_empty() {
            self.title = other.title;
        }
        if self.artist.is_empty() {
            self.artist = other.artist;
        }
        if self.lyrics.is_empty() {
            self.lyrics = other.lyrics;
        }
        if self.duration_ms == 0 {
            self.duration_ms = other.duration_ms;
        }
    }
}

enum Input {
    Header(Vec<u8>),
    Prefix(Vec<u8>),
    Chunks(Chunks),
    Other,
}

pub(crate) struct Capture {
    input: Input,
    source_length: u64,
}

impl Capture {
    pub(crate) fn new(source_length: u64) -> Self {
        Self {
            input: Input::Header(Vec::new()),
            source_length,
        }
    }

    fn observe(&mut self, mut bytes: &[u8]) {
        if let Input::Header(header) = &mut self.input {
            bytes = append(header, bytes, 12);
            if header.len() < 12 {
                return;
            }
            self.input = match header.as_slice() {
                [b'I', b'D', b'3', ..] | [b'f', b'L', b'a', b'C', ..] => {
                    Input::Prefix(std::mem::take(header))
                }
                [_, _, _, _, b'f', b't', b'y', b'p', ..] => {
                    let mut chunks = Chunks::new(Container::Mp4, self.source_length);
                    chunks.observe(header);
                    Input::Chunks(chunks)
                }
                [b'R', b'I', b'F', b'F', _, _, _, _, b'W', b'A', b'V', b'E'] => {
                    let end = u64::from(le32(&header[4..8])) + 8;
                    if (12..=self.source_length).contains(&end) {
                        Input::Chunks(Chunks::new(Container::Wave, end - 12))
                    } else {
                        Input::Other
                    }
                }
                _ => Input::Other,
            };
        }
        match &mut self.input {
            Input::Prefix(prefix) => {
                append(prefix, bytes, METADATA_BYTES);
            }
            Input::Chunks(chunks) => chunks.observe(bytes),
            _ => {}
        }
    }

    pub(crate) fn finish(self) -> AudioMetadata {
        match self.input {
            Input::Prefix(bytes) if bytes.starts_with(b"ID3") => id3(&bytes),
            Input::Prefix(bytes) => flac(&bytes),
            Input::Chunks(chunks) => chunks.finish(),
            _ => AudioMetadata::default(),
        }
    }
}

impl Write for Capture {
    fn write(&mut self, bytes: &[u8]) -> io::Result<usize> {
        self.observe(bytes);
        Ok(bytes.len())
    }

    fn flush(&mut self) -> io::Result<()> {
        Ok(())
    }
}

pub(crate) struct TaggedReader<'a, R> {
    source: &'a mut R,
    capture: Capture,
    bytes_read: u64,
}

impl<'a, R> TaggedReader<'a, R> {
    pub(crate) fn new(source: &'a mut R, length: u64) -> Self {
        Self {
            source,
            capture: Capture::new(length),
            bytes_read: 0,
        }
    }

    pub(crate) fn finish(self) -> Option<AudioMetadata> {
        // The store can return a concurrently retained owner without reading.
        (self.bytes_read == self.capture.source_length).then(|| self.capture.finish())
    }
}

impl<R: Read> Read for TaggedReader<'_, R> {
    fn read(&mut self, buffer: &mut [u8]) -> io::Result<usize> {
        let count = self.source.read(buffer)?;
        self.bytes_read += count as u64;
        self.capture.observe(&buffer[..count]);
        Ok(count)
    }
}

fn append<'a>(output: &mut Vec<u8>, bytes: &'a [u8], limit: usize) -> &'a [u8] {
    let count = bytes.len().min(limit - output.len());
    output.extend_from_slice(&bytes[..count]);
    &bytes[count..]
}

// Callers take fixed-width fields from validated headers.
fn le32(bytes: &[u8]) -> u32 {
    u32::from_le_bytes(bytes[..4].try_into().unwrap())
}
fn be32(bytes: &[u8]) -> u32 {
    u32::from_be_bytes(bytes[..4].try_into().unwrap())
}
fn be64(bytes: &[u8]) -> u64 {
    u64::from_be_bytes(bytes[..8].try_into().unwrap())
}

fn duration_ms(ticks: u64, ticks_per_second: u32) -> Option<u64> {
    let rate = u128::from(ticks_per_second);
    let millis = (u128::from(ticks) * 1000 + rate / 2).checked_div(rate)?;
    (millis <= u128::from(MAX_DURATION_MS)).then_some(millis as u64)
}

fn text(value: &str, limit: usize) -> Option<String> {
    let value = value.trim_matches(|c: char| c == '\0' || c.is_whitespace());
    if value.is_empty()
        || value.len() > limit
        || value
            .chars()
            .any(|c| c.is_control() && !(limit == LYRIC_BYTES && matches!(c, '\n' | '\r' | '\t')))
    {
        return None;
    }
    Some(value.to_owned())
}

fn tag_text(bytes: &[u8], encoding: u8, limit: usize) -> Option<String> {
    if bytes.len() > 2 * limit + 2 {
        return None;
    }
    let decoded = match encoding {
        0 => Cow::Owned(bytes.iter().copied().map(char::from).collect()),
        1 if bytes.starts_with(&[0xff, 0xfe]) => {
            UTF_16LE.decode_without_bom_handling_and_without_replacement(&bytes[2..])?
        }
        1 if bytes.starts_with(&[0xfe, 0xff]) => {
            UTF_16BE.decode_without_bom_handling_and_without_replacement(&bytes[2..])?
        }
        2 => UTF_16BE.decode_without_bom_handling_and_without_replacement(bytes)?,
        3 => Cow::Borrowed(std::str::from_utf8(bytes).ok()?),
        _ => return None,
    };
    let value = if limit == LABEL_BYTES {
        decoded.split('\0').next()?
    } else {
        &decoded
    };
    text(value, limit)
}

fn synchsafe(bytes: &[u8]) -> Option<usize> {
    bytes.iter().try_fold(0, |value, &b| {
        (b < 128).then_some((value << 7) | usize::from(b))
    })
}

fn id3_size(bytes: &[u8], version: u8) -> Option<usize> {
    if version == 4 {
        synchsafe(bytes)
    } else {
        Some(be32(bytes) as usize)
    }
}

fn remove_unsync(bytes: &[u8]) -> Vec<u8> {
    let mut result = Vec::with_capacity(bytes.len());
    let mut after_ff = false;
    for &byte in bytes {
        if !(after_ff && byte == 0) {
            result.push(byte);
        }
        after_ff = byte == 0xff;
    }
    result
}

fn id3_frames(bytes: &[u8]) -> Option<(u8, u8, Cow<'_, [u8]>)> {
    let header = bytes.get(..10)?;
    let (version, flags) = (header[3], header[5]);
    if &header[..3] != b"ID3" || !matches!(version, 3 | 4) {
        return None;
    }
    let length = synchsafe(&header[6..10])?;
    let body = bytes.get(10..10 + length)?;
    let mut frames = if version == 3 && flags & 0x80 != 0 {
        Cow::Owned(remove_unsync(body))
    } else {
        Cow::Borrowed(body)
    };
    if flags & 0x40 != 0 {
        let size = id3_size(frames.get(..4)?, version)? + usize::from(version == 3) * 4;
        if size < 6 || size > frames.len() {
            return None;
        }
        frames = match frames {
            Cow::Borrowed(slice) => Cow::Borrowed(&slice[size..]),
            Cow::Owned(mut bytes) => Cow::Owned(bytes.split_off(size)),
        };
    }
    Some((version, flags, frames))
}

fn id3_lyrics(bytes: &[u8], encoding: u8) -> Option<String> {
    let body = bytes.get(3..)?; // ISO 639-2 language, then the descriptor
    let width = if matches!(encoding, 1 | 2) { 2 } else { 1 };
    let end = body
        .chunks_exact(width)
        .position(|unit| unit.iter().all(|&b| b == 0))?;
    let lyrics = body.get((end + 1) * width..)?;
    tag_text(lyrics, encoding, LYRIC_BYTES)
}

fn id3(bytes: &[u8]) -> AudioMetadata {
    let mut result = AudioMetadata::default();
    let Some((version, tag_flags, frames)) = id3_frames(bytes) else {
        return result;
    };
    let mut frames = frames.as_ref();
    while let Some(header) = frames.get(..10) {
        let Some(length) = id3_size(&header[4..8], version) else {
            break;
        };
        if length == 0 || length > frames.len() - 10 {
            break;
        }
        let (body, rest) = frames[10..].split_at(length);
        frames = rest;
        let flags = header[9];
        if !matches!(&header[..4], b"TIT2" | b"TPE1" | b"USLT" | b"TLEN")
            || flags & if version == 3 { 0xc0 } else { 0x0c } != 0
        {
            continue;
        }
        let decoded;
        let body = if version == 4 && (flags & 2 != 0 || tag_flags & 0x80 != 0) {
            decoded = remove_unsync(body);
            decoded.as_slice()
        } else {
            body
        };
        let group = flags & if version == 3 { 0x20 } else { 0x40 } != 0;
        let length_indicator = version == 4 && flags & 1 != 0;
        let skip = usize::from(group) + usize::from(length_indicator) * 4;
        let Some((&encoding, value)) = body.get(skip..).and_then(<[u8]>::split_first) else {
            continue;
        };
        match &header[..4] {
            b"TIT2" if result.title.is_empty() => {
                result.title = tag_text(value, encoding, LABEL_BYTES).unwrap_or_default()
            }
            b"TPE1" if result.artist.is_empty() => {
                result.artist = tag_text(value, encoding, LABEL_BYTES).unwrap_or_default()
            }
            b"USLT" if result.lyrics.is_empty() => {
                result.lyrics = id3_lyrics(value, encoding).unwrap_or_default()
            }
            b"TLEN" if result.duration_ms == 0 => {
                result.duration_ms = tag_text(value, encoding, LABEL_BYTES)
                    .and_then(|v| v.parse().ok())
                    .filter(|&ms| ms <= MAX_DURATION_MS)
                    .unwrap_or(0);
            }
            _ => {}
        }
    }
    result
}

fn vorbis_string<'a>(bytes: &mut &'a [u8]) -> Option<&'a [u8]> {
    let length = le32(bytes.get(..4)?) as usize;
    let (value, rest) = bytes[4..].split_at_checked(length)?;
    *bytes = rest;
    Some(value)
}

fn vorbis_comments(mut bytes: &[u8]) -> Option<AudioMetadata> {
    vorbis_string(&mut bytes)?; // vendor
    let count = le32(bytes.get(..4)?);
    bytes = &bytes[4..];
    if count > 10_000 {
        return None;
    }
    let mut tags = AudioMetadata::default();
    let mut unsynced = String::new();
    for _ in 0..count {
        let bytes = vorbis_string(&mut bytes)?;
        let Some((key, value)) = std::str::from_utf8(bytes)
            .ok()
            .and_then(|s| s.split_once('='))
        else {
            continue;
        };
        if tags.title.is_empty() && key.eq_ignore_ascii_case("TITLE") {
            tags.title = text(value, LABEL_BYTES).unwrap_or_default();
        } else if tags.artist.is_empty() && key.eq_ignore_ascii_case("ARTIST") {
            tags.artist = text(value, LABEL_BYTES).unwrap_or_default();
        } else if tags.lyrics.is_empty() && key.eq_ignore_ascii_case("LYRICS") {
            tags.lyrics = text(value, LYRIC_BYTES).unwrap_or_default();
        } else if unsynced.is_empty() && key.eq_ignore_ascii_case("UNSYNCEDLYRICS") {
            unsynced = text(value, LYRIC_BYTES).unwrap_or_default();
        }
    }
    if tags.lyrics.is_empty() {
        tags.lyrics = unsynced;
    }
    Some(tags)
}

fn flac(bytes: &[u8]) -> AudioMetadata {
    let mut result = AudioMetadata::default();
    let mut blocks = &bytes[4..];
    while let Some(header) = blocks.get(..4) {
        let len = (be32(header) & 0xff_ffff) as usize;
        let Some((block, rest)) = blocks[4..].split_at_checked(len) else {
            break;
        };
        match header[0] & 0x7f {
            0 if block.len() == 34 => {
                let sample_fields = be64(&block[10..]);
                let rate = (sample_fields >> 44) as u32;
                result.duration_ms =
                    duration_ms(sample_fields & ((1 << 36) - 1), rate).unwrap_or(0);
            }
            4 => {
                if let Some(tags) = vorbis_comments(block) {
                    result.fill_missing(tags);
                }
            }
            _ => {}
        }
        if header[0] & 0x80 != 0 {
            break;
        }
        blocks = rest;
    }
    result
}

#[derive(Clone, Copy)]
enum Container {
    Mp4,
    Wave,
}

struct Chunk {
    name: [u8; 4],
    remaining: u64,
    padding: bool,
    capture: bool,
    body: Vec<u8>,
}

struct Chunks {
    container: Container,
    available: u64,
    header: Vec<u8>,
    chunk: Option<Chunk>,
    metadata: AudioMetadata,
    wave_bytes: u64,
    wave_rate: u32,
}

impl Chunks {
    fn new(container: Container, available: u64) -> Self {
        Self {
            container,
            available,
            header: Vec::new(),
            chunk: None,
            metadata: AudioMetadata::default(),
            wave_bytes: 0,
            wave_rate: 0,
        }
    }

    fn observe(&mut self, mut bytes: &[u8]) {
        while !bytes.is_empty() {
            if let Some(chunk) = &mut self.chunk {
                let count = chunk.remaining.min(bytes.len() as u64) as usize;
                if chunk.capture {
                    chunk.body.extend_from_slice(&bytes[..count]);
                }
                bytes = &bytes[count..];
                chunk.remaining -= count as u64;
                if chunk.remaining != 0 {
                    return;
                }
                if chunk.padding {
                    if bytes.is_empty() {
                        return;
                    }
                    bytes = &bytes[1..];
                }
                let chunk = self.chunk.take().unwrap();
                if chunk.capture {
                    self.read_chunk(&chunk);
                }
                continue;
            }
            if self.available < 8 {
                return;
            }
            if self.header.len() < 8 {
                bytes = append(&mut self.header, bytes, 8);
                if self.header.len() < 8 {
                    return;
                }
            }
            if matches!(self.container, Container::Mp4) && be32(&self.header) == 1 {
                bytes = append(&mut self.header, bytes, 16);
                if self.header.len() < 16 {
                    return;
                }
            }
            self.chunk = self.start_chunk();
            self.header.clear();
            if self.chunk.is_none() {
                self.available = 0;
                return;
            }
        }
    }

    fn start_chunk(&mut self) -> Option<Chunk> {
        let (name, length, padding, capture) = match self.container {
            Container::Mp4 => {
                let (name, _, length) = atom_header(&self.header, self.available)?;
                (name, length, false, &name == b"moov")
            }
            Container::Wave => {
                let name = self.header[..4].try_into().unwrap();
                let length = u64::from(le32(&self.header[4..]));
                (
                    name,
                    length,
                    length % 2 != 0,
                    matches!(&name, b"fmt " | b"LIST" | b"id3 " | b"ID3 "),
                )
            }
        };
        let extent = self.header.len() as u64 + length + u64::from(padding);
        if extent > self.available {
            self.available = 0;
            return None;
        }
        self.available -= extent;
        if &name == b"data" && matches!(self.container, Container::Wave) && self.wave_bytes == 0 {
            self.wave_bytes = length;
        }
        Some(Chunk {
            name,
            remaining: length,
            padding,
            capture: capture && length <= METADATA_BYTES as u64,
            body: Vec::new(),
        })
    }

    fn read_chunk(&mut self, chunk: &Chunk) {
        match &chunk.name {
            b"moov" => self.metadata.fill_missing(mp4(&chunk.body)),
            b"fmt " => self.wave_rate = wave_rate(&chunk.body).unwrap_or(0),
            b"LIST" => self.metadata.fill_missing(wave_info(&chunk.body)),
            b"id3 " | b"ID3 " => {
                let mut tags = id3(&chunk.body);
                tags.fill_missing(std::mem::take(&mut self.metadata));
                self.metadata = tags;
            }
            _ => {}
        }
    }

    fn finish(mut self) -> AudioMetadata {
        if matches!(self.container, Container::Wave) {
            if let Some(duration) =
                duration_ms(self.wave_bytes, self.wave_rate).filter(|&ms| ms > 0)
            {
                self.metadata.duration_ms = duration;
            }
        }
        self.metadata
    }
}

fn wave_rate(body: &[u8]) -> Option<u32> {
    let format = u16::from_le_bytes(body.get(..2)?.try_into().ok()?);
    if !matches!(format, 1 | 3) {
        return None;
    } // PCM / IEEE float
    let sample_rate = le32(body.get(4..8)?);
    let rate = le32(body.get(8..12)?);
    let alignment = u32::from(u16::from_le_bytes(body.get(12..14)?.try_into().ok()?));
    (sample_rate.checked_mul(alignment)? == rate && rate > 0).then_some(rate)
}

fn wave_info(body: &[u8]) -> AudioMetadata {
    let mut result = AudioMetadata::default();
    let Some(mut fields) = body.strip_prefix(b"INFO") else {
        return result;
    };
    while let Some(header) = fields.get(..8) {
        let size = le32(&header[4..]) as usize;
        let Some(value) = fields.get(8..).and_then(|v| v.get(..size)) else {
            break;
        };
        let value = value.split(|&b| b == 0).next().unwrap_or_default();
        match &header[..4] {
            b"INAM" if result.title.is_empty() => result.title = wave_text(value),
            b"IART" if result.artist.is_empty() => result.artist = wave_text(value),
            _ => {}
        }
        let Some(rest) = fields.get(8 + size + (size % 2)..) else {
            break;
        };
        fields = rest;
    }
    result
}

fn wave_text(bytes: &[u8]) -> String {
    tag_text(
        bytes,
        if std::str::from_utf8(bytes).is_ok() {
            3
        } else {
            0
        },
        LABEL_BYTES,
    )
    .unwrap_or_default()
}

fn atom_header(header: &[u8], available: u64) -> Option<([u8; 4], usize, u64)> {
    let first = header.get(..8)?;
    let (size, width) = match be32(first) {
        0 => (available, 8),
        1 => (be64(header.get(8..16)?), 16),
        size => (u64::from(size), 8),
    };
    if size > available || size < width as u64 {
        return None;
    }
    Some((first[4..].try_into().unwrap(), width, size - width as u64))
}

fn atoms(mut bytes: &[u8]) -> impl Iterator<Item = ([u8; 4], &[u8])> {
    std::iter::from_fn(move || {
        let (name, start, size) = atom_header(bytes, bytes.len() as u64)?;
        let (body, rest) = bytes[start..].split_at(size as usize);
        bytes = rest;
        Some((name, body))
    })
}

fn movie_duration(header: &[u8]) -> Option<u64> {
    match header.first()? {
        0 => {
            let ticks = be32(header.get(16..20)?);
            if ticks == u32::MAX {
                return None;
            }
            duration_ms(u64::from(ticks), be32(header.get(12..16)?))
        }
        1 => duration_ms(be64(header.get(24..32)?), be32(header.get(20..24)?)),
        _ => None,
    }
}

fn mp4(movie: &[u8]) -> AudioMetadata {
    let mut result = AudioMetadata::default();
    for (name, body) in atoms(movie) {
        if &name == b"mvhd" {
            result.duration_ms = movie_duration(body).unwrap_or(0);
        } else if &name == b"udta" {
            for (name, list) in atoms(body) {
                if &name == b"meta" {
                    result.fill_missing(mp4_tags(list));
                }
            }
        } else if &name == b"meta" {
            result.fill_missing(mp4_tags(body));
        }
    }
    result
}

fn mp4_tags(meta: &[u8]) -> AudioMetadata {
    let mut tags = AudioMetadata::default();
    let Some(children) = meta.get(4..) else {
        return tags;
    }; // FullBox version and flags
    for (_, list) in atoms(children).filter(|(name, _)| name == b"ilst") {
        for (name, item) in atoms(list) {
            let (field, limit) = match &name {
                b"\xa9nam" => (&mut tags.title, LABEL_BYTES),
                b"\xa9ART" => (&mut tags.artist, LABEL_BYTES),
                b"\xa9lyr" => (&mut tags.lyrics, LYRIC_BYTES),
                _ => continue,
            };
            if !field.is_empty() {
                continue;
            }
            if let Some(value) = atoms(item).find_map(|(kind, value)| {
                if &kind != b"data" || value.len() < 8 {
                    return None;
                }
                let encoding = match be32(value) {
                    1 => 3,
                    2 => 2,
                    _ => return None,
                };
                tag_text(&value[8..], encoding, limit)
            }) {
                *field = value;
            }
        }
    }
    tags
}

#[cfg(test)]
mod tests {
    use super::*;

    fn atom(name: [u8; 4], body: &[u8]) -> Vec<u8> {
        let mut value = ((body.len() + 8) as u32).to_be_bytes().to_vec();
        value.extend(name);
        value.extend_from_slice(body);
        value
    }

    #[test]
    fn mp4_reads_tail_metadata_after_large_media_atom_with_split_headers() {
        let brand = atom(*b"ftyp", b"M4A \0\0\0\0M4A ");
        let media_length = METADATA_BYTES as u64 + 2;
        let mut media_header = b"\0\0\0\x01mdat".to_vec();
        media_header.extend((media_length + 16).to_be_bytes());
        let mut mvhd = [0; 20];
        mvhd[12..16].copy_from_slice(&1000_u32.to_be_bytes());
        mvhd[16..].copy_from_slice(&2175_u32.to_be_bytes());
        let mut properties = atom(*b"mvhd", &mvhd);
        let title = b"\0\0\0\x01\0\0\0\0Tail tags";
        let lyrics = b"\0\0\0\x01\0\0\0\0Untimed text";
        let mut items = atom(*b"\xa9nam", &atom(*b"data", title));
        items.extend(atom(*b"\xa9lyr", &atom(*b"data", lyrics)));
        let mut meta = vec![0; 4];
        meta.extend(atom(*b"ilst", &items));
        properties.extend(atom(*b"udta", &atom(*b"meta", &meta)));
        let movie = atom(*b"moov", &properties);

        let mut capture = Capture::new(brand.len() as u64 + 16 + media_length + movie.len() as u64);
        for bytes in [&brand, &media_header] {
            for part in bytes.chunks(3) {
                capture.write_all(part).unwrap();
            }
        }
        let buffer = [0; 64 * 1024];
        let mut remaining = media_length as usize;
        while remaining > 0 {
            let length = remaining.min(buffer.len());
            capture.write_all(&buffer[..length]).unwrap();
            remaining -= length;
        }
        for part in movie.chunks(5) {
            capture.write_all(part).unwrap();
        }
        let tags = capture.finish();
        assert_eq!(tags.title, "Tail tags");
        assert_eq!(tags.lyrics, "Untimed text");
        assert_eq!(tags.duration_ms, 2175);
    }

    #[test]
    fn flac_duration_and_lyric_preference_use_complete_blocks() {
        let mut bytes = b"fLaC\x00\x00\x00\x22".to_vec();
        let mut stream_info = [0; 34];
        stream_info[10..18].copy_from_slice(&((48_000_u64 << 44) | 120_000).to_be_bytes());
        bytes.extend(stream_info);
        let mut comments = [0_u32.to_le_bytes(), 4_u32.to_le_bytes()].concat();
        for value in [
            "Title=River",
            "artist=Artist",
            "UNSYNCEDLYRICS=Fallback",
            "LYRICS=Preferred",
        ] {
            comments.extend((value.len() as u32).to_le_bytes());
            comments.extend(value.as_bytes());
        }
        bytes.extend((0x8400_0000 | comments.len() as u32).to_be_bytes());
        bytes.extend(comments);
        let tags = flac(&bytes);
        assert_eq!(
            (
                tags.title.as_str(),
                tags.artist.as_str(),
                tags.lyrics.as_str()
            ),
            ("River", "Artist", "Preferred")
        );
        assert_eq!(tags.duration_ms, 2500);
        bytes.pop();
        assert!(flac(&bytes).title.is_empty());
    }
}
