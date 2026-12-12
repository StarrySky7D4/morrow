use crate::{
    CardView, Engine, Reply, Result, editor_draft, editor_draft_staging, editor_intent, err, font,
    library_appearance, library_appearance_backup, music_bridge, plugin_content_task, query_plan_v2, query_v2,
};
use morrow_core::{
    content::{CardRecord, MAX_RECORD_BYTES},
    store::{CardReadSnapshot, Census, FrozenCard, ReadPoint, Store},
};
use serde::{Deserialize, Serialize};
use std::cmp::Reverse;
use std::vec::IntoIter;

pub(crate) const LEGACY_CARD_LIMIT: usize = 256;
pub(crate) const WORKSPACE_CARD_LIMIT: usize = 10_000;
const PAGE_ROWS: usize = 32;
const PAGE_BYTES: usize = crate::LIMIT - 1024;

pub(crate) fn skip_in_idea_workspace(card: &CardRecord) -> Result<bool> {
    if editor_draft::is_journal(card) {
        editor_draft::validate_journal(card).map_err(err)?;
    } else if editor_draft_staging::is_journal(card) {
        editor_draft_staging::validate_journal(card).map_err(err)?;
    } else if editor_draft_staging::decision::is_journal(card) {
        editor_draft_staging::decision::validate_journal(card).map_err(err)?;
    } else if crate::editor_draft_history::is_marker(card) {
        crate::editor_draft_history::validate_marker(card)?;
    } else if editor_intent::is_journal(card) {
        editor_intent::validate_journal(card)?;
    } else if music_bridge::is_library(card) {
        music_bridge::validate_library(card)?;
    } else if crate::music_windows::is_seed(card) {
        crate::music_windows::decode(card)?;
    } else if library_appearance::is_profile(card) {
        library_appearance::decode(card)?;
    } else if library_appearance_backup::is_snapshot(card) {
        library_appearance_backup::validate_snapshot(card)?;
    } else if !font::is_preference(card) {
        return Ok(plugin_content_task::is_external_card(card));
    }
    Ok(true)
}

// Both the gallery and query planner consume the same pinned business records.
// Auxiliary journals are validated even when they fall between business pages.
pub(crate) struct Source {
    snapshot: CardReadSnapshot,
    entries: IntoIter<FrozenCard>,
    exhausted: bool,
    count: usize,
    limit: usize,
    creation_order: bool,
}

impl Source {
    pub(crate) fn open(store: &Store, limit: usize, creation_order: bool) -> Result<Self> {
        Ok(Self {
            snapshot: store.open_card_snapshot().map_err(err)?,
            entries: Vec::new().into_iter(),
            exhausted: false,
            count: 0,
            limit,
            creation_order,
        })
    }

    pub(crate) fn next_card(&mut self) -> Result<Option<FrozenCard>> {
        loop {
            for entry in self.entries.by_ref() {
                if skip_in_idea_workspace(entry.card())? {
                    continue;
                }
                if self.count == self.limit {
                    return Err("DevelopmentCardLimit".into());
                }
                self.count += 1;
                return Ok(Some(entry));
            }
            if self.exhausted {
                return Ok(None);
            }
            let page = self
                .snapshot
                .next_page(PAGE_ROWS as u32, MAX_RECORD_BYTES)
                .map_err(err)?;
            self.entries = page.entries.into_iter();
            self.exhausted = page.done;
        }
    }

    pub(crate) fn finish(self) -> Result<()> {
        self.finish_census().map(|_| ())
    }

    pub(crate) fn readpoint(&self) -> &ReadPoint {
        self.snapshot.readpoint()
    }

    pub(crate) fn finish_census(self) -> Result<Census> {
        let census = self.snapshot.finish().map_err(err)?;
        self.snapshot.close().map_err(err)?;
        Ok(census)
    }
}

impl query_plan_v2::Backend for Source {
    fn next_candidate(&mut self) -> Result<Option<query_v2::Candidate>> {
        let Some(entry) = self.next_card()? else {
            return Ok(None);
        };
        let summary = entry.card().summary();
        if summary.format_version != 2 {
            return Err("UnsupportedVersion".into());
        }
        Ok(Some(query_v2::Candidate {
            id: summary.id,
            title: summary.title,
            format_version: summary.format_version,
            properties: entry.card().body(),
        }))
    }

    fn invoke(
        &mut self,
        _: query_plan_v2::Phase,
        request: query_v2::Request,
    ) -> Result<query_v2::Response> {
        query_v2::execute(request).map_err(err)
    }

    fn most_recent_first(&self, mut ids: Vec<String>) -> Result<Vec<String>> {
        if !self.creation_order {
            ids.reverse();
            return Ok(ids);
        }
        let mut ranked = ids
            .into_iter()
            .map(|id| {
                let sequence = self.snapshot.first_card_sequence(&id).map_err(err)?;
                Ok((Reverse(sequence), id))
            })
            .collect::<Result<Vec<_>>>()?;
        ranked.sort_unstable_by_key(|(sequence, _)| *sequence);
        Ok(ranked.into_iter().map(|(_, id)| id).collect())
    }
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub(crate) struct PageRequest {
    token: String,
    index: usize,
}

impl PageRequest {
    fn validate(&self) -> Result<()> {
        if self.token.is_empty()
            || self.token.len() > 64
            || !self.token.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'-')
            || self.index > WORKSPACE_CARD_LIMIT
        {
            return Err("InvalidWorkspacePage".into());
        }
        Ok(())
    }
}

#[derive(Debug, Serialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub(crate) enum Projection {
    Page { token: String, index: usize, done: bool },
    Delta,
}

pub(crate) struct Catalog {
    source: Source,
    pending: Option<CardView>,
    token: String,
    index: usize,
}

impl Catalog {
    fn new(engine: &Engine, token: String) -> Result<Self> {
        Ok(Self {
            source: Source::open(engine.host.store_local(), engine.card_limit(), false)?,
            pending: None,
            token,
            index: 0,
        })
    }

    fn read(mut self) -> Result<(Reply, Option<Self>)> {
        let mut reply = Reply::empty("not_committed");
        let mut bytes = 0;
        let mut done = false;
        while reply.cards.len() < PAGE_ROWS {
            let card = match self.pending.take() {
                Some(card) => card,
                None => match self.source.next_card()? {
                    Some(entry) => CardView::from_record(entry.card())?,
                    None => {
                        done = true;
                        break;
                    }
                },
            };
            let size = serde_json::to_vec(&card).map_err(err)?.len() + 1;
            // An intact individual card can be sent by itself even if its JSON
            // encoding exceeds the page target. Further cards go on a new page.
            if !reply.cards.is_empty() && bytes + size > PAGE_BYTES {
                self.pending = Some(card);
                break;
            }
            bytes += size;
            reply.cards.push(card);
        }

        reply.workspace = Some(Projection::Page {
            token: self.token.clone(),
            index: self.index,
            done,
        });
        if done {
            self.source.finish()?;
            return Ok((reply, None));
        }
        self.index += 1;
        Ok((reply, Some(self)))
    }
}

impl Engine {
    pub(crate) fn card_limit(&self) -> usize {
        if self.workspace_mode { WORKSPACE_CARD_LIMIT } else { LEGACY_CARD_LIMIT }
    }

    pub(crate) fn workspace_request(&mut self, cancel: bool, page: PageRequest) -> Result<Reply> {
        if !self.workspace_mode {
            return Err("WorkspaceNotOpen".into());
        }
        page.validate()?;
        if cancel {
            if self.catalog.as_ref().is_some_and(|scan| scan.token == page.token) {
                self.catalog.take().unwrap().source.snapshot.close().map_err(err)?;
            }
            return Ok(Reply::empty(self.effect));
        }
        if page.index == 0 {
            // A new read takes ownership even if the caller lost the previous
            // transport reply. An obsolete token can no longer read or close it.
            if let Some(old) = self.catalog.take() {
                old.source.snapshot.close().map_err(err)?;
            }
            self.catalog = Some(Catalog::new(self, page.token.clone())?);
        }
        if !self.catalog.as_ref().is_some_and(|scan| scan.token == page.token && scan.index == page.index) {
            return Err("WorkspacePageChanged".into());
        }
        let (reply, next) = self.catalog.take().unwrap().read()?;
        self.catalog = next;
        Ok(reply)
    }
}

#[cfg(test)]
mod tests {
    use super::Projection;
    use crate::{Engine, Reply, Request};
    use serde_json::{Value, json};

    fn run(engine: &mut Engine, wire: Value) -> Reply {
        engine.execute(serde_json::from_value(wire).unwrap()).unwrap()
    }

    fn create(engine: &mut Engine, index: usize, description: &str) -> Reply {
        run(engine, json!({
            "action":"create", "id":format!("card-{index:03}"), "operation":format!("create-{index:03}"),
            "title":format!("Title {index:03}"), "description":description, "category":"灵感", "stage":"待整理"
        }))
    }

    fn page(engine: &mut Engine, token: &str, index: usize) -> (Vec<crate::CardView>, bool) {
        let reply = run(engine, json!({"action":"workspace_page", "workspace":{"token":token, "index":index}}));
        let Some(Projection::Page { token: actual, index: actual_index, done }) = reply.workspace else {
            panic!("expected a catalog page");
        };
        assert_eq!(actual, token);
        assert_eq!(actual_index, index);
        (reply.cards, done)
    }

    #[test]
    fn workspace_projects_original_card_appearance_across_pages_updates_and_reopen() {
        use morrow_core::content::CardRecord;
        use morrow_workbench_plugin::tasks_v2;
        use prost::Message;

        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("hmos-development.sqlite");
        let mut engine = Engine::open(&path).unwrap();
        engine.workspace_mode = true;
        let properties = tasks_v2::Properties {
            version: 2,
            category: "灵感".into(),
            stage: "待整理".into(),
            icon: 3,
            color: 0xff329a75,
            ..Default::default()
        };
        let card = CardRecord::new("styled", "idea", 2, "Card", properties.encode_to_vec()).unwrap();
        engine.host.store_local_mut().create_local("add-styled", &card).unwrap();
        let verify = |view: &crate::CardView| {
            let json = serde_json::to_value(view).unwrap();
            assert_eq!(json["icon"], 3);
            assert_eq!(json["color"], 0xff329a75u32);
        };
        let (cards, done) = page(&mut engine, "styled-page", 0);
        assert!(done);
        verify(&cards[0]);
        let delta = run(&mut engine, json!({
            "action":"favorite", "id":"styled", "operation":"favorite-styled",
            "flag":true, "source":cards[0].source
        }));
        verify(&delta.cards[0]);
        drop(engine);
        let mut reopened = Engine::open(&path).unwrap();
        reopened.workspace_mode = true;
        let current = run(&mut reopened, json!({"action":"workspace_card", "id":"styled"}));
        verify(&current.cards[0]);
        assert!(current.cards[0].favorite);
    }

    #[test]
    fn workspace_pages_pin_membership_and_revisions_after_the_legacy_ceiling() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("hmos-development.sqlite");
        let mut engine = Engine::open(&path).unwrap();
        engine.workspace_mode = true;
        let mut original = String::new();
        for index in 0..260 {
            let reply = create(&mut engine, index, "Catalog fixture");
            assert!(matches!(reply.workspace, Some(Projection::Delta)));
            assert_eq!(reply.cards.len(), 1);
            if index == 100 {
                original = reply.cards[0].source.clone();
            }
        }

        let (mut cards, first_done) = page(&mut engine, "scan-a", 0);
        assert!(!first_done);
        assert_eq!(cards.len(), 32);
        let favorite = json!({"action":"favorite", "id":"card-100", "operation":"favorite-100", "flag":true, "source":original});
        let changed = run(&mut engine, favorite.clone());
        assert!(changed.cards[0].favorite);
        assert_eq!(changed.receipt_revision, "2");
        let replay = run(&mut engine, favorite);
        assert_eq!(replay.receipt_revision, changed.receipt_revision);
        assert_eq!(replay.cards[0].source, changed.cards[0].source);
        create(&mut engine, 260, "New after the snapshot");

        let mut index = 1;
        loop {
            let (rows, done) = page(&mut engine, "scan-a", index);
            cards.extend(rows);
            if done { break; }
            index += 1;
        }
        assert_eq!(cards.len(), 260);
        assert_eq!(cards[100].source, original);
        assert!(!cards[100].favorite);
        assert_eq!(cards.last().unwrap().id, "card-259");
        assert!(engine.catalog.is_none());

        let current = run(&mut engine, json!({"action":"workspace_card", "id":"card-100"}));
        assert!(current.cards[0].favorite);
        assert_eq!(current.cards[0].source, changed.cards[0].source);
        let query = run(&mut engine, json!({"action":"query", "section":"概览", "filter":"全部", "sort":"收藏优先"}));
        assert_eq!(query.ids.len(), 261);
        assert_eq!(query.ids.first().unwrap(), "card-100");
        assert_eq!(query.ids[1], "card-260");

        drop(engine);
        let mut reopened = Engine::open(&path).unwrap();
        reopened.workspace_mode = true;
        let query = run(&mut reopened, json!({"action":"query", "section":"概览", "filter":"仅收藏", "sort":"最近添加"}));
        assert_eq!(query.ids, ["card-100"]);
    }

    #[test]
    fn workspace_recent_order_survives_reopening_and_later_card_revisions() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("hmos-development.sqlite");
        let mut engine = Engine::open(&path).unwrap();
        for (id, title) in [
            ("z-oldest", "Same title"),
            ("m-middle", "A different title"),
            ("a-newest", "Same title"),
        ] {
            run(&mut engine, json!({
                "action":"create", "id":id, "operation":format!("create-{id}"),
                "title":title, "category":"灵感", "stage":"待整理"
            }));
        }
        let query = |engine: &mut Engine, section: &str, sort: &str| {
            run(engine, json!({
                "action":"query", "section":section, "filter":"全部", "sort":sort
            })).ids
        };
        assert_eq!(
            query(&mut engine, "概览", "最近添加"),
            ["z-oldest", "m-middle", "a-newest"]
        );

        drop(engine);
        let mut engine = Engine::open(&path).unwrap();
        engine.workspace_mode = true;
        for id in ["a-newest", "z-oldest"] {
            let source = engine.read_card(id).unwrap().source;
            let reply = run(&mut engine, json!({
                "action":"favorite", "id":id, "operation":format!("favorite-{id}"),
                "flag":true, "source":source
            }));
            assert_eq!(reply.receipt_revision, "2");
        }
        let check_order = |engine: &mut Engine| {
            assert_eq!(
                query(engine, "概览", "最近添加"),
                ["a-newest", "m-middle", "z-oldest"]
            );
            assert_eq!(
                query(engine, "概览", "标题排序"),
                ["m-middle", "a-newest", "z-oldest"]
            );
            assert_eq!(
                query(engine, "概览", "收藏优先"),
                ["a-newest", "z-oldest", "m-middle"]
            );
            assert_eq!(
                query(engine, "已收藏", "最近添加"),
                ["a-newest", "z-oldest"]
            );
        };
        check_order(&mut engine);
        drop(engine);
        let mut reopened = Engine::open(&path).unwrap();
        reopened.workspace_mode = true;
        check_order(&mut reopened);
    }

    #[test]
    fn workspace_page_budget_and_cursor_replacement_keep_full_cards() {
        let dir = tempfile::tempdir().unwrap();
        let mut engine = Engine::open(&dir.path().join("hmos-development.sqlite")).unwrap();
        engine.workspace_mode = true;
        let body = "汉字0123456789".repeat(900);
        for index in 0..36 {
            create(&mut engine, index, &body);
        }
        fn assert_invalid(engine: &mut Engine, token: &str, index: usize) {
            let request: Request = serde_json::from_value(json!({
                "action":"workspace_page", "workspace":{"token":token, "index":index}
            })).unwrap();
            assert_eq!(engine.execute(request).unwrap_err(), "WorkspacePageChanged");
        }

        let (first, done) = page(&mut engine, "old", 0);
        assert!(!done);
        assert!(first.len() < 32, "large rows use the byte budget before the row budget");
        assert_invalid(&mut engine, "old", 2);
        let mut count = 0;
        for index in 0..=36 {
            let reply = run(&mut engine, json!({"action":"workspace_page", "workspace":{"token":"new", "index":index}}));
            assert!(serde_json::to_vec(&reply).unwrap().len() <= crate::LIMIT);
            assert!(reply.cards.iter().all(|card| card.description == body));
            if index == 0 {
                assert_invalid(&mut engine, "old", 1);
                run(&mut engine, json!({"action":"workspace_cancel", "workspace":{"token":"old", "index":1}}));
                assert_eq!(reply.cards[0].source, first[0].source);
            }
            count += reply.cards.len();
            if matches!(reply.workspace, Some(Projection::Page { done: true, .. })) { break; }
        }
        assert_eq!(count, 36);
        assert!(engine.catalog.is_none());
        page(&mut engine, "cancelled", 0);
        run(&mut engine, json!({"action":"workspace_cancel", "workspace":{"token":"cancelled", "index":1}}));
        assert_invalid(&mut engine, "cancelled", 1);
        assert!(engine.catalog.is_none());
    }
}
