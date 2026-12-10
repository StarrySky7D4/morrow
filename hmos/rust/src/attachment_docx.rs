//! Reflow the body of a verified Word package into the workbench reading model.
use crate::codex_attachment::{Office, verified_bytes, xml};
use crate::markdown::{MarkdownBlock, MarkdownCell, MarkdownDoc, MarkdownRow, MarkdownRun};
use crate::{Result, err};
use base64::{Engine as _, engine::general_purpose::STANDARD};
use image::{ImageFormat, ImageReader};
use roxmltree::{Document, Node};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::collections::HashMap;
use std::fs::File;
use std::io::{Cursor, Read, Seek};

const WORD_NS: &str = "http://schemas.openxmlformats.org/wordprocessingml/2006/main";
const STRICT_WORD_NS: &str = "http://purl.oclc.org/ooxml/wordprocessingml/main";
const DOC_REL_NS: &str = "http://schemas.openxmlformats.org/officeDocument/2006/relationships";
const STRICT_DOC_REL_NS: &str = "http://purl.oclc.org/ooxml/officeDocument/relationships";
const DRAWING_NS: &str = "http://schemas.openxmlformats.org/drawingml/2006/main";
const STRICT_DRAWING_NS: &str = "http://purl.oclc.org/ooxml/drawingml/main";
const BLOCKS_PER_READ: usize = 48;
const ROWS_PER_BLOCK: usize = 16;
const MAX_TABLE_COLUMNS: usize = 64;
const TEXT_BYTES: usize = 256 * 1024;
const RUNS: usize = 4096;
const IMAGE_BYTES: usize = 2 * 1024 * 1024;
const BATCH_IMAGE_BYTES: usize = 6 * 1024 * 1024;
const BATCH_IMAGE_PIXELS: u64 = 24_000_000;

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Request {
    byte_length: u64,
    sha256: String,
    offset: usize,
}

#[derive(Debug, Serialize)]
pub(crate) struct DocxView {
    document: MarkdownDoc,
    images: Vec<EmbeddedImage>,
    next_offset: Option<usize>,
    omitted: bool,
}

#[derive(Debug, Serialize)]
struct EmbeddedImage {
    id: String,
    uri: String,
}

pub(crate) fn read(file: File, request: &str) -> Result<DocxView> {
    let request: Request = serde_json::from_str(request).map_err(err)?;
    let bytes = verified_bytes(file, request.byte_length, &request.sha256)?;
    project(Cursor::new(bytes), request.offset)
}

fn w(node: Node<'_, '_>, name: &str) -> bool {
    node.is_element()
        && node.tag_name().name() == name
        && matches!(node.tag_name().namespace(), Some(WORD_NS | STRICT_WORD_NS))
}

fn child<'a, 'input: 'a>(node: Node<'a, 'input>, name: &str) -> Option<Node<'a, 'input>> {
    node.children().find(|n| w(*n, name))
}

fn attr<'a, 'input: 'a>(node: Node<'a, 'input>, name: &str) -> Option<&'a str> {
    node.attribute((WORD_NS, name))
        .or_else(|| node.attribute((STRICT_WORD_NS, name)))
}

fn value<'a, 'input: 'a>(node: Node<'a, 'input>, child_name: &str) -> Option<&'a str> {
    child(node, child_name).and_then(|element| attr(element, "val"))
}

fn enabled(node: Node<'_, '_>) -> bool {
    !matches!(attr(node, "val"), Some("false" | "off" | "0"))
}

fn relative_part(owner: &str, target: &str) -> Option<String> {
    if target.is_empty()
        || target.starts_with("//")
        || target
            .chars()
            .any(|ch| ch.is_control() || matches!(ch, '\\' | ':' | '?' | '#'))
    {
        return None;
    }
    let mut parts: Vec<_> = if target.starts_with('/') {
        Vec::new()
    } else {
        owner
            .rsplit_once('/')
            .map(|(directory, _)| directory.split('/').collect())
            .unwrap_or_default()
    };
    for segment in target.trim_start_matches('/').split('/') {
        match segment {
            "" | "." => {}
            ".." => {
                parts.pop()?;
            }
            value => parts.push(value),
        }
    }
    (!parts.is_empty()).then(|| parts.join("/"))
}

struct Relationship {
    kind: String,
    path: String,
}

fn relationships(source: &Document<'_>, owner: &str) -> HashMap<String, Relationship> {
    source
        .root_element()
        .children()
        .filter(|node| node.has_tag_name("Relationship"))
        .filter_map(|node| {
            if !matches!(node.attribute("TargetMode"), None | Some("Internal")) {
                return None;
            }
            let (namespace, kind) = node.attribute("Type")?.rsplit_once('/')?;
            if !matches!(namespace, DOC_REL_NS | STRICT_DOC_REL_NS) {
                return None;
            }
            let id = node.attribute("Id")?.to_owned();
            let path = relative_part(owner, node.attribute("Target")?)?;
            Some((
                id,
                Relationship {
                    kind: kind.to_owned(),
                    path,
                },
            ))
        })
        .collect()
}

fn relationship_path(part: &str) -> String {
    match part.rsplit_once('/') {
        Some((parent, name)) => format!("{parent}/_rels/{name}.rels"),
        None => format!("_rels/{part}.rels"),
    }
}

fn related_xml(
    office: &mut Office<impl Read + Seek>,
    rels: &HashMap<String, Relationship>,
    kind: &str,
) -> Result<String> {
    match rels.values().find(|relation| relation.kind == kind) {
        Some(relation) => office.part(&relation.path),
        None => Ok("<empty/>".into()),
    }
}

struct Styles<'a, 'input: 'a> {
    entries: HashMap<&'a str, Node<'a, 'input>>,
    defaults: Option<Node<'a, 'input>>,
}

impl<'a, 'input: 'a> Styles<'a, 'input> {
    fn new(doc: &'a Document<'input>) -> Self {
        let root = doc.root_element();
        let entries = root
            .children()
            .filter(|node| w(*node, "style"))
            .filter_map(|node| attr(node, "styleId").map(|id| (id, node)))
            .collect();
        let defaults = child(root, "docDefaults")
            .and_then(|node| child(node, "rPrDefault"))
            .and_then(|node| child(node, "rPr"));
        Self { entries, defaults }
    }

    fn chain(&self, mut key: Option<&'a str>) -> Vec<Node<'a, 'input>> {
        let mut chain = Vec::new();
        while let Some(style) = key.and_then(|id| self.entries.get(id).copied()) {
            if chain.len() == 32 || chain.contains(&style) {
                break;
            }
            chain.push(style);
            key = value(style, "basedOn");
        }
        chain
    }
}

struct Numbering<'a, 'input: 'a> {
    root: Node<'a, 'input>,
    counters: HashMap<(&'a str, usize), u64>,
}

impl<'a, 'input: 'a> Numbering<'a, 'input> {
    fn marker(&mut self, properties: &[Node<'a, 'input>]) -> (usize, String) {
        let lookup = |name| {
            properties
                .iter()
                .filter_map(|p| child(*p, "numPr"))
                .find_map(|p| value(p, name))
        };
        let Some(id) = lookup("numId").filter(|id| *id != "0") else {
            return (0, String::new());
        };
        let depth = lookup("ilvl")
            .and_then(|n| n.parse::<usize>().ok())
            .unwrap_or(0)
            .min(8);
        let instance = self
            .root
            .children()
            .find(|node| w(*node, "num") && attr(*node, "numId") == Some(id));
        let template_id = instance.and_then(|node| value(node, "abstractNumId"));
        let template = template_id.and_then(|key| {
            self.root
                .children()
                .find(|node| w(*node, "abstractNum") && attr(*node, "abstractNumId") == Some(key))
        });
        let depth_text = depth.to_string();
        let level = |node: Node<'a, 'input>, key: &str| {
            node.children()
                .find(|n| w(*n, key) && attr(*n, "ilvl") == Some(depth_text.as_str()))
        };
        let override_level = instance.and_then(|node| level(node, "lvlOverride"));
        let definition = override_level
            .and_then(|node| child(node, "lvl"))
            .or_else(|| template.and_then(|node| level(node, "lvl")));
        let style = definition
            .and_then(|node| value(node, "numFmt"))
            .unwrap_or("bullet");
        let text = definition.and_then(|node| value(node, "lvlText"));
        if style == "none" {
            return (depth + 1, String::new());
        }
        if style == "bullet" {
            let marker = text
                .filter(|value| {
                    !value.is_empty()
                        && value
                            .chars()
                            .all(|ch| !('\u{e000}'..='\u{f8ff}').contains(&ch))
                })
                .unwrap_or("•");
            return (depth + 1, marker.chars().take(10).collect());
        }
        let start = override_level
            .and_then(|node| value(node, "startOverride"))
            .or_else(|| definition.and_then(|node| value(node, "start")))
            .and_then(|n| n.parse::<u64>().ok())
            .unwrap_or(1);
        let counter = self
            .counters
            .entry((id, depth))
            .and_modify(|n| *n = n.saturating_add(1))
            .or_insert(start);
        let default_marker = format!("{counter}.");
        for child_level in depth + 1..9 {
            self.counters.remove(&(id, child_level));
        }
        let Some(text) = text else {
            return (depth + 1, default_marker);
        };
        let mut marker: String = text.chars().take(24).collect();
        for number in 1..=9 {
            let key = format!("%{number}");
            if marker.contains(&key) {
                let count = self.counters.get(&(id, number - 1)).copied().unwrap_or(1);
                let formatted = match style {
                    "decimalZero" => format!("{count:02}"),
                    "lowerLetter" | "upperLetter" => {
                        let letter = if style == "lowerLetter" { b'a' } else { b'A' };
                        let value = count.saturating_sub(1);
                        char::from(letter + (value % 26) as u8)
                            .to_string()
                            .repeat((value / 26 + 1).min(6) as usize)
                    }
                    _ => count.to_string(),
                };
                marker = marker.replace(&key, &formatted);
            }
        }
        (depth + 1, marker.chars().take(24).collect())
    }
}

struct Projection<'a, 'input: 'a, R: Read + Seek> {
    office: Office<R>,
    rels: HashMap<String, Relationship>,
    styles: Styles<'a, 'input>,
    numbering: Numbering<'a, 'input>,
    images: Vec<EmbeddedImage>,
    image_ids: HashMap<String, Option<String>>,
    image_bytes: usize,
    image_pixels: u64,
    text_bytes: usize,
    runs: usize,
    omitted: bool,
}

impl<'a, 'input: 'a, R: Read + Seek> Projection<'a, 'input, R> {
    fn paragraph_properties(
        &self,
        paragraph: Node<'a, 'input>,
    ) -> (Vec<Node<'a, 'input>>, Vec<Node<'a, 'input>>) {
        let direct = child(paragraph, "pPr");
        let styles = self
            .styles
            .chain(direct.and_then(|node| value(node, "pStyle")));
        let mut props = Vec::new();
        props.extend(direct);
        props.extend(styles.iter().filter_map(|style| child(*style, "pPr")));
        (props, styles)
    }

    fn advance_numbering(&mut self, paragraph: Node<'a, 'input>) {
        let (properties, _) = self.paragraph_properties(paragraph);
        self.numbering.marker(&properties);
    }

    fn paragraph(&mut self, paragraph: Node<'a, 'input>) -> MarkdownBlock {
        let (properties, styles) = self.paragraph_properties(paragraph);
        let paragraph_value = |name| properties.iter().find_map(|node| value(*node, name));
        let heading = paragraph_value("outlineLvl")
            .and_then(|level| level.parse::<u8>().ok())
            .filter(|level| *level < 6)
            .map(|level| level + 1)
            .or_else(|| {
                styles.iter().find_map(|node| {
                    let name = value(*node, "name")?.to_ascii_lowercase();
                    if name == "title" {
                        return Some(1);
                    }
                    name.strip_prefix("heading ")?
                        .parse()
                        .ok()
                        .filter(|level| (1..=6).contains(level))
                })
            });
        let align = match paragraph_value("jc") {
            Some("center") => "center",
            Some("right" | "end") => "right",
            _ => "left",
        };
        let (indent, marker) = self.numbering.marker(&properties);
        let mut block = MarkdownBlock {
            kind: if heading.is_some() {
                "heading"
            } else {
                "paragraph"
            }
            .into(),
            level: heading.unwrap_or(0),
            indent,
            marker,
            alignments: vec![align],
            ..Default::default()
        };
        for run in paragraph.descendants().filter(|node| {
            w(*node, "r")
                && !node
                    .ancestors()
                    .skip(1)
                    .take_while(|parent| *parent != paragraph)
                    .any(|parent| w(parent, "p") || w(parent, "del") || w(parent, "moveFrom"))
        }) {
            let direct = child(run, "rPr");
            let run_styles = self
                .styles
                .chain(direct.and_then(|node| value(node, "rStyle")));
            let font: Vec<_> = direct
                .iter()
                .copied()
                .chain(
                    run_styles
                        .iter()
                        .chain(styles.iter())
                        .filter_map(|node| child(*node, "rPr")),
                )
                .chain(self.styles.defaults)
                .collect();
            let flag = |name| {
                font.iter()
                    .find_map(|node| child(*node, name))
                    .is_some_and(enabled)
            };
            let underline = font
                .iter()
                .find_map(|node| child(*node, "u"))
                .is_some_and(|node| enabled(node) && attr(node, "val") != Some("none"));
            let mut pending = String::new();
            for item in run.children() {
                if w(item, "t") {
                    pending.push_str(item.text().unwrap_or_default());
                } else if w(item, "tab") {
                    pending.push('\t');
                } else if w(item, "br") || w(item, "cr") {
                    pending.push('\n');
                } else if w(item, "noBreakHyphen") {
                    pending.push('\u{2011}');
                } else if w(item, "drawing") || w(item, "pict") {
                    self.push_text(
                        &mut block.runs,
                        std::mem::take(&mut pending),
                        flag("b"),
                        flag("i"),
                        flag("strike"),
                        underline,
                    );
                    self.push_image(&mut block.runs, item);
                }
            }
            self.push_text(
                &mut block.runs,
                pending,
                flag("b"),
                flag("i"),
                flag("strike"),
                underline,
            );
        }
        block
    }

    fn push_text(
        &mut self,
        runs: &mut Vec<MarkdownRun>,
        mut text: String,
        bold: bool,
        italic: bool,
        strike: bool,
        underline: bool,
    ) {
        if text.is_empty() {
            return;
        }
        if text.len() > self.text_bytes {
            text.truncate(text.floor_char_boundary(self.text_bytes));
            self.omitted = true;
        }
        if self.runs == 0 {
            self.omitted = true;
            return;
        }
        if !text.is_empty() {
            self.text_bytes -= text.len();
            self.runs -= 1;
            runs.push(MarkdownRun {
                text,
                bold,
                italic,
                strike,
                underline: underline.then_some(true),
                ..Default::default()
            });
        }
    }

    fn push_image(&mut self, runs: &mut Vec<MarkdownRun>, drawing: Node<'a, 'input>) {
        let alt = drawing
            .descendants()
            .find(|node| node.has_tag_name("docPr"))
            .and_then(|node| node.attribute("descr").or_else(|| node.attribute("title")))
            .unwrap_or_default()
            .chars()
            .take(256)
            .collect::<String>();
        let part = drawing
            .descendants()
            .find(|node| {
                node.is_element()
                    && node.tag_name().name() == "blip"
                    && matches!(
                        node.tag_name().namespace(),
                        Some(DRAWING_NS | STRICT_DRAWING_NS)
                    )
            })
            .and_then(|node| {
                node.attribute((DOC_REL_NS, "embed"))
                    .or_else(|| node.attribute((STRICT_DOC_REL_NS, "embed")))
            })
            .and_then(|id| self.rels.get(id))
            .filter(|rel| rel.kind == "image")
            .map(|rel| rel.path.clone());
        let id = part.and_then(|part| {
            if let Some(id) = self.image_ids.get(&part) {
                return id.clone();
            }
            let id = self.read_image(&part);
            self.image_ids.insert(part, id.clone());
            id
        });
        if self.runs > 0 {
            if let Some(id) = id {
                self.runs -= 1;
                runs.push(MarkdownRun {
                    text: alt,
                    href: format!("attachment:{id}"),
                    image: true,
                    ..Default::default()
                });
                return;
            }
        }
        self.omitted = true;
        self.push_text(runs, alt, false, false, false, false);
    }

    fn read_image(&mut self, part: &str) -> Option<String> {
        let data = self
            .office
            .read_part(part, self.image_bytes.min(IMAGE_BYTES))
            .ok()?;
        let reader = ImageReader::new(Cursor::new(&data))
            .with_guessed_format()
            .ok()?;
        let mime = match reader.format()? {
            ImageFormat::Png => "image/png",
            ImageFormat::Jpeg => "image/jpeg",
            _ => return None,
        };
        let (width, height) = reader.into_dimensions().ok()?;
        let pixels = u64::from(width) * u64::from(height);
        if pixels == 0 || pixels > self.image_pixels || width > 8192 || height > 8192 {
            return None;
        }
        self.image_pixels -= pixels;
        self.image_bytes -= data.len();
        let id = format!("docx-{:x}", Sha256::digest(&data));
        if !self.images.iter().any(|image| image.id == id) {
            self.images.push(EmbeddedImage {
                id: id.clone(),
                uri: format!("data:{mime};base64,{}", STANDARD.encode(&data)),
            });
        }
        Some(id)
    }

    fn table(&mut self, rows: &[Node<'a, 'input>]) -> MarkdownBlock {
        let mut table = MarkdownBlock {
            kind: "table".into(),
            ..Default::default()
        };
        for source in rows {
            let header = child(*source, "trPr")
                .and_then(|node| child(node, "tblHeader"))
                .is_some_and(enabled);
            let mut row = MarkdownRow {
                header,
                ..Default::default()
            };
            let mut columns = 0;
            for cell in source.children().filter(|node| w(*node, "tc")) {
                let span = child(cell, "tcPr")
                    .and_then(|node| value(node, "gridSpan"))
                    .and_then(|value| value.parse::<usize>().ok())
                    .unwrap_or(1)
                    .max(1);
                if span > MAX_TABLE_COLUMNS - columns {
                    self.omitted = true;
                    break;
                }
                columns += span;
                let mut item = MarkdownCell {
                    span: (span > 1).then_some(span),
                    ..Default::default()
                };
                for paragraph in cell.descendants().filter(|node| w(*node, "p")) {
                    let block = self.paragraph(paragraph);
                    if !item.runs.is_empty() {
                        self.push_text(&mut item.runs, "\n".into(), false, false, false, false);
                    }
                    self.push_text(&mut item.runs, block.marker, false, false, false, false);
                    item.runs.extend(block.runs);
                }
                row.cells.push(item);
            }
            if !row.cells.is_empty() {
                table.rows.push(row);
            }
        }
        table
    }
}

enum Section<'a, 'input: 'a> {
    Paragraph(Node<'a, 'input>),
    Table(Vec<Node<'a, 'input>>),
}

fn sections<'a, 'input: 'a>(body: Node<'a, 'input>) -> Vec<Section<'a, 'input>> {
    let mut sections = Vec::new();
    for block in body.descendants().filter(|node| {
        (w(*node, "p") || w(*node, "tbl"))
            && !node
                .ancestors()
                .skip(1)
                .take_while(|node| *node != body)
                .any(|parent| {
                    w(parent, "p") || w(parent, "tbl") || w(parent, "del") || w(parent, "moveFrom")
                })
    }) {
        if w(block, "p") {
            sections.push(Section::Paragraph(block));
        } else {
            let rows: Vec<_> = block
                .descendants()
                .filter(|node| {
                    w(*node, "tr")
                        && node.ancestors().find(|ancestor| w(*ancestor, "tbl")) == Some(block)
                })
                .collect();
            sections.extend(
                rows.chunks(ROWS_PER_BLOCK)
                    .map(|chunk| Section::Table(chunk.to_vec())),
            );
        }
    }
    sections
}

fn project(reader: impl Read + Seek, offset: usize) -> Result<DocxView> {
    let mut office = Office::new(reader)?;
    let package = office.part("_rels/.rels")?;
    let root_rels = relationships(&xml(&package)?, "");
    let doc = root_rels
        .values()
        .find(|relation| relation.kind == "officeDocument")
        .ok_or("DocxDocumentMissing")?;
    let main = office.part(&doc.path)?;
    let document = xml(&main)?;
    let root = document.root_element();
    let body = child(root, "body")
        .filter(|_| w(root, "document"))
        .ok_or("DocxDocumentMissing")?;
    let part_rel_path = relationship_path(&doc.path);
    let part_rel_source = office.optional_part(&part_rel_path)?;
    let rels = relationships(&xml(&part_rel_source)?, &doc.path);
    let styles = related_xml(&mut office, &rels, "styles")?;
    let styles = xml(&styles)?;
    let numbering = related_xml(&mut office, &rels, "numbering")?;
    let numbering = xml(&numbering)?;
    let inventory = sections(body);
    if offset > 0 && offset >= inventory.len() {
        return Err("DocxOffsetInvalid".into());
    }
    let mut projection = Projection {
        office,
        rels,
        styles: Styles::new(&styles),
        numbering: Numbering {
            root: numbering.root_element(),
            counters: HashMap::new(),
        },
        images: Vec::new(),
        image_ids: HashMap::new(),
        image_bytes: BATCH_IMAGE_BYTES,
        image_pixels: BATCH_IMAGE_PIXELS,
        text_bytes: TEXT_BYTES,
        runs: RUNS,
        omitted: false,
    };
    for section in inventory.iter().take(offset) {
        match section {
            Section::Paragraph(paragraph) => projection.advance_numbering(*paragraph),
            Section::Table(rows) => {
                for paragraph in rows
                    .iter()
                    .flat_map(|row| row.descendants().filter(|node| w(*node, "p")))
                {
                    projection.advance_numbering(paragraph);
                }
            }
        }
    }
    let mut view = MarkdownDoc::default();
    for section in inventory.iter().skip(offset).take(BLOCKS_PER_READ) {
        if projection.runs == 0 || projection.text_bytes == 0 {
            break;
        }
        let block = match section {
            Section::Paragraph(paragraph) => projection.paragraph(*paragraph),
            Section::Table(rows) => projection.table(rows),
        };
        view.blocks.push(block);
    }
    let end = offset + view.blocks.len();
    Ok(DocxView {
        document: view,
        images: projection.images,
        next_offset: (end < inventory.len()).then_some(end),
        omitted: projection.omitted,
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use image::{ImageEncoder, codecs::png::PngEncoder};
    use std::io::Write;
    use zip::{ZipWriter, write::SimpleFileOptions};

    fn zip_doc(body: &str, styles: &str, numbering: &str, embedded: &[u8]) -> Vec<u8> {
        let main = format!(
            r#"<w:document xmlns:w="{WORD_NS}" xmlns:a="{DRAWING_NS}" xmlns:r="{DOC_REL_NS}"><w:body>{body}</w:body></w:document>"#
        );
        let package = format!(
            r#"<Relationships><Relationship Id="rDocument" Type="{DOC_REL_NS}/officeDocument" Target="/custom/content.xml"/></Relationships>"#
        );
        let relationships = format!(
            r#"<Relationships>
                <Relationship Id="rStyles" Type="{DOC_REL_NS}/styles" Target="styles.xml"/>
                <Relationship Id="rNumbering" Type="{DOC_REL_NS}/numbering" Target="numbering.xml"/>
                <Relationship Id="rLocal" Type="{DOC_REL_NS}/image" Target="../media/image.png"/>
                <Relationship Id="rExternal" Type="{DOC_REL_NS}/image" TargetMode="External" Target="https://example.com/image.png"/>
            </Relationships>"#
        );
        let styles = format!(r#"<w:styles xmlns:w="{WORD_NS}">{styles}</w:styles>"#);
        let numbering = format!(r#"<w:numbering xmlns:w="{WORD_NS}">{numbering}</w:numbering>"#);
        let mut writer = ZipWriter::new(Cursor::new(Vec::new()));
        for (name, bytes) in [
            ("_rels/.rels", package.as_bytes()),
            ("custom/content.xml", main.as_bytes()),
            ("custom/_rels/content.xml.rels", relationships.as_bytes()),
            ("custom/styles.xml", styles.as_bytes()),
            ("custom/numbering.xml", numbering.as_bytes()),
            ("media/image.png", embedded),
        ] {
            writer
                .start_file(name, SimpleFileOptions::default())
                .unwrap();
            writer.write_all(bytes).unwrap();
        }
        writer.finish().unwrap().into_inner()
    }

    #[test]
    fn document_structure_uses_styles_and_local_picture_parts() {
        let mut png = Vec::new();
        PngEncoder::new(&mut png)
            .write_image(&[30, 20, 10], 1, 1, image::ExtendedColorType::Rgb8)
            .unwrap();
        let body = r#"
            <w:p><w:pPr><w:pStyle w:val="Custom"/></w:pPr><w:r><w:t>Quarterly brief</w:t></w:r></w:p>
            <w:p><w:r><w:rPr><w:b/><w:i/><w:u w:val="single"/></w:rPr>
            <w:t>ALPHA</w:t><w:br/><w:t>🧪</w:t><w:tab/><w:t>OMEGA</w:t></w:r>
            <w:del><w:r><w:t>deleted revision</w:t></w:r></w:del></w:p>
            <w:tbl><w:tr><w:trPr><w:tblHeader/></w:trPr><w:tc><w:tcPr><w:gridSpan w:val="2"/></w:tcPr>
            <w:p><w:r><w:t>Combined header</w:t></w:r></w:p></w:tc></w:tr>
            <w:tr><w:tc><w:p><w:r><w:t>Cost</w:t></w:r></w:p></w:tc>
            <w:tc><w:p><w:r><w:t>42</w:t></w:r></w:p></w:tc></w:tr></w:tbl>
            <w:p><w:r><w:drawing><a:blip r:embed="rLocal"/></w:drawing>
            <w:drawing><a:blip r:embed="rExternal"/></w:drawing></w:r></w:p>
        "#;
        let styles = r#"<w:style w:styleId="Custom" w:type="paragraph"><w:basedOn w:val="Heading2"/></w:style>
            <w:style w:styleId="Heading2" w:type="paragraph"><w:name w:val="heading 2"/>
            <w:pPr><w:jc w:val="center"/></w:pPr></w:style>"#;
        let bytes = zip_doc(body, styles, "", &png);
        let mut file = tempfile::tempfile().unwrap();
        file.write_all(&bytes).unwrap();
        let request = serde_json::json!({
            "byte_length": bytes.len(),
            "sha256": format!("{:x}", Sha256::digest(&bytes)),
            "offset": 0
        });
        let view = read(file.try_clone().unwrap(), &request.to_string()).unwrap();
        let blocks = view.document.blocks;
        assert_eq!(blocks.len(), 4);
        assert_eq!(blocks[0].kind, "heading");
        assert_eq!(blocks[0].level, 2);
        assert_eq!(blocks[0].alignments, ["center"]);
        assert_eq!(blocks[1].runs.len(), 1);
        let run = &blocks[1].runs[0];
        assert_eq!(run.text, "ALPHA\n🧪\tOMEGA");
        assert!(run.bold && run.italic && run.underline == Some(true));
        assert!(blocks[2].rows[0].header);
        assert_eq!(blocks[2].rows[0].cells[0].span, Some(2));
        assert_eq!(blocks[2].rows[1].cells[1].runs[0].text, "42");
        assert_eq!(view.images.len(), 1);
        assert!(view.images[0].uri.starts_with("data:image/png;base64,"));
        assert_eq!(
            blocks[3].runs[0].href,
            format!("attachment:{}", view.images[0].id)
        );
        assert!(view.omitted);
        assert_eq!(view.next_offset, None);
        let mut tampered = request;
        tampered["sha256"] = serde_json::Value::String("0".repeat(64));
        assert_eq!(
            read(file, &tampered.to_string()).unwrap_err(),
            "CodexAttachmentChanged"
        );
    }

    #[test]
    fn document_continuation_keeps_numbering_and_does_not_drop_long_tables() {
        let list = (0..51).map(|index| format!(
            r#"<w:p><w:pPr><w:numPr><w:ilvl w:val="0"/><w:numId w:val="4"/></w:numPr></w:pPr>
            <w:r><w:t>Line {index}</w:t></w:r></w:p>"#
        )).collect::<String>();
        let table = (0..17)
            .map(|index| {
                format!("<w:tr><w:tc><w:p><w:r><w:t>Row {index}</w:t></w:r></w:p></w:tc></w:tr>")
            })
            .collect::<String>();
        let numbering = r#"<w:abstractNum w:abstractNumId="2">
            <w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="decimal"/><w:lvlText w:val="%1."/></w:lvl>
            </w:abstractNum><w:num w:numId="4"><w:abstractNumId w:val="2"/><w:lvlOverride w:ilvl="0">
            <w:startOverride w:val="7"/></w:lvlOverride></w:num>"#;
        let bytes = zip_doc(&format!("{list}<w:tbl>{table}</w:tbl>"), "", numbering, &[]);
        let first = project(Cursor::new(&bytes), 0).unwrap();
        assert_eq!(first.document.blocks[0].marker, "7.");
        assert_eq!(first.next_offset, Some(48));
        let last = project(Cursor::new(&bytes), 48).unwrap();
        assert_eq!(last.document.blocks[0].marker, "55.");
        assert_eq!(last.document.blocks[0].runs[0].text, "Line 48");
        assert_eq!(last.document.blocks[3].rows.len(), 16);
        assert_eq!(
            last.document.blocks[4].rows[0].cells[0].runs[0].text,
            "Row 16"
        );
        assert_eq!(last.next_offset, None);
    }
}
