//! Render one approved attachment page without an OS PDF service.
use crate::{Result, codex_attachment::ATTACHMENT_LIMIT, err};
use base64::{Engine as _, engine::general_purpose::STANDARD};
use hayro::hayro_interpret::font::{Glyph, GlyphRun};
use hayro::hayro_interpret::hayro_cmap::{BfString, WritingMode};
use hayro::hayro_interpret::util::TransformExt;
use hayro::hayro_interpret::{
    BlendMode, ClipPath, Context, Device, DrawMode, DrawProps, Image, ImageDrawProps,
    InterpreterCache, InterpreterSettings, SoftMask, interpret_page,
};
use hayro::hayro_syntax::{Pdf, page::Page};
use hayro::kurbo::{BezPath, Point, Rect, Vec2};
use hayro::vello_cpu::color::palette::css::WHITE;
use hayro::{PixmapSettings, RenderCache, RenderSettings};
use image::{RgbaImage, codecs::jpeg::JpegEncoder, imageops};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::fs::File;
use std::io::{Read, Seek};

const MAX_SIDE: f32 = 1600.0;
const MAX_PREVIEW_TEXT: usize = 2800;
const MAX_ATTACHMENT_VIEW_TEXT: usize = 64 * 1024;
const MAX_SEARCH_QUERY: usize = 120;
const MAX_SEARCH_HITS: usize = 256;
const MIN_IMAGE_BYTES: usize = 800;
const MAX_IMAGE_BYTES: usize = 14000;
const MAX_ATTACHMENT_VIEW_IMAGE_BYTES: usize = 2 * 1024 * 1024;
const MAX_OCR_JPEG_BYTES: usize = 2 * 1024 * 1024;

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Request {
    byte_length: u64,
    sha256: String,
    offset: usize,
    image_budget: usize,
    #[serde(default)]
    include_ocr_source: bool,
    #[serde(default)]
    attachment_view: bool,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct SearchRequest {
    byte_length: u64,
    sha256: String,
    query: String,
}

#[derive(Debug, PartialEq, Eq, Serialize)]
struct SearchHit {
    page: usize,
    start: usize,
    end: usize,
}

#[derive(Debug, Serialize)]
pub(crate) struct PdfSearchResult {
    pages: usize,
    hits: Vec<SearchHit>,
    incomplete: bool,
    pages_without_text: Vec<usize>,
}

#[derive(Debug, Serialize)]
pub(crate) struct PdfPage {
    text: String,
    image: String,
    pages: usize,
    next_offset: Option<usize>,
    text_preview_truncated: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    ocr_jpeg: Option<String>,
}

pub(crate) fn read_page(file: File, input: &str) -> Result<PdfPage> {
    let request: Request = serde_json::from_str(input).map_err(|_| "InvalidRequest")?;
    let max_image_bytes = if request.attachment_view {
        MAX_ATTACHMENT_VIEW_IMAGE_BYTES
    } else {
        MAX_IMAGE_BYTES
    };
    if !(MIN_IMAGE_BYTES..=max_image_bytes).contains(&request.image_budget) {
        return Err("CodexAttachmentImageBudget".into());
    }
    let text_limit = if request.attachment_view {
        MAX_ATTACHMENT_VIEW_TEXT
    } else {
        MAX_PREVIEW_TEXT
    };
    render_page(
        verified_bytes(file, request.byte_length, &request.sha256)?,
        request.offset,
        request.image_budget,
        request.include_ocr_source,
        text_limit,
    )
}

pub(crate) fn search(file: File, input: &str) -> Result<PdfSearchResult> {
    let request: SearchRequest = serde_json::from_str(input).map_err(|_| "InvalidRequest")?;
    if request.query.chars().count() > MAX_SEARCH_QUERY {
        return Err("InvalidRequest".into());
    }
    let query: String = request
        .query
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
        .chars()
        .flat_map(char::to_lowercase)
        .collect();
    if query.is_empty() {
        return Err("InvalidRequest".into());
    }
    let bytes = verified_bytes(file, request.byte_length, &request.sha256)?;
    let pdf = Pdf::new(bytes).map_err(|_| "CodexAttachmentPdfUnreadable")?;
    search_pages(&pdf, &query, MAX_SEARCH_HITS)
}

fn verified_bytes(mut file: File, byte_length: u64, digest: &str) -> Result<Vec<u8>> {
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

fn render_page(
    bytes: Vec<u8>,
    offset: usize,
    budget: usize,
    include_ocr_source: bool,
    text_limit: usize,
) -> Result<PdfPage> {
    let pdf = Pdf::new(bytes).map_err(|_| "CodexAttachmentPdfUnreadable")?;
    let pages = pdf.pages().len();
    let page = pdf
        .pages()
        .get(offset)
        .ok_or("CodexAttachmentPdfPageInvalid")?;
    let dimensions = page_dimensions(page).ok_or("CodexAttachmentPdfUnreadable")?;
    let settings = InterpreterSettings::default();
    let text = read_page_text(&pdf, page, dimensions, &settings, text_limit);
    let original = render_image(page, &settings, dimensions.0, dimensions.1)?;
    let text_content = text.text.trim();
    let (image, ocr_jpeg) = encode_preview(
        &original,
        budget,
        include_ocr_source && text_content.is_empty(),
    )?;
    Ok(PdfPage {
        image,
        text: text_content.to_owned(),
        pages,
        next_offset: (offset + 1 < pages).then_some(offset + 1),
        text_preview_truncated: text.truncated,
        ocr_jpeg,
    })
}

fn page_dimensions(page: &Page<'_>) -> Option<(f32, f32)> {
    let (width, height) = page.render_dimensions();
    (width.is_finite() && height.is_finite() && width > 0.0 && height > 0.0)
        .then_some((width, height))
}

fn read_page_text<'a>(
    pdf: &'a Pdf,
    page: &'a Page<'a>,
    (width, height): (f32, f32),
    settings: &InterpreterSettings,
    limit: usize,
) -> TextPreview {
    let bounds = Rect::from_origin_size(Point::ZERO, (f64::from(width), f64::from(height)));
    let cache = InterpreterCache::new();
    let mut context = Context::new(
        page.initial_transform(true).to_kurbo(),
        bounds,
        &cache,
        pdf.xref(),
        settings.clone(),
    );
    let mut text = TextPreview {
        text: String::new(),
        limit,
        characters: 0,
        truncated: false,
        cursor: None,
        bounds,
    };
    interpret_page(page, &mut context, &mut text);
    text
}

struct TextOffset {
    byte: usize,
    start: usize,
    end: usize,
}

// Keep offsets in the displayed page text, including UTF-16 surrogate pairs.
// Lowercasing and collapsing line breaks can change the search string length.
fn searchable_text(text: &str) -> (String, Vec<TextOffset>) {
    let mut lowered = String::new();
    let mut offsets: Vec<TextOffset> = Vec::new();
    let mut start = 0;
    for ch in text.chars() {
        let end = start + ch.len_utf16();
        if ch.is_whitespace() && lowered.ends_with(' ') {
            if let Some(space) = offsets.last_mut() {
                space.end = end;
            }
        } else {
            let search_char = if ch.is_whitespace() { ' ' } else { ch };
            for value in search_char.to_lowercase() {
                offsets.push(TextOffset {
                    byte: lowered.len(),
                    start,
                    end,
                });
                lowered.push(value);
            }
        }
        start = end;
    }
    (lowered, offsets)
}

fn search_pages(pdf: &Pdf, query: &str, max_hits: usize) -> Result<PdfSearchResult> {
    let mut result = PdfSearchResult {
        pages: pdf.pages().len(),
        hits: Vec::new(),
        incomplete: false,
        pages_without_text: Vec::new(),
    };
    if result.pages == 0 {
        return Err("CodexAttachmentPdfUnreadable".into());
    }
    let settings = InterpreterSettings::default();
    let mut hit_limit_reached = false;
    for (page, source) in pdf.pages().iter().enumerate() {
        let Some(dimensions) = page_dimensions(source) else {
            result.incomplete = true;
            continue;
        };
        let page_text =
            read_page_text(pdf, source, dimensions, &settings, MAX_ATTACHMENT_VIEW_TEXT);
        result.incomplete |= page_text.truncated;
        let visible = page_text.text.trim();
        if visible.is_empty() {
            result.pages_without_text.push(page);
            continue;
        }
        if hit_limit_reached {
            continue;
        }
        let (text, offsets) = searchable_text(visible);
        for (byte, _) in text.match_indices(query) {
            let first = offsets.partition_point(|offset| offset.byte < byte);
            let last = offsets.partition_point(|offset| offset.byte < byte + query.len()) - 1;
            let hit = SearchHit {
                page,
                start: offsets[first].start,
                end: offsets[last].end,
            };
            if result.hits.last() == Some(&hit) {
                continue;
            }
            if result.hits.len() == max_hits {
                result.incomplete = true;
                hit_limit_reached = true;
                break;
            }
            result.hits.push(hit);
        }
    }
    Ok(result)
}

fn render_image<'a>(
    page: &'a Page<'a>,
    settings: &InterpreterSettings,
    width: f32,
    height: f32,
) -> Result<RgbaImage> {
    let cache = RenderCache::new();
    let render_settings = RenderSettings::default();
    let scale = f64::from(MAX_SIDE) / f64::from(width.max(height));
    let columns = (f64::from(width) * scale)
        .round()
        .clamp(1.0, f64::from(MAX_SIDE)) as u16;
    let rows = (f64::from(height) * scale)
        .round()
        .clamp(1.0, f64::from(MAX_SIDE)) as u16;
    // Half a pixel keeps floating point rounding from dropping a row or column.
    let x_scale = (f32::from(columns) + 0.5) / width;
    let y_scale = (f32::from(rows) + 0.5) / height;
    if !x_scale.is_finite() || !y_scale.is_finite() {
        return Err("CodexAttachmentPdfUnreadable".into());
    }
    let pixmap = hayro::render(
        page,
        &cache,
        settings,
        &render_settings,
        &PixmapSettings {
            x_scale,
            y_scale,
            bg_color: WHITE,
        },
    );
    RgbaImage::from_raw(
        pixmap.width().into(),
        pixmap.height().into(),
        pixmap.data_as_u8_slice().to_vec(),
    )
    .ok_or_else(|| "CodexAttachmentPdfUnreadable".into())
}

fn encode_preview(
    original: &RgbaImage,
    budget: usize,
    include_ocr_source: bool,
) -> Result<(String, Option<String>)> {
    let mut ocr_jpeg = None;
    let mut reduced = None;
    loop {
        let frame = reduced.as_ref().unwrap_or(original);
        let mut bytes = Vec::new();
        JpegEncoder::new_with_quality(&mut bytes, 82)
            .encode_image(frame)
            .map_err(|_| "CodexAttachmentPdfUnreadable")?;
        if include_ocr_source
            && reduced.is_none()
            && frame.width() > 100
            && frame.height() > 100
            && bytes.len() <= MAX_OCR_JPEG_BYTES
        {
            ocr_jpeg = Some(STANDARD.encode(&bytes));
        }
        if bytes.len() <= budget {
            return Ok((
                format!("data:image/jpeg;base64,{}", STANDARD.encode(bytes)),
                ocr_jpeg,
            ));
        }
        if frame.width() == 1 && frame.height() == 1 {
            return Err("CodexAttachmentImageBudget".into());
        }
        let width = (frame.width() * 72 / 100).max(1);
        let height = (frame.height() * 72 / 100).max(1);
        reduced = Some(imageops::resize(
            original,
            width,
            height,
            imageops::FilterType::Triangle,
        ));
    }
}

struct Cursor {
    origin: Point,
    end: Point,
    along: Vec2,
    em: f64,
}

struct TextPreview {
    text: String,
    limit: usize,
    characters: usize,
    truncated: bool,
    cursor: Option<Cursor>,
    bounds: Rect,
}

impl TextPreview {
    fn push(&mut self, ch: char) {
        if ch == '\0' {
            return;
        }
        if self.characters == self.limit {
            self.truncated = true;
            return;
        }
        self.text.push(ch);
        self.characters += 1;
    }
}

impl Device<'_> for TextPreview {
    fn draw_glyph_run(&mut self, run: &GlyphRun<'_, '_>, props: DrawProps<'_>, _: &DrawMode) {
        for glyph in run.glyphs() {
            if self.truncated {
                break;
            }
            let Some(value) = glyph.as_unicode() else {
                continue;
            };
            let transform = props.transform * glyph.transform();
            let origin = transform * Point::ZERO;
            if !self.bounds.contains(origin) {
                continue;
            }

            // Glyph transforms use 1,000 units per em. Measure gaps along the
            // transformed baseline so rotated and vertical text keeps its lines.
            let vertical = run.writing_mode() == WritingMode::Vertical;
            let axis = if vertical {
                Point::new(0.0, -1000.0)
            } else {
                Point::new(1000.0, 0.0)
            };
            let em_vector = transform * axis - origin;
            let em = em_vector.hypot();
            if !em.is_finite() || em <= 0.0 {
                continue;
            }
            let along = em_vector / em;
            if let Some(last) = &self.cursor {
                let step = origin - last.origin;
                if step.cross(last.along).abs() > last.em * 0.3
                    || step.dot(last.along) < -last.em * 0.4
                {
                    self.push('\n');
                } else if (origin - last.end).dot(last.along) > last.em * 0.19
                    && !self.text.ends_with(char::is_whitespace)
                {
                    self.push(' ');
                }
            }
            match value {
                BfString::Char(ch) => self.push(ch),
                BfString::String(text) => {
                    for ch in text.chars().take(self.limit + 1 - self.characters) {
                        self.push(ch);
                    }
                }
            }
            let advance = if vertical {
                1000.0
            } else {
                match &**glyph {
                    Glyph::Outline(value) => value.advance_width(),
                    Glyph::Type3(value) => value.advance_width(),
                }
                .unwrap_or(500.0)
            };
            self.cursor = Some(Cursor {
                origin,
                end: origin + em_vector * (f64::from(advance) / 1000.0),
                along,
                em,
            });
        }
    }

    fn draw_path(&mut self, _: &BezPath, _: DrawProps<'_>, _: &DrawMode) {}
    fn push_clip_path(&mut self, _: &ClipPath) {}
    fn push_transparency_group(&mut self, _: f32, _: Option<SoftMask<'_>>, _: BlendMode) {}
    fn draw_image(&mut self, _: Image<'_, '_>, _: ImageDrawProps<'_>) {}
    fn pop_clip(&mut self) {}
    fn pop_transparency_group(&mut self) {}
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::{fmt::Write as _, io::Write as _};

    fn fixture_pdf() -> Vec<u8> {
        fixture_pdf_with_first_page(
            "0.2 0.4 0.7 rg 20 20 100 100 re f\nBT /F1 16 Tf 0 0 0 rg 30 230 Td (Page one) Tj 0 -20 Td (Next line) Tj ET\n",
        )
    }

    fn fixture_pdf_with_first_page(first_page: &str) -> Vec<u8> {
        let stream = |data: &str| format!("<< /Length {} >>\nstream\n{data}endstream", data.len());
        let objects = [
            "<< /Type /Catalog /Pages 2 0 R >>".to_owned(),
            "<< /Type /Pages /Kids [3 0 R 4 0 R 5 0 R] /Count 3 >>".to_owned(),
            "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 400] /Resources << /Font << /F1 6 0 R >> >> /Contents 7 0 R >>".to_owned(),
            "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 400] /Rotate 90 /Resources << /Font << /F1 6 0 R >> >> /Contents 8 0 R >>".to_owned(),
            "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 400] /Contents 9 0 R >>".to_owned(),
            "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>".to_owned(),
            stream(first_page),
            stream("BT /F1 16 Tf 30 230 Td (Second page) Tj ET\n"),
            stream("1 0 0 rg 20 40 100 80 re f\n"),
        ];
        let mut pdf = String::from("%PDF-1.4\n");
        let mut offsets = Vec::new();
        for (index, object) in objects.iter().enumerate() {
            offsets.push(pdf.len());
            writeln!(pdf, "{} 0 obj\n{object}\nendobj", index + 1).unwrap();
        }
        let xref = pdf.len();
        writeln!(pdf, "xref\n0 {}\n0000000000 65535 f ", offsets.len() + 1).unwrap();
        for offset in &offsets {
            writeln!(pdf, "{offset:010} 00000 n ").unwrap();
        }
        writeln!(
            pdf,
            "trailer\n<< /Root 1 0 R /Size {} >>\nstartxref\n{xref}\n%%EOF",
            offsets.len() + 1
        )
        .unwrap();
        pdf.into_bytes()
    }

    #[test]
    fn pdf_returns_the_requested_page_text_and_a_budgeted_image() {
        let bytes = fixture_pdf();
        let first = render_page(bytes.clone(), 0, 2800, true, MAX_PREVIEW_TEXT).unwrap();
        assert_eq!(first.pages, 3);
        assert_eq!(first.next_offset, Some(1));
        assert_eq!(first.text, "Page one\nNext line");
        assert!(first.ocr_jpeg.is_none());
        let second = render_page(bytes.clone(), 1, 2800, false, MAX_PREVIEW_TEXT).unwrap();
        assert_eq!(second.text, "Second page");
        assert_eq!(second.next_offset, Some(2));
        let image_only = render_page(bytes.clone(), 2, 800, false, MAX_PREVIEW_TEXT).unwrap();
        assert_eq!(image_only.next_offset, None);
        assert_eq!(image_only.text, "");
        assert!(image_only.ocr_jpeg.is_none());
        for (page, budget) in [(&first, 2800), (&second, 2800), (&image_only, 800)] {
            assert!(!page.text_preview_truncated);
            let jpeg = STANDARD
                .decode(page.image.strip_prefix("data:image/jpeg;base64,").unwrap())
                .unwrap();
            assert!(
                jpeg.len() <= budget
                    && jpeg.starts_with(&[0xff, 0xd8, 0xff])
                    && jpeg.ends_with(&[0xff, 0xd9])
            );
        }
        assert_ne!(first.image, second.image);
        assert_eq!(
            render_page(bytes, 3, 14000, true, MAX_PREVIEW_TEXT).unwrap_err(),
            "CodexAttachmentPdfPageInvalid"
        );
    }

    #[test]
    fn scanned_page_ocr_source_keeps_the_original_resolution_without_changing_the_send_budget() {
        let page = render_page(fixture_pdf(), 2, 800, true, MAX_PREVIEW_TEXT).unwrap();
        let source = STANDARD.decode(page.ocr_jpeg.unwrap()).unwrap();
        let preview = STANDARD
            .decode(page.image.strip_prefix("data:image/jpeg;base64,").unwrap())
            .unwrap();
        assert!(source.len() <= MAX_OCR_JPEG_BYTES);
        assert!(preview.len() <= 800);
        let source = image::load_from_memory(&source).unwrap();
        let preview = image::load_from_memory(&preview).unwrap();
        assert_eq!((source.width(), source.height()), (1200, 1600));
        assert!(preview.width() < source.width() && preview.height() < source.height());
    }

    #[test]
    fn pdf_fd_requires_the_verified_length_and_digest() {
        let bytes = fixture_pdf();
        let mut file = tempfile::tempfile().unwrap();
        file.write_all(&bytes).unwrap();
        let mut request = serde_json::json!({"byte_length": bytes.len(), "sha256": "invalid", "offset": 0, "image_budget": 2800});
        assert_eq!(
            read_page(file.try_clone().unwrap(), &request.to_string()).unwrap_err(),
            "CodexAttachmentChanged"
        );
        request["sha256"] = serde_json::json!(format!("{:x}", Sha256::digest(&bytes)));
        assert!(read_page(file.try_clone().unwrap(), &request.to_string()).is_ok());
        file.set_len(bytes.len() as u64 - 1).unwrap();
        assert_eq!(
            read_page(file, &request.to_string()).unwrap_err(),
            "CodexAttachmentChanged"
        );
        assert_eq!(
            render_page(b"Invalid PDF".to_vec(), 0, 2800, true, MAX_PREVIEW_TEXT).unwrap_err(),
            "CodexAttachmentPdfUnreadable"
        );
    }

    #[test]
    fn local_attachment_view_keeps_the_page_resolution_without_expanding_codex_budget() {
        let bytes = fixture_pdf();
        let mut file = tempfile::tempfile().unwrap();
        file.write_all(&bytes).unwrap();
        let mut request = serde_json::json!({
            "byte_length": bytes.len(),
            "sha256": format!("{:x}", Sha256::digest(&bytes)),
            "offset": 1,
            "image_budget": MAX_ATTACHMENT_VIEW_IMAGE_BYTES,
        });
        assert_eq!(
            read_page(file.try_clone().unwrap(), &request.to_string()).unwrap_err(),
            "CodexAttachmentImageBudget"
        );
        request["attachment_view"] = true.into();
        let page = read_page(file.try_clone().unwrap(), &request.to_string()).unwrap();
        assert_eq!(page.pages, 3);
        assert_eq!(page.next_offset, Some(2));
        let image = STANDARD
            .decode(page.image.strip_prefix("data:image/jpeg;base64,").unwrap())
            .unwrap();
        assert!(image.len() > MAX_IMAGE_BYTES && image.len() <= MAX_ATTACHMENT_VIEW_IMAGE_BYTES);
        let decoded = image::load_from_memory(&image).unwrap();
        assert_eq!(decoded.width().max(decoded.height()), 1600);
        request["image_budget"] = (MAX_ATTACHMENT_VIEW_IMAGE_BYTES + 1).into();
        assert_eq!(
            read_page(file, &request.to_string()).unwrap_err(),
            "CodexAttachmentImageBudget"
        );
    }

    #[test]
    fn document_search_reads_all_text_pages_and_maps_offsets_back_to_the_page() {
        let bytes = fixture_pdf();
        let mut file = tempfile::tempfile().unwrap();
        file.write_all(&bytes).unwrap();
        let mut request = serde_json::json!({
            "byte_length": bytes.len(),
            "sha256": format!("{:x}", Sha256::digest(&bytes)),
            "query": " PAGE ",
        });
        let result = search(file.try_clone().unwrap(), &request.to_string()).unwrap();
        assert_eq!(result.pages, 3);
        assert_eq!(result.pages_without_text, [2]);
        assert!(!result.incomplete);
        assert_eq!(
            result.hits,
            [
                SearchHit {
                    page: 0,
                    start: 0,
                    end: 4
                },
                SearchHit {
                    page: 1,
                    start: 7,
                    end: 11
                },
            ]
        );
        let pdf = Pdf::new(bytes).unwrap();
        let limited = search_pages(&pdf, "page", 1).unwrap();
        assert_eq!(limited.hits, result.hits[..1]);
        assert_eq!(limited.pages_without_text, [2]);
        assert!(limited.incomplete);
        request["query"] = "  ONE\tNEXT  ".into();
        let result = search(file.try_clone().unwrap(), &request.to_string()).unwrap();
        assert_eq!(
            result.hits,
            [SearchHit {
                page: 0,
                start: 5,
                end: 13
            }]
        );
        request["sha256"] = "bad".into();
        assert_eq!(
            search(file, &request.to_string()).unwrap_err(),
            "CodexAttachmentChanged"
        );
    }

    #[test]
    fn search_offsets_count_utf16_across_lowercase_expansion_and_whitespace() {
        let (normalized, offsets) = searchable_text("🙂İ  Foo\nbar");
        assert_eq!(normalized, "🙂i\u{307} foo bar");
        assert_eq!((offsets[1].start, offsets[2].end), (2, 3));
        let (byte, _) = normalized.match_indices("foo bar").next().unwrap();
        let first = offsets.partition_point(|offset| offset.byte < byte);
        let last = offsets.partition_point(|offset| offset.byte < byte + "foo bar".len()) - 1;
        assert_eq!((offsets[first].start, offsets[last].end), (5, 12));
    }

    #[test]
    fn viewer_search_and_text_include_words_beyond_the_codex_excerpt() {
        let content = "BT /F1 10 Tf 30 230 Td (Repeated line for the long page) Tj ET\n"
            .repeat(120)
            + "BT /F1 10 Tf 30 208 Td (Findable tail) Tj ET\n";
        let pdf = Pdf::new(fixture_pdf_with_first_page(&content)).unwrap();
        let page = &pdf.pages()[0];
        let dims = page_dimensions(page).unwrap();
        let settings = InterpreterSettings::default();
        let short = read_page_text(&pdf, page, dims, &settings, MAX_PREVIEW_TEXT);
        assert!(short.truncated && !short.text.contains("Findable tail"));
        let full = read_page_text(&pdf, page, dims, &settings, MAX_ATTACHMENT_VIEW_TEXT);
        assert!(!full.truncated && full.text.ends_with("Findable tail"));
        let results = search_pages(&pdf, "findable tail", MAX_SEARCH_HITS).unwrap();
        assert_eq!(results.hits[0].page, 0);
        let matched = full.text.trim().encode_utf16().collect::<Vec<_>>();
        let hit = &results.hits[0];
        assert_eq!(
            String::from_utf16(&matched[hit.start..hit.end]).unwrap(),
            "Findable tail"
        );
    }
}
