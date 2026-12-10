//! Text projections for the attachment references in Windows test.58.
use crate::{Engine, Reply, Request, Result, err};
use encoding_rs::{DecoderResult, Encoding, UTF_8, UTF_16BE, UTF_16LE};
use roxmltree::{Document, Node, ParsingOptions};
use serde::Serialize;
use sha2::{Digest, Sha256};
use std::fs::File;
use std::io::{Read, Seek};
use zip::ZipArchive;

pub(crate) const ATTACHMENT_LIMIT: u64 = 200 * 1024 * 1024;
const XML_BUDGET: usize = 64 * 1024 * 1024;
const PAGE_CHARS: usize = 2400;
const FILE_CHUNK: usize = 16 * 1024;

#[derive(Debug, Serialize)]
pub(crate) struct TextPage {
    pub(crate) text: String,
    pub(crate) characters: usize,
    pub(crate) next_offset: Option<usize>,
}

struct PageBuilder {
    start: usize,
    end: usize,
    text: String,
    characters: usize,
}

impl PageBuilder {
    fn new(start: usize) -> Self {
        Self {
            start,
            end: start.saturating_add(PAGE_CHARS),
            text: String::new(),
            characters: 0,
        }
    }

    fn push(&mut self, value: &str) -> Result<()> {
        for character in value.chars() {
            if character == '\0' {
                return Err("CodexAttachmentTextInvalid".into());
            }
            if (self.start..self.end).contains(&self.characters) {
                self.text.push(character);
            }
            self.characters += 1;
        }
        Ok(())
    }

    fn finish(self) -> TextPage {
        TextPage {
            text: self.text,
            characters: self.characters,
            next_offset: (self.end < self.characters).then_some(self.end),
        }
    }
}

fn encoding(header: &[u8]) -> (&'static Encoding, usize) {
    if header.starts_with(&[0xff, 0xfe]) {
        (UTF_16LE, 2)
    } else if header.starts_with(&[0xfe, 0xff]) {
        (UTF_16BE, 2)
    } else {
        (
            UTF_8,
            if header.starts_with(&[0xef, 0xbb, 0xbf]) {
                3
            } else {
                0
            },
        )
    }
}

fn stream_text(mut reader: impl Read, page: &mut PageBuilder) -> Result<()> {
    let mut header = Vec::with_capacity(3);
    (&mut reader)
        .take(3)
        .read_to_end(&mut header)
        .map_err(err)?;
    let (codec, bom) = encoding(&header);
    let mut reader = (&header[bom..]).chain(reader);
    let mut decoder = codec.new_decoder_without_bom_handling();
    let mut bytes = [0; FILE_CHUNK];
    let mut output = String::with_capacity(FILE_CHUNK * 3 + 4);
    loop {
        let length = reader.read(&mut bytes).map_err(err)?;
        let mut offset = 0;
        loop {
            output.clear();
            let (status, used) = decoder.decode_to_string_without_replacement(
                &bytes[offset..length],
                &mut output,
                length == 0,
            );
            if matches!(status, DecoderResult::Malformed(_, _)) {
                return Err("CodexAttachmentTextInvalid".into());
            }
            page.push(&output)?;
            offset += used;
            if matches!(status, DecoderResult::InputEmpty) {
                break;
            }
        }
        if length == 0 {
            return Ok(());
        }
    }
}

pub(crate) fn xml(source: &str) -> Result<Document<'_>> {
    Document::parse_with_options(
        source,
        ParsingOptions {
            allow_dtd: false,
            ..Default::default()
        },
    )
    .map_err(|_| "CodexAttachmentXmlInvalid".into())
}

fn elements<'a, 'input: 'a>(
    node: Node<'a, 'input>,
    name: &'static str,
) -> impl Iterator<Item = Node<'a, 'input>> {
    node.descendants()
        .filter(move |value| value.has_tag_name(name))
}

fn runs<'a, 'input: 'a>(node: Node<'a, 'input>) -> impl Iterator<Item = &'a str> {
    elements(node, "t").filter_map(|value| value.text())
}

pub(crate) struct Office<R: Read + Seek> {
    archive: ZipArchive<R>,
    remaining: usize,
}

impl<R: Read + Seek> Office<R> {
    pub(crate) fn new(reader: R) -> Result<Self> {
        Ok(Self {
            archive: ZipArchive::new(reader).map_err(|_| "CodexAttachmentOfficeInvalid")?,
            remaining: XML_BUDGET,
        })
    }

    pub(crate) fn part(&mut self, name: &str) -> Result<String> {
        let bytes = self.read_part(name, self.remaining)?;
        self.remaining -= bytes.len();
        let (codec, skip) = encoding(&bytes);
        codec
            .decode_without_bom_handling_and_without_replacement(&bytes[skip..])
            .map(|decoded| decoded.into_owned())
            .ok_or_else(|| "CodexAttachmentTextInvalid".into())
    }

    pub(crate) fn optional_part(&mut self, name: &str) -> Result<String> {
        if self.archive.index_for_name(name).is_some() {
            self.part(name)
        } else {
            Ok("<empty/>".into())
        }
    }

    pub(crate) fn read_part(&mut self, name: &str, limit: usize) -> Result<Vec<u8>> {
        let mut file = self
            .archive
            .by_name(name)
            .map_err(|_| "CodexAttachmentOfficePartMissing")?;
        let size = usize::try_from(file.size()).map_err(|_| "CodexAttachmentExpandedLimit")?;
        if size > limit {
            return Err("CodexAttachmentExpandedLimit".into());
        }
        let mut bytes = Vec::new();
        file.by_ref()
            .take(size as u64 + 1)
            .read_to_end(&mut bytes)
            .map_err(|_| "CodexAttachmentOfficeInvalid")?;
        if bytes.len() != size {
            return Err("CodexAttachmentOfficeInvalid".into());
        }
        Ok(bytes)
    }

    fn numbered_parts(&self, prefix: &str) -> Result<Vec<String>> {
        let mut parts = Vec::new();
        for name in self.archive.file_names() {
            let name = name.map_err(|_| "CodexAttachmentOfficeInvalid")?;
            let Some(number) = name
                .strip_prefix(prefix)
                .and_then(|rest| rest.strip_suffix(".xml"))
            else {
                continue;
            };
            if number.is_empty() || !number.bytes().all(|byte| byte.is_ascii_digit()) {
                continue;
            }
            parts.push((
                number
                    .parse::<u64>()
                    .map_err(|_| "CodexAttachmentOfficeInvalid")?,
                name.into_owned(),
            ));
        }
        parts.sort_unstable();
        if parts.windows(2).any(|pair| pair[0].0 == pair[1].0) {
            return Err("CodexAttachmentOfficeInvalid".into());
        }
        Ok(parts.into_iter().map(|(_, name)| name).collect())
    }

    fn paragraphs(
        &mut self,
        part: &str,
        open_document: bool,
        page: &mut PageBuilder,
    ) -> Result<()> {
        let content = self.part(part)?;
        for (index, paragraph) in elements(xml(&content)?.root(), "p").enumerate() {
            if index > 0 {
                page.push("\n")?;
            }
            if open_document {
                for text in paragraph
                    .descendants()
                    .filter(Node::is_text)
                    .filter_map(|node| node.text())
                {
                    page.push(text)?;
                }
            } else {
                for text in runs(paragraph) {
                    page.push(text)?;
                }
            }
        }
        Ok(())
    }

    fn slides(&mut self, page: &mut PageBuilder) -> Result<()> {
        for part in self.numbered_parts("ppt/slides/slide")? {
            page.push(&part["ppt/slides/".len()..])?;
            page.push("\n")?;
            let value = self.part(&part)?;
            for paragraph in elements(xml(&value)?.root(), "p") {
                for text in runs(paragraph) {
                    page.push(text)?;
                }
                page.push("\n")?;
            }
        }
        Ok(())
    }

    fn workbook(&mut self, page: &mut PageBuilder) -> Result<()> {
        let shared_name = "xl/sharedStrings.xml";
        let strings = if self.archive.index_for_name(shared_name).is_some() {
            self.part(shared_name)?
        } else {
            "<sst/>".into()
        };
        let strings = xml(&strings)?;
        let strings: Vec<_> = elements(strings.root(), "si").collect();
        for part in self.numbered_parts("xl/worksheets/sheet")? {
            page.push(&part["xl/worksheets/".len()..])?;
            page.push("\n")?;
            let value = self.part(&part)?;
            for row in elements(xml(&value)?.root(), "row") {
                for (index, cell) in elements(row, "c").enumerate() {
                    if index > 0 {
                        page.push("\t")?;
                    }
                    let raw = elements(cell, "v").next().and_then(|value| value.text());
                    let value = if cell.attribute("t") == Some("s") {
                        let key = raw
                            .and_then(|text| text.parse::<usize>().ok())
                            .ok_or("CodexAttachmentSharedStringInvalid")?;
                        runs(
                            *strings
                                .get(key)
                                .ok_or("CodexAttachmentSharedStringInvalid")?,
                        )
                        .collect::<String>()
                    } else {
                        raw.map(str::to_owned)
                            .unwrap_or_else(|| runs(cell).collect())
                    };
                    let display = format!("{} {value}", cell.attribute("r").unwrap_or_default());
                    page.push(display.trim())?;
                }
                page.push("\n")?;
            }
        }
        Ok(())
    }
}

pub(crate) fn verified_bytes(mut file: File, byte_length: u64, digest: &str) -> Result<Vec<u8>> {
    if byte_length == 0 || byte_length > ATTACHMENT_LIMIT {
        return Err("CodexAttachmentTooLarge".into());
    }
    let metadata = file.metadata().map_err(err)?;
    if !metadata.is_file() || metadata.len() != byte_length {
        return Err("CodexAttachmentChanged".into());
    }
    file.rewind().map_err(err)?;
    let limit = byte_length + 1;
    let mut bytes = Vec::new();
    bytes.try_reserve_exact(limit as usize).map_err(err)?;
    file.take(limit).read_to_end(&mut bytes).map_err(err)?;
    if bytes.len() as u64 != byte_length || format!("{:x}", Sha256::digest(&bytes)) != digest {
        return Err("CodexAttachmentChanged".into());
    }
    Ok(bytes)
}

fn extension(name: &str) -> String {
    name.rsplit_once('.')
        .map(|(_, suffix)| suffix.to_ascii_lowercase())
        .unwrap_or_default()
}

fn text_page(reader: impl Read + Seek, ext: &str, offset: usize) -> Result<TextPage> {
    let mut page = PageBuilder::new(offset);
    match ext {
        "docx" | "docm" => {
            Office::new(reader)?.paragraphs("word/document.xml", false, &mut page)?
        }
        "odt" | "ods" | "odp" => Office::new(reader)?.paragraphs("content.xml", true, &mut page)?,
        "pptx" | "pptm" => Office::new(reader)?.slides(&mut page)?,
        "xlsx" | "xlsm" => Office::new(reader)?.workbook(&mut page)?,
        _ => stream_text(reader, &mut page)?,
    }
    Ok(page.finish())
}

pub(crate) fn execute(engine: &mut Engine, request: &Request) -> Result<Reply> {
    let offset = request
        .codex_attachment_offset
        .and_then(|value| usize::try_from(value).ok())
        .ok_or("CodexAttachmentOffsetInvalid")?;
    let card = engine.read_card(&request.id)?;
    if card.deleted || card.source != request.source || card.revision != request.generation {
        return Err("RevisionConflict".into());
    }
    let asset = card
        .assets
        .iter()
        .find(|item| item.id == request.attachment_id)
        .ok_or("NotFound")?;
    if asset.byte_length.parse::<u64>().map_err(err)? > ATTACHMENT_LIMIT {
        return Err("CodexAttachmentTooLarge".into());
    }
    let ext = extension(&asset.name);
    if matches!(
        ext.as_str(),
        "pdf"
            | "png"
            | "jpg"
            | "jpeg"
            | "gif"
            | "webp"
            | "bmp"
            | "tif"
            | "tiff"
            | "mp4"
            | "mov"
            | "mkv"
            | "webm"
            | "mp3"
            | "wav"
            | "flac"
            | "ogg"
            | "exe"
            | "dll"
            | "zip"
            | "doc"
            | "xls"
            | "ppt"
    ) {
        return Err("CodexAttachmentTextUnsupported".into());
    }
    let mut file = tempfile::spooled_tempfile_in(1024 * 1024, &engine.private_directory);
    engine.export_card_attachment(request, &mut file)?;
    file.rewind().map_err(err)?;
    let page = text_page(file, &ext, offset)?;
    Ok(Reply {
        codex_attachment: Some(page),
        ..Reply::empty(engine.effect)
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::{Cursor, Write};
    use zip::{CompressionMethod, ZipWriter, write::SimpleFileOptions};

    fn compressed(parts: &[(&str, &str)]) -> Cursor<Vec<u8>> {
        let mut file = ZipWriter::new(Cursor::new(Vec::new()));
        let options = SimpleFileOptions::default().compression_method(CompressionMethod::Deflated);
        for (name, text) in parts {
            file.start_file(*name, options).unwrap();
            file.write_all(text.as_bytes()).unwrap();
        }
        let mut reader = file.finish().unwrap();
        reader.rewind().unwrap();
        reader
    }

    #[test]
    fn text_pages_count_unicode_scalars_and_validate_the_entire_stream() {
        let text = format!("{}🧪附件", "界".repeat(PAGE_CHARS - 1));
        let mut bytes = vec![0xff, 0xfe];
        bytes.extend(text.encode_utf16().flat_map(u16::to_le_bytes));
        let page = text_page(Cursor::new(&bytes), "txt", 0).unwrap();
        assert_eq!(page.characters, PAGE_CHARS + 2);
        assert_eq!(page.next_offset, Some(PAGE_CHARS));
        assert!(page.text.ends_with('🧪'));
        let tail = text_page(Cursor::new(&bytes), "txt", PAGE_CHARS).unwrap();
        assert_eq!(tail.text, "附件");
        assert_eq!(tail.next_offset, None);
        let mut invalid = vec![b'a'; FILE_CHUNK + 3];
        invalid.push(0xff);
        assert_eq!(
            text_page(Cursor::new(invalid), "txt", 0).unwrap_err(),
            "CodexAttachmentTextInvalid"
        );
        assert_eq!(
            text_page(Cursor::new(b"a\0b"), "txt", 0).unwrap_err(),
            "CodexAttachmentTextInvalid"
        );
    }

    #[test]
    fn compressed_word_and_open_document_extract_paragraphs() {
        let doc = compressed(&[(
            "word/document.xml",
            "<d xmlns:w='urn:test'><w:p><w:r><w:t>一</w:t><w:t> two</w:t></w:r></w:p><w:p><w:t>three</w:t></w:p></d>",
        )]);
        assert_eq!(text_page(doc, "docx", 0).unwrap().text, "一 two\nthree");
        let odt = compressed(&[(
            "content.xml",
            "<d xmlns:t='urn:test'><t:p>甲<t:span>乙</t:span></t:p><t:p>丙</t:p></d>",
        )]);
        assert_eq!(text_page(odt, "odt", 0).unwrap().text, "甲乙\n丙");
    }

    #[test]
    fn office_parts_are_sorted_numerically_and_shared_strings_keep_cell_labels() {
        let slides = compressed(&[
            ("ppt/slides/slide10.xml", "<s><p><t>later</t></p></s>"),
            ("ppt/slides/slide2.xml", "<s><p><t>earlier</t></p></s>"),
        ]);
        assert_eq!(
            text_page(slides, "pptx", 0).unwrap().text,
            "slide2.xml\nearlier\nslide10.xml\nlater\n"
        );
        let book = compressed(&[
            (
                "xl/sharedStrings.xml",
                "<sst><si><r><t>one</t></r><r><t>two</t></r></si></sst>",
            ),
            (
                "xl/worksheets/sheet1.xml",
                "<s><row><c t='s' r='B2'><v>0</v></c><c r='C2'><v>42</v></c></row></s>",
            ),
        ]);
        assert_eq!(
            text_page(book, "xlsx", 0).unwrap().text,
            "sheet1.xml\nB2 onetwo\tC2 42\n"
        );
    }

    #[test]
    fn malformed_or_over_budget_office_documents_do_not_supply_partial_text() {
        let value = compressed(&[("word/document.xml", "<d><p><t>part</t></p></d>")]);
        let mut office = Office::new(value).unwrap();
        office.remaining = 10;
        assert_eq!(
            office.part("word/document.xml").unwrap_err(),
            "CodexAttachmentExpandedLimit"
        );
        let bad_xml = compressed(&[("word/document.xml", "<d><p><t>unclosed")]);
        assert_eq!(
            text_page(bad_xml, "docx", 0).unwrap_err(),
            "CodexAttachmentXmlInvalid"
        );
    }
}
