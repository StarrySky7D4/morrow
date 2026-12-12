//! Locate only image destinations whose exact source slice is known.
use super::{
    MAX_DEPTH, MAX_EVENTS, MAX_JSON_BYTES, MAX_LINK_BYTES, MAX_RUNS, Result, limit, parser,
    safe_href, text_limit,
};
use pulldown_cmark::{CowStr, Event, LinkType, Tag, TagEnd};
use serde::Serialize;
use std::collections::BTreeMap;

/// The destination alone, excluding angle brackets, in ArkUI UTF-16 offsets.
#[derive(Debug, Serialize)]
pub(crate) struct AttachmentImageSpan {
    pub start: usize,
    pub end: usize,
    pub href: String,
}

pub(crate) fn attachment_image_spans(input: &str) -> Result<Vec<AttachmentImageSpan>> {
    text_limit(input)?;
    let mut events = parser(input).into_offset_iter();
    let mut destinations = BTreeMap::new();
    let (mut count, mut depth, mut images, mut link_bytes) = (0, 0usize, 0usize, 0);
    while let Some((event, range)) = events.next() {
        count += 1;
        limit(count <= MAX_EVENTS, "Events")?;
        let tag = match event {
            Event::Start(tag) => {
                depth += 1;
                limit(depth <= MAX_DEPTH, "Depth")?;
                tag
            }
            Event::End(end) => {
                depth -= 1;
                if end == TagEnd::Image {
                    images -= 1;
                }
                continue;
            }
            _ => continue,
        };
        let image = matches!(tag, Tag::Image { .. });
        if image {
            images += 1;
        }
        let (Tag::Image {
            dest_url,
            title,
            link_type,
            id,
        }
        | Tag::Link {
            dest_url,
            title,
            link_type,
            id,
        }) = tag
        else {
            continue;
        };
        link_bytes += dest_url.len() + title.len();
        limit(link_bytes <= MAX_LINK_BYTES, "Links")?;

        // pulldown borrows the actual destination from the document, including
        // for a resolved reference. Escapes and entities can yield an owned,
        // decoded string without a provable offset. Never search the alt or title.
        let CowStr::Borrowed(href) = dest_url else {
            continue;
        };
        if !href
            .split_once(':')
            .is_some_and(|(scheme, _)| scheme.eq_ignore_ascii_case("attachment"))
        {
            continue;
        }
        let enclosing = match link_type {
            LinkType::Inline => range,
            LinkType::Reference | LinkType::Collapsed | LinkType::Shortcut => {
                let Some(def) = events.reference_definitions().get(&id) else {
                    continue;
                };
                def.span.clone()
            }
            _ => continue,
        };
        let Some(start) = href.as_ptr().addr().checked_sub(input.as_ptr().addr()) else {
            continue;
        };
        if start < enclosing.start || start >= enclosing.end || href.len() > enclosing.end - start {
            continue;
        }
        let end = start + href.len();
        if input.get(start..end) != Some(href) {
            continue;
        }
        // One definition can serve several images. Leave it alone if a link or
        // an image inside another image's alt text also depends on it.
        let eligible = image && images == 1;
        let only_images = destinations.entry((start, end)).or_insert(true);
        *only_images &= eligible;
    }

    // The sorted disjoint ranges let us count UTF-16 units in one forward pass.
    let mut spans = Vec::new();
    let (mut cursor, mut units) = (0, 0);
    for ((start, end), only_images) in destinations {
        let href = &input[start..end];
        if !only_images || safe_href(href, true) != href {
            continue;
        }
        let gap = input
            .get(cursor..start)
            .ok_or("MarkdownStructure:Overlap")?;
        let from = units + gap.encode_utf16().count();
        units = from + href.encode_utf16().count();
        cursor = end;
        limit(spans.len() < MAX_RUNS, "Runs")?;
        spans.push(AttachmentImageSpan {
            start: from,
            end: units,
            href: href.to_owned(),
        });
    }
    limit(
        serde_json::to_vec(&spans)
            .map_err(|_| "MarkdownSerialization")?
            .len()
            <= MAX_JSON_BYTES,
        "JSON",
    )?;
    Ok(spans)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::markdown::{MAX_GRAPHEMES, MAX_INPUT_BYTES, project};

    fn check(marked: &str) {
        let mut sections = marked.split('«');
        let mut input = sections.next().unwrap().to_owned();
        let mut expected = Vec::new();
        for section in sections {
            let (href, tail) = section.split_once('»').unwrap();
            let start = input.encode_utf16().count();
            input.push_str(href);
            expected.push((start, input.encode_utf16().count(), href));
            input.push_str(tail);
        }
        let spans = attachment_image_spans(&input).unwrap();
        assert_eq!(
            spans
                .iter()
                .map(|s| (s.start, s.end, s.href.as_str()))
                .collect::<Vec<_>>(),
            expected,
            "{input}"
        );
    }

    #[test]
    fn image_destinations_have_exact_utf16_offsets_with_titles_brackets_and_unicode() {
        check(concat!(
            "😀e\u{301} ![attachment:图😀.png](«attachment:图😀.png» \"attachment:图😀.png\")\r\n",
            "![图](<«attachment:photo (a) b.png»> 'attachment:outside')",
            "![two](«attachment:a(b(c))d.png» (caption)) ",
            "![three](\n  «attachment:%E5%9B%BE%20%231.png»\n) ",
            "[![四](«ATTACHMENT:one»)](attachment:outer) ",
            "![one](«attachment:one»)![again](«attachment:one»)"
        ));
    }

    #[test]
    fn only_used_image_definitions_are_located_once_and_in_source_order() {
        check(concat!(
            "[first]: <«attachment:图 (1).png»> \"attachment:图 (1).png\"\n",
            "[other]: «attachment:z»\n",
            "[first]: attachment:duplicate\n",
            "[unused]: attachment:unused\n\n",
            "![other] ![alt][FIRST] ![first][] ![first] ![inline](«attachment:one»)\n\n",
            "![last][x]\n\n[x]:\n  «attachment:two»\n  'attachment:two'"
        ));
    }

    #[test]
    fn text_code_links_and_shared_definitions_are_not_rewritten() {
        check(concat!(
            "attachment:plain [link](attachment:link) <attachment:auto> ",
            "![attachment:alt](https://example.org/a.png \"attachment:title\") ",
            "![nested ![](attachment:alt)](«attachment:outer») ",
            "\x60![](attachment:code)\x60 ![ok](«attachment:yes»)\n\n",
            "~~~markdown\n![bad](attachment:fence)\n~~~\n\n",
            "    ![bad](attachment:indented)\n\n",
            "\\![bad](attachment:not-image) ![a][mix] [b][mix] [c][two] ![d][two]\n\n",
            "[mix]: attachment:shared\n[two]: <attachment:shared2>\n"
        ));
    }

    #[test]
    fn reject_decoded_or_malformed_destinations_without_searching_for_a_matching_literal() {
        check(concat!(
            "![attachment:foo(bar)](attachment:foo\\(bar\\) \"attachment:foo(bar)\") ",
            "![attachment:x&y](attachment:x&amp;y \"attachment:x&y\") ",
            "![](attachment:) ![](attachment:%GG) ![](attachment:%00) ",
            "![](attachment:%c0%80) ![](https://example.org/a.png)"
        ));
    }

    #[test]
    fn encoded_windows_separators_are_only_accepted_as_opaque_image_aliases() {
        let alias = "attachment:C%3A%5Cphotos%5c%E5%9B%BE%201.png";
        assert_eq!(safe_href(alias, true), alias);
        assert!(safe_href(alias, false).is_empty());
        let doc = project(&format!("[ordinary]({alias}) ![image]({alias})")).unwrap();
        let runs = &doc.blocks[0].runs;
        assert_eq!(runs.iter().filter(|r| !r.href.is_empty()).count(), 1);
        assert!(runs.iter().any(|r| r.image && r.href == alias));
        check(&format!("[ordinary]({alias}) ![image](«{alias}»)"));
        for bad in [
            r"attachment:C:\photos%5Cpic.png",
            "attachment:C%3A%5Cpic%00.png",
            "attachment:C%3A%5Cpic%0a.png",
            "attachment:C%3A%5Cpic%C2%80.png",
            "attachment://bad%5Cexample.org/a",
            "attachment:abc%5C%ZZ",
            "file:///C%3A%5Cpic.png",
            "https://example.org/abc%5Cpic.png",
            "http://example.org/%5cpic.png",
            "mailto:x%5C@example.org",
        ] {
            assert!(safe_href(bad, false).is_empty(), "{bad:?}");
            assert!(safe_href(bad, true).is_empty(), "{bad:?}");
        }
    }

    #[test]
    fn bounded_parser_rejects_excessive_input_nesting_events_and_reference_expansion() {
        let error = |text: &str| attachment_image_spans(text).unwrap_err();
        assert_eq!(
            error(&"x".repeat(MAX_INPUT_BYTES + 1)),
            "MarkdownLimit:InputBytes"
        );
        assert_eq!(
            error(&"x".repeat(MAX_GRAPHEMES + 1)),
            "MarkdownLimit:Grapheme"
        );
        assert_eq!(
            error(&format!("{}a", "> ".repeat(MAX_DEPTH + 1))),
            "MarkdownLimit:Depth"
        );
        assert_eq!(
            error(&"x\n\n".repeat(MAX_EVENTS / 3 + 1)),
            "MarkdownLimit:Events"
        );
        let repeated = format!(
            "{}\n\n[a]: attachment:{}",
            "![a] ".repeat(100),
            "b".repeat(700)
        );
        assert_eq!(error(&repeated), "MarkdownLimit:Links");
    }
}
