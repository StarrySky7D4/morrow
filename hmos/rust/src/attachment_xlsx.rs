//! Read a bounded worksheet viewport from a verified SpreadsheetML package.
use crate::codex_attachment::{Office, verified_bytes, xml};
use crate::office_package::{related_xml, relationship_attr, relationship_path, relationships};
use crate::{Result, err};
use roxmltree::Node;
use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::fs::File;
use std::io::{Cursor, Read, Seek};
use time::{Date, Duration, Month};

const SHEET_NS: &str = "http://schemas.openxmlformats.org/spreadsheetml/2006/main";
const STRICT_SHEET_NS: &str = "http://purl.oclc.org/ooxml/spreadsheetml/main";
const MAX_ROWS: u32 = 1_048_576;
const MAX_COLUMNS: u32 = 16_384;
const PAGE_ROWS: u32 = 24;
const PAGE_COLUMNS: u32 = 6;
const PAGE_TEXT_BYTES: usize = 4 * 1024 * 1024;
const INVALID: &str = "XlsxWorkbookInvalid";

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Request {
    byte_length: u64,
    sha256: String,
    sheet: Option<usize>,
    row: u32,
    column: u32,
}

#[derive(Debug, Serialize)]
pub(crate) struct SheetView {
    sheets: Vec<String>,
    sheet: usize,
    row: u32,
    column: u32,
    rows: u32,
    columns: u32,
    last_row: u32,
    last_column: u32,
    cells: Vec<Cell>,
}

#[derive(Clone, Copy, PartialEq, Eq, Hash)]
struct Position {
    row: u32,
    column: u32,
}

impl Position {
    fn parse(reference: &str) -> Option<Self> {
        let letters = reference
            .bytes()
            .take_while(u8::is_ascii_alphabetic)
            .count();
        if !(1..=3).contains(&letters) {
            return None;
        }
        let column = reference.as_bytes()[..letters]
            .iter()
            .fold(0, |index, letter| {
                index * 26 + u32::from(letter.to_ascii_uppercase() - b'A' + 1)
            });
        let digits = &reference[letters..];
        if digits.is_empty()
            || digits.len() > 7
            || !digits.bytes().all(|digit| digit.is_ascii_digit())
        {
            return None;
        }
        let row = digits.parse().ok()?;
        Self::checked(row, column)
    }

    fn checked(row: u32, column: u32) -> Option<Self> {
        ((1..=MAX_ROWS).contains(&row) && (1..=MAX_COLUMNS).contains(&column))
            .then_some(Self { row, column })
    }
}

#[derive(Clone, Copy)]
struct Region {
    start: Position,
    end: Position,
}

impl Region {
    fn parse(reference: &str) -> Result<Self> {
        let (first, last) = reference.split_once(':').unwrap_or((reference, reference));
        let start = Position::parse(first).ok_or(INVALID)?;
        let end = Position::parse(last).ok_or(INVALID)?;
        if start.row > end.row || start.column > end.column {
            return Err(INVALID.into());
        }
        Ok(Self { start, end })
    }

    fn intersection(self, other: Self) -> Option<Self> {
        let start = Position {
            row: self.start.row.max(other.start.row),
            column: self.start.column.max(other.start.column),
        };
        let end = Position {
            row: self.end.row.min(other.end.row),
            column: self.end.column.min(other.end.column),
        };
        (start.row <= end.row && start.column <= end.column).then_some(Self { start, end })
    }
}

#[derive(Debug, Serialize)]
struct Cell {
    row: u32,
    column: u32,
    rows: u32,
    columns: u32,
    source_row: u32,
    source_column: u32,
    value: Option<String>,
    formula: Option<String>,
}

impl Cell {
    fn new(region: Region, source: Position) -> Self {
        Self {
            row: region.start.row,
            column: region.start.column,
            rows: region.end.row - region.start.row + 1,
            columns: region.end.column - region.start.column + 1,
            source_row: source.row,
            source_column: source.column,
            value: None,
            formula: None,
        }
    }
}

pub(crate) fn read(file: File, request: &str) -> Result<SheetView> {
    let request: Request = serde_json::from_str(request).map_err(err)?;
    let start = Position::checked(request.row, request.column).ok_or("XlsxCellAddressInvalid")?;
    let bytes = verified_bytes(file, request.byte_length, &request.sha256)?;
    workbook(Cursor::new(bytes), request.sheet, start)
}

fn is(node: Node<'_, '_>, name: &str) -> bool {
    node.is_element()
        && node.tag_name().name() == name
        && matches!(
            node.tag_name().namespace(),
            Some(SHEET_NS | STRICT_SHEET_NS)
        )
}

fn child<'a, 'input: 'a>(node: Node<'a, 'input>, name: &str) -> Option<Node<'a, 'input>> {
    node.children().find(|node| is(*node, name))
}

fn workbook(
    reader: impl Read + Seek,
    requested_sheet: Option<usize>,
    start: Position,
) -> Result<SheetView> {
    let mut office = Office::new(reader)?;
    let package = office.part("_rels/.rels")?;
    let package_rels = relationships(&xml(&package)?, "");
    let part = package_rels
        .values()
        .find(|relation| relation.kind == "officeDocument")
        .ok_or(INVALID)?;
    let book_source = office.part(&part.path)?;
    let book = xml(&book_source)?;
    let root = book.root_element();
    if !is(root, "workbook") {
        return Err(INVALID.into());
    }
    let rels_source = office.part(&relationship_path(&part.path))?;
    let rels = relationships(&xml(&rels_source)?, &part.path);
    let active = child(root, "bookViews")
        .and_then(|views| child(views, "workbookView"))
        .and_then(|view| view.attribute("activeTab"))
        .and_then(|index| index.parse::<usize>().ok())
        .unwrap_or(0);
    let mut active_visible = 0;
    let mut sheets = Vec::new();
    let mut paths = Vec::new();
    for (index, sheet) in child(root, "sheets")
        .ok_or(INVALID)?
        .children()
        .filter(|node| is(*node, "sheet"))
        .enumerate()
    {
        if !matches!(sheet.attribute("state"), None | Some("visible")) {
            continue;
        }
        let relation = relationship_attr(sheet, "id")
            .and_then(|id| rels.get(id))
            .ok_or(INVALID)?;
        if relation.kind != "worksheet" {
            continue;
        }
        let name = sheet
            .attribute("name")
            .filter(|name| !name.is_empty())
            .ok_or(INVALID)?;
        if sheets.len() == 4096 || name.len() > 1024 {
            return Err("XlsxTooManySheets".into());
        }
        if index == active {
            active_visible = sheets.len();
        }
        sheets.push(decode_excel_text(name));
        paths.push(&relation.path);
    }
    let sheet = requested_sheet.unwrap_or(active_visible);
    let source = office.part(paths.get(sheet).ok_or("XlsxWorksheetUnavailable")?)?;
    let worksheet = xml(&source)?;
    let sheet_root = worksheet.root_element();
    if !is(sheet_root, "worksheet") {
        return Err(INVALID.into());
    }

    let strings_source = related_xml(&mut office, &rels, "sharedStrings")?;
    let strings_doc = xml(&strings_source)?;
    let strings: Vec<_> = strings_doc
        .root_element()
        .children()
        .filter(|node| is(*node, "si"))
        .collect();
    let style_source = related_xml(&mut office, &rels, "styles")?;
    let style_doc = xml(&style_source)?;
    let date1904 = child(root, "workbookPr")
        .is_some_and(|props| matches!(props.attribute("date1904"), Some("1" | "true")));
    let formats = CellFormats::new(style_doc.root_element(), date1904);

    let end = Position {
        row: (start.row + PAGE_ROWS - 1).min(MAX_ROWS),
        column: (start.column + PAGE_COLUMNS - 1).min(MAX_COLUMNS),
    };
    let viewport = Region { start, end };
    let mut cells = Vec::new();
    let mut by_source = HashMap::new();
    let mut occupied = [false; (PAGE_ROWS * PAGE_COLUMNS) as usize];
    let mut last = Position { row: 1, column: 1 };
    let slot =
        |row: u32, column: u32| ((row - start.row) * PAGE_COLUMNS + column - start.column) as usize;
    for merged in child(sheet_root, "mergeCells")
        .into_iter()
        .flat_map(|node| node.children())
        .filter(|node| is(*node, "mergeCell"))
    {
        let region = Region::parse(merged.attribute("ref").ok_or(INVALID)?)?;
        last.row = last.row.max(region.end.row);
        last.column = last.column.max(region.end.column);
        if let Some(in_view) = viewport.intersection(region) {
            for row in in_view.start.row..=in_view.end.row {
                for column in in_view.start.column..=in_view.end.column {
                    let slot = &mut occupied[slot(row, column)];
                    if *slot {
                        return Err(INVALID.into());
                    }
                    *slot = true;
                }
            }
            by_source.insert(region.start, cells.len());
            cells.push(Cell::new(in_view, region.start));
        }
    }
    for row in start.row..=end.row {
        for column in start.column..=end.column {
            if !occupied[slot(row, column)] {
                let position = Position { row, column };
                by_source.insert(position, cells.len());
                cells.push(Cell::new(
                    Region {
                        start: position,
                        end: position,
                    },
                    position,
                ));
            }
        }
    }

    let mut text_bytes = 0;
    visit_cells(sheet_root, |position, cell| {
        let formula = child(cell, "f");
        let raw = child(cell, "v");
        let inline = child(cell, "is");
        if formula.is_none() && raw.is_none() && inline.is_none() {
            return Ok(());
        }
        last.row = last.row.max(position.row);
        last.column = last.column.max(position.column);
        if let Some(index) = by_source.get(&position) {
            let target = &mut cells[*index];
            if target.value.is_some() || target.formula.is_some() {
                return Err(INVALID.into());
            }
            target.formula = formula.map(|node| node.text().unwrap_or_default().to_owned());
            target.value = cell_value(
                cell,
                raw.and_then(|node| {
                    node.text()
                        .or_else(|| (cell.attribute("t") == Some("str")).then_some(""))
                }),
                inline,
                &strings,
                &formats,
            )?;
            text_bytes += target.value.as_ref().map_or(0, String::len)
                + target.formula.as_ref().map_or(0, String::len);
            if text_bytes > PAGE_TEXT_BYTES {
                return Err("XlsxViewportTextTooLarge".into());
            }
        }
        Ok(())
    })?;
    if start.row > last.row || start.column > last.column {
        return Err("XlsxCellOutsideSheet".into());
    }
    cells.retain(|cell| cell.row <= last.row && cell.column <= last.column);
    cells.sort_unstable_by_key(|cell| (cell.row, cell.column));
    Ok(SheetView {
        sheets,
        sheet,
        row: start.row,
        column: start.column,
        rows: end.row.min(last.row) - start.row + 1,
        columns: end.column.min(last.column) - start.column + 1,
        last_row: last.row,
        last_column: last.column,
        cells,
    })
}

fn visit_cells<'a, 'input: 'a>(
    root: Node<'a, 'input>,
    mut visit: impl FnMut(Position, Node<'a, 'input>) -> Result<()>,
) -> Result<()> {
    let sheet_data = child(root, "sheetData").ok_or(INVALID)?;
    let mut previous_row = 0;
    for row in sheet_data.children().filter(|node| is(*node, "row")) {
        let cells = row.children().filter(|node| is(*node, "c"));
        let row_index = match row.attribute("r") {
            Some(value) => value.parse::<u32>().map_err(|_| INVALID)?,
            None => cells
                .clone()
                .filter_map(|node| node.attribute("r"))
                .next()
                .and_then(Position::parse)
                .map_or(previous_row + 1, |position| position.row),
        };
        if !(1..=MAX_ROWS).contains(&row_index) {
            return Err(INVALID.into());
        }
        previous_row = row_index;
        let mut previous_column = 0;
        for cell in cells {
            let position = match cell.attribute("r") {
                Some(address) => Position::parse(address),
                None => Position::checked(row_index, previous_column + 1),
            }
            .filter(|position| position.row == row_index)
            .ok_or(INVALID)?;
            previous_column = position.column;
            visit(position, cell)?;
        }
    }
    Ok(())
}

/// SpreadsheetML stores certain control characters and literal underscores as _xHHHH_.
fn decode_excel_text(value: &str) -> String {
    if !value.contains("_x") {
        return value.to_owned();
    }
    let mut units = Vec::new();
    let mut remaining = value;
    while let Some(index) = remaining.find("_x") {
        units.extend(remaining[..index].encode_utf16());
        remaining = &remaining[index..];
        if let Some(escape) = remaining
            .get(..7)
            .filter(|escape| escape.as_bytes()[6] == b'_')
        {
            if let Some(unit) = escape
                .get(2..6)
                .filter(|hex| hex.bytes().all(|digit| digit.is_ascii_hexdigit()))
                .and_then(|hex| u16::from_str_radix(hex, 16).ok())
            {
                units.push(unit);
                remaining = &remaining[7..];
                continue;
            }
        }
        units.push(u16::from(b'_'));
        remaining = &remaining[1..];
    }
    units.extend(remaining.encode_utf16());
    String::from_utf16_lossy(&units)
}

fn rich_text(node: Node<'_, '_>) -> String {
    let mut text = String::new();
    for part in node.children() {
        let run = if is(part, "t") {
            Some(part)
        } else if is(part, "r") {
            child(part, "t")
        } else {
            None
        };
        if let Some(value) = run.and_then(|run| run.text()) {
            text.push_str(&decode_excel_text(value));
        }
    }
    text
}

fn cell_value(
    cell: Node<'_, '_>,
    raw: Option<&str>,
    inline: Option<Node<'_, '_>>,
    strings: &[Node<'_, '_>],
    formats: &CellFormats,
) -> Result<Option<String>> {
    let kind = cell.attribute("t");
    if kind == Some("inlineStr") {
        return Ok(inline.map(rich_text));
    }
    let Some(value) = raw else {
        return Ok(None);
    };
    let display = match kind {
        Some("s") => rich_text(
            *strings
                .get(value.parse::<usize>().map_err(|_| INVALID)?)
                .ok_or(INVALID)?,
        ),
        Some("b") if matches!(value, "0" | "false") => "FALSE".to_owned(),
        Some("b") if matches!(value, "1" | "true") => "TRUE".to_owned(),
        None | Some("n") => formats.display(cell.attribute("s"), value),
        _ => decode_excel_text(value),
    };
    Ok(Some(display))
}

#[derive(Clone, Copy)]
enum Format {
    Raw,
    Decimal(usize),
    Percent(usize),
    Date,
    Time,
    DateTime,
}

impl Format {
    fn from_id(id: u32, custom: Option<&str>) -> Self {
        if let Some(code) = custom {
            let canonical = code.to_ascii_lowercase();
            return match canonical.as_str() {
                "yyyy-mm-dd" | "yyyy/m/d" | "m/d/yy" | "mm-dd-yy" => Self::Date,
                "h:mm" | "hh:mm" | "h:mm:ss" | "hh:mm:ss" => Self::Time,
                "yyyy-mm-dd h:mm:ss" | "yyyy-mm-dd hh:mm:ss" | "m/d/yy h:mm" => Self::DateTime,
                "0.0" => Self::Decimal(1),
                "0.00" => Self::Decimal(2),
                "0%" => Self::Percent(0),
                "0.0%" => Self::Percent(1),
                "0.00%" => Self::Percent(2),
                _ => Self::Raw,
            };
        }
        match id {
            1 => Self::Decimal(0),
            2 => Self::Decimal(2),
            9 => Self::Percent(0),
            10 => Self::Percent(2),
            14..=17 => Self::Date,
            18..=21 => Self::Time,
            22 => Self::DateTime,
            _ => Self::Raw,
        }
    }
}

struct CellFormats {
    values: Vec<Format>,
    date1904: bool,
}

impl CellFormats {
    fn new(root: Node<'_, '_>, date1904: bool) -> Self {
        let codes: HashMap<u32, &str> = child(root, "numFmts")
            .into_iter()
            .flat_map(|node| node.children())
            .filter(|node| is(*node, "numFmt"))
            .filter_map(|node| {
                Some((
                    node.attribute("numFmtId")?.parse().ok()?,
                    node.attribute("formatCode")?,
                ))
            })
            .collect();
        let values = child(root, "cellXfs")
            .into_iter()
            .flat_map(|node| node.children())
            .filter(|node| is(*node, "xf"))
            .map(|node| {
                let id = node
                    .attribute("numFmtId")
                    .and_then(|value| value.parse().ok())
                    .unwrap_or(0);
                Format::from_id(id, codes.get(&id).copied())
            })
            .collect();
        Self { values, date1904 }
    }

    fn display(&self, style: Option<&str>, raw: &str) -> String {
        let index = style
            .and_then(|value| value.parse::<usize>().ok())
            .unwrap_or(0);
        let format = self.values.get(index).copied().unwrap_or(Format::Raw);
        if let Format::Raw = format {
            return raw.to_owned();
        }
        let Ok(value) = raw.parse::<f64>() else {
            return raw.to_owned();
        };
        if !value.is_finite() {
            return raw.to_owned();
        }
        match format {
            Format::Raw => raw.to_owned(),
            Format::Decimal(digits) => format!("{value:.digits$}"),
            Format::Percent(digits) if (value * 100.0).is_finite() => {
                format!("{:.digits$}%", value * 100.0)
            }
            Format::Percent(_) => raw.to_owned(),
            _ => format_serial(value, format, self.date1904).unwrap_or_else(|| raw.to_owned()),
        }
    }
}

fn format_serial(value: f64, format: Format, date1904: bool) -> Option<String> {
    if !(0.0..=3_000_000.0).contains(&value) {
        return None;
    }
    let seconds_of_day = 86_400;
    let elapsed = (value * seconds_of_day as f64).round() as i64;
    let seconds = elapsed % seconds_of_day;
    let clock = format!(
        "{:02}:{:02}:{:02}",
        seconds / 3600,
        seconds / 60 % 60,
        seconds % 60
    );
    if let Format::Time = format {
        return Some(clock);
    }
    let days = if matches!(format, Format::Date) {
        value.floor() as i64
    } else {
        elapsed / seconds_of_day
    };
    let date = if !date1904 && days == 60 {
        "1900-02-29".to_owned()
    } else {
        let date = if date1904 {
            Date::from_calendar_date(1904, Month::January, 1)
                .ok()?
                .checked_add(Duration::days(days))?
        } else {
            let real_days = days - i64::from(days > 60);
            Date::from_calendar_date(1899, Month::December, 31)
                .ok()?
                .checked_add(Duration::days(real_days))?
        };
        date.to_string()
    };
    Some(if matches!(format, Format::DateTime) {
        format!("{date} {clock}")
    } else {
        date
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::office_package::DOC_REL_NS;
    use sha2::{Digest, Sha256};
    use std::io::Write;
    use zip::{ZipWriter, write::SimpleFileOptions};

    fn test_workbook() -> Vec<u8> {
        let mut archive = ZipWriter::new(Cursor::new(Vec::new()));
        let relationships = format!(
            "<Relationships>
               <Relationship Id='r7' Type='{DOC_REL_NS}/worksheet' Target='../grid/later.xml'/>
               <Relationship Id='r2' Type='{DOC_REL_NS}/worksheet' Target='/grid/earlier.xml'/>
               <Relationship Id='r8' Type='{DOC_REL_NS}/worksheet' Target='secret.xml'/>
               <Relationship Id='text' Type='{DOC_REL_NS}/sharedStrings' Target='./stringTable.xml'/>
               <Relationship Id='styles' Type='{DOC_REL_NS}/styles' Target='/styles.xml'/>
             </Relationships>"
        );
        let book = format!(
            "<workbook xmlns='{SHEET_NS}' xmlns:r='{DOC_REL_NS}'><workbookPr date1904='1'/>
               <bookViews><workbookView activeTab='2'/></bookViews><sheets>
                 <sheet name='Sheet α' r:id='r7'/><sheet name='Hidden' r:id='r8' state='veryHidden'/>
                 <sheet name='Actual active' r:id='r2'/>
               </sheets>
             </workbook>"
        );
        let earlier = format!(
            "<worksheet xmlns='{SHEET_NS}'><dimension ref='A1:A1'/><sheetData>
               <row r='1'><c r='A1' t='s'><v>0</v></c><c r='D1' s='1'><v>0</v></c></row>
               <row><c t='b'><v>1</v></c><c><f>2+3</f><v>5</v></c>
                 <c r='F2' t='inlineStr'><is><t>Line_x000D_One</t></is></c></row>
               <row r='4'><c r='B4'><f>SUM(A1:A3)</f><v/></c>
                 <c r='C4' t='str'><f>IF(TRUE,&quot;&quot;,1)</f><v/></c></row>
               <row r='1048576'><c r='XFD1048576' t='e'><v>#N/A</v></c></row>
             </sheetData><mergeCells><mergeCell ref='A1:C1'/></mergeCells></worksheet>"
        );
        let later = format!(
            "<worksheet xmlns='{SHEET_NS}'><sheetData><row r='3'>
               <c r='B3' t='inlineStr'><is><t>Other sheet</t></is></c>
             </row></sheetData></worksheet>"
        );
        let strings = format!(
            "<sst xmlns='{SHEET_NS}'><si><r><t xml:space='preserve'>One </t></r>
               <r><t>two_x005F_x0020__xD83E__xDDEA_</t></r><rPh><t>phonetics</t></rPh></si></sst>"
        );
        let styles = format!(
            "<styleSheet xmlns='{SHEET_NS}'><cellXfs><xf numFmtId='0'/><xf numFmtId='14'/></cellXfs></styleSheet>"
        );
        for (name, source) in [
            (
                "_rels/.rels",
                format!(
                    "<Relationships><Relationship Id='book' Type='{DOC_REL_NS}/officeDocument' Target='/office/book.xml'/></Relationships>"
                ),
            ),
            ("office/_rels/book.xml.rels", relationships),
            ("office/book.xml", book),
            ("grid/earlier.xml", earlier),
            ("grid/later.xml", later),
            ("office/stringTable.xml", strings),
            ("styles.xml", styles),
        ] {
            archive
                .start_file(name, SimpleFileOptions::default())
                .unwrap();
            archive.write_all(source.as_bytes()).unwrap();
        }
        archive.finish().unwrap().into_inner()
    }

    fn at(view: &SheetView, row: u32, column: u32) -> &Cell {
        view.cells
            .iter()
            .find(|cell| cell.row == row && cell.column == column)
            .unwrap()
    }

    #[test]
    fn resolves_opc_sheet_order_and_projects_sparse_cells_and_merged_anchors() {
        let bytes = test_workbook();
        let start = Position::checked(1, 1).unwrap();
        let view = workbook(Cursor::new(&bytes), None, start).unwrap();
        assert_eq!(view.sheets, ["Sheet α", "Actual active"]);
        assert_eq!(view.sheet, 1);
        assert_eq!((view.rows, view.columns), (24, 6));
        assert_eq!((view.last_row, view.last_column), (MAX_ROWS, MAX_COLUMNS));
        assert_eq!(at(&view, 1, 1).columns, 3);
        assert_eq!(at(&view, 1, 1).value.as_deref(), Some("One two_x0020_🧪"));
        assert_eq!(at(&view, 1, 4).value.as_deref(), Some("1904-01-01"));
        assert_eq!(at(&view, 2, 1).value.as_deref(), Some("TRUE"));
        assert_eq!(at(&view, 2, 2).value.as_deref(), Some("5"));
        assert_eq!(at(&view, 2, 2).formula.as_deref(), Some("2+3"));
        assert_eq!(at(&view, 2, 6).value.as_deref(), Some("Line\rOne"));
        assert_eq!(at(&view, 4, 2).value, None);
        assert_eq!(at(&view, 4, 2).formula.as_deref(), Some("SUM(A1:A3)"));
        assert_eq!(at(&view, 4, 3).value.as_deref(), Some(""));
        assert!(
            !view
                .cells
                .iter()
                .any(|cell| cell.row == 1 && cell.column == 2)
        );

        let cropped = workbook(
            Cursor::new(&bytes),
            Some(1),
            Position::checked(1, 2).unwrap(),
        )
        .unwrap();
        let anchor = at(&cropped, 1, 2);
        assert_eq!((anchor.source_column, anchor.columns), (1, 2));
        assert_eq!(anchor.value, at(&view, 1, 1).value);

        let far = workbook(
            Cursor::new(&bytes),
            Some(1),
            Position::checked(MAX_ROWS, MAX_COLUMNS).unwrap(),
        )
        .unwrap();
        assert_eq!((far.rows, far.columns), (1, 1));
        assert_eq!(far.cells[0].value.as_deref(), Some("#N/A"));

        let other = workbook(Cursor::new(&bytes), Some(0), start).unwrap();
        assert_eq!((other.last_row, other.last_column), (3, 2));
        assert_eq!(at(&other, 3, 2).value.as_deref(), Some("Other sheet"));
        assert!(workbook(Cursor::new(&bytes), Some(2), start).is_err());
    }

    #[test]
    fn reads_only_the_pinned_workbook_and_preserves_known_date_formats() {
        let bytes = test_workbook();
        let mut file = tempfile::tempfile().unwrap();
        file.write_all(&bytes).unwrap();
        let request = serde_json::json!({
            "byte_length": bytes.len(), "sha256": format!("{:x}", Sha256::digest(&bytes)),
            "sheet": null, "row": 1, "column": 1,
        });
        assert_eq!(
            read(file.try_clone().unwrap(), &request.to_string())
                .unwrap()
                .sheet,
            1
        );
        let mut tampered = request;
        tampered["sha256"] = serde_json::json!("0".repeat(64));
        assert_eq!(
            read(file, &tampered.to_string()).unwrap_err(),
            "CodexAttachmentChanged"
        );
        assert!(Position::parse("XFE1").is_none());
        assert!(Position::parse("A1048577").is_none());
        assert_eq!(
            format_serial(60.0, Format::Date, false).as_deref(),
            Some("1900-02-29")
        );
        assert_eq!(
            format_serial(61.0, Format::Date, false).as_deref(),
            Some("1900-03-01")
        );
        assert_eq!(
            format_serial(0.5, Format::Time, true).as_deref(),
            Some("12:00:00")
        );
    }
}
