use super::*;
use crate::{Idea, persistence, tasks_v2};

fn candidate(id: &str, title: &str, version: u32, favorite: bool) -> Candidate {
    let idea = Idea {
        id: id.into(),
        title: title.into(),
        description: "İnput".into(),
        category: "进行中".into(),
        stage: "计划中".into(),
        favorite,
        todos: vec!["same".into(), "same".into()],
        completed: vec!["same".into()],
        ..Default::default()
    };
    let old = persistence::encode(&idea, None).unwrap();
    let mut properties = if version == 2 {
        let base = tasks_v2::Baseline::capture(id, 1, &old).unwrap();
        tasks_v2::migrate(&base, id, 1, title, &old).unwrap()
    } else {
        old
    };
    properties.extend_from_slice(&[0xa0, 0x06, 1]); // Unknown protobuf field 100.
    Candidate {
        id: id.into(),
        title: title.into(),
        format_version: version,
        properties,
    }
}

fn filter(candidates: Vec<Candidate>, choice: &str, text: &str, sort: &str) -> Request {
    Request::Filter {
        conditions: Conditions {
            section: "小项目".into(),
            filter: choice.into(),
            text: text.into(),
            sort: sort.into(),
        },
        candidates,
    }
}

fn check(request: Request, ids: &[&str]) {
    let bytes = encode_request(&request).unwrap();
    assert_eq!(decode_request(&bytes).unwrap(), request);
    let response = Response {
        ids: ids.iter().map(|id| id.to_string()).collect(),
    };
    query_v2::CANDIDATE_DECODES.set(0);
    assert_eq!(
        process(&bytes).unwrap(),
        encode_response(&response).unwrap()
    );
    if let Request::Filter { candidates, .. } = request {
        assert_eq!(query_v2::CANDIDATE_DECODES.get(), candidates.len());
    }
}

#[test]
fn mixed_filter_preserves_field_separators_case_and_stage_rules() {
    let cards = vec![
        candidate("old", "ΟΣ", 1, false),
        candidate("new", "ΟΣ", 2, true),
    ];
    for (choice, text, expected) in [
        ("全部", "ος i\u{307}nput   ", &["old", "new"][..]),
        ("全部", "οσ", &[]),
        ("有待办", "", &["new"]),
        ("已完成", "", &["old"]),
        ("计划中", "", &["new"]),
    ] {
        check(filter(cards.clone(), choice, text, "最近添加"), expected);
    }
}

#[test]
fn original_query_keeps_asset_name_spacing_and_validation_order() {
    let mut r = crate::Request {
        action: crate::Action::Query,
        current: Default::default(),
        proposed: Default::default(),
        text: "summary FIRST second".into(),
        flag: false,
        now_ms: 0,
        ideas: vec![Idea {
            id: "idea".into(),
            title: "Title".into(),
            category: "进行中".into(),
            stage: "计划中".into(),
            conclusion: "Summary".into(),
            assets: ["First", "Second"]
                .into_iter()
                .map(|name| crate::Asset {
                    id: name.into(),
                    name: name.into(),
                    kind: "file".into(),
                    bytes: 1,
                })
                .collect(),
            ..Default::default()
        }],
        section: "小项目".into(),
        filter: "文件".into(),
        sort: "最近添加".into(),
    };
    assert_eq!(crate::execute(r.clone()).unwrap().ids, ["idea"]);
    r.ideas[0].deleted = true;
    r.section = "unknown".into();
    assert!(crate::execute(r.clone()).unwrap().ids.is_empty());
    r.ideas[0].assets[1].id = "First".into();
    assert_eq!(crate::execute(r).unwrap_err(), "invalid attachment");
}

#[test]
fn stable_title_order_is_utf16_and_favorites_keep_snapshot_order() {
    let cards = vec![
        candidate("old", "\u{e000}", 1, false),
        candidate("first", "\u{10000}", 2, true),
        candidate("second", "\u{10000}", 1, false),
        candidate("last", "\u{e001}", 2, true),
    ];
    for (sort, ids) in [
        ("标题排序", ["first", "second", "old", "last"]),
        ("收藏优先", ["first", "last", "old", "second"]),
        ("最近添加", ["old", "first", "second", "last"]),
    ] {
        check(filter(cards.clone(), "全部", "", sort), &ids);
        let keys = cards
            .iter()
            .map(|c| query_v2::sort_key(c).unwrap())
            .collect();
        check(
            Request::Sort {
                sort: sort.into(),
                keys,
            },
            &ids,
        );
    }
}

fn rejected(bytes: &[u8], error: &'static str) {
    assert_eq!(decode_request(bytes), Err(error));
    assert_eq!(process(bytes), Err(error));
}

#[test]
fn full_nonmatching_page_still_checks_every_body_and_input_limits() {
    let mut cards: Vec<_> = (0..query_v2::MAX_ITEMS)
        .map(|n| candidate(&n.to_string(), "Title", 1, false))
        .collect();
    let wire = |cards| encode_wire(&filter(cards, "仅收藏", "absent", "最近添加")).unwrap();
    check(filter(cards.clone(), "仅收藏", "absent", "最近添加"), &[]);
    cards.last_mut().unwrap().properties = vec![0xff];
    rejected(&wire(cards.clone()), "properties");
    cards.last_mut().unwrap().format_version = 3;
    rejected(&wire(cards.clone()), "unsupported query format");
    *cards.last_mut().unwrap() = candidate("migrated", "Title", 2, false);
    cards.last_mut().unwrap().id = "wrong-owner".into();
    rejected(&wire(cards.clone()), "unsupported migration origin");
    cards.last_mut().unwrap().id = "0".into();
    rejected(&wire(cards.clone()), "duplicate query identity");
    cards.push(cards[0].clone());
    rejected(&wire(cards), "query item budget");
    rejected(&vec![0; MAX_BYTES + 1], "query frame budget");
}

#[test]
fn noncanonical_frame_preserves_validation_error_precedence() {
    let invalid_sort = Request::Sort {
        sort: "invalid".into(),
        keys: vec![SortKey {
            id: "".into(),
            title: "".into(),
            favorite: false,
        }],
    };
    rejected(&encode_wire(&invalid_sort).unwrap(), "unknown query sort");
    for (section, expected) in [
        ("小项目", "noncanonical query request"),
        ("invalid", "invalid query conditions"),
    ] {
        let mut message = Builder::new_default();
        let mut r = message.init_root::<wire::request::Builder>();
        r.set_version(2);
        r.set_digest(&digest());
        r.set_action(wire::Action::Filter);
        let mut c = r.reborrow().init_conditions();
        c.set_section(section);
        c.set_filter("全部");
        c.set_text("");
        c.set_sort("最近添加");
        r.reborrow().init_candidates(0);
        r.set_sort("inactive field");
        let mut bytes = serialize::write_message_to_words(&message);
        rejected(&bytes, expected);
        bytes.push(0);
        rejected(&bytes, "trailing query bytes");
    }
}
