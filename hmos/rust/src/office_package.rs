//! Resolve internal Office part relationships within a verified ZIP package.
use crate::Result;
use crate::codex_attachment::Office;
use roxmltree::{Document, Node};
use std::collections::HashMap;
use std::io::{Read, Seek};

pub(crate) const DOC_REL_NS: &str =
    "http://schemas.openxmlformats.org/officeDocument/2006/relationships";
pub(crate) const STRICT_DOC_REL_NS: &str =
    "http://purl.oclc.org/ooxml/officeDocument/relationships";

pub(crate) fn relationship_attr<'a, 'input: 'a>(
    node: Node<'a, 'input>,
    name: &str,
) -> Option<&'a str> {
    node.attribute((DOC_REL_NS, name))
        .or_else(|| node.attribute((STRICT_DOC_REL_NS, name)))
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

pub(crate) struct Relationship {
    pub(crate) kind: String,
    pub(crate) path: String,
}

pub(crate) fn relationships(source: &Document<'_>, owner: &str) -> HashMap<String, Relationship> {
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

pub(crate) fn relationship_path(part: &str) -> String {
    match part.rsplit_once('/') {
        Some((parent, name)) => format!("{parent}/_rels/{name}.rels"),
        None => format!("_rels/{part}.rels"),
    }
}

pub(crate) fn related_xml(
    office: &mut Office<impl Read + Seek>,
    rels: &HashMap<String, Relationship>,
    kind: &str,
) -> Result<String> {
    match rels.values().find(|relation| relation.kind == kind) {
        Some(relation) => office.part(&relation.path),
        None => Ok("<empty/>".into()),
    }
}
