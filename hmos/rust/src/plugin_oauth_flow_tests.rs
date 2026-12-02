use super::{accounts::{Enrollment, Refresh, State}, *};
use crate::plugin_oauth_secret;
use morrow_core::store::Store;
use serde_json::json;
use std::{collections::BTreeMap, sync::{Arc, atomic::{AtomicUsize, Ordering}}};
use tokio::{io::{AsyncReadExt, AsyncWriteExt}, net::TcpStream};

async fn read_form(socket: &mut TcpStream) -> BTreeMap<String, String> {
    let mut input = Vec::new();
    let mut chunk = [0; 2048];
    loop {
        let n = socket.read(&mut chunk).await.unwrap();
        assert_ne!(n, 0);
        input.extend_from_slice(&chunk[..n]);
        assert!(input.len() < 8192);
        let Some(end) = input.windows(4).position(|window| window == b"\r\n\r\n") else { continue; };
        let head = std::str::from_utf8(&input[..end]).unwrap();
        assert!(head.starts_with("POST /token HTTP/1.1\r\n"));
        let length: usize = head.lines().filter_map(|line| line.split_once(':'))
            .find(|(name, _)| name.eq_ignore_ascii_case("content-length")).unwrap().1.trim().parse().unwrap();
        let body = end + 4;
        if input.len() >= body + length {
            return url::form_urlencoded::parse(&input[body..body + length]).into_owned().collect();
        }
    }
}

async fn token_reply(stream: &mut TcpStream, generation: usize) {
    let body = json!({
        "access_token": format!("test-access-{generation}"),
        "refresh_token": format!("test-refresh-{generation}"),
        "expires_in": 60,
        "token_type": "Bearer",
        "scope": "cards.read"
    }).to_string();
    let reply = format!("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{body}", body.len());
    stream.write_all(reply.as_bytes()).await.unwrap();
}

#[tokio::test]
async fn original_pkce_flow_persists_and_rotates_only_the_exact_reviewed_account() {
    let scratch = tempfile::tempdir().unwrap();
    let path = scratch.path().join("oauth.sqlite");
    let mut store = Store::open(&path, Default::default()).unwrap();
    let listener = TcpListener::bind((Ipv4Addr::LOCALHOST, 0)).await.unwrap();
    let origin = format!("http://{}", listener.local_addr().unwrap());
    let provider = Provider::fixture(&origin);
    let package = [7; 32];
    let now = 1000;
    let enrollment = Enrollment::new(&store, provider, package, now, 600_000).await.unwrap();
    let account = enrollment.account.clone();
    let fields: BTreeMap<_, _> = enrollment.browser_url().query_pairs().into_owned().collect();
    assert_eq!(fields["code_challenge_method"], "S256");
    assert_eq!(fields["response_type"], "code");
    assert_eq!(fields["scope"], "cards.read");
    assert!(fields["redirect_uri"].starts_with("http://127.0.0.1:"));

    let exchanges = Arc::new(AtomicUsize::new(0));
    let observed = Arc::clone(&exchanges);
    let original = fields.clone();
    let provider_job = tokio::spawn(async move {
        for generation in 0..3 {
            let (mut stream, _) = listener.accept().await.unwrap();
            let form = read_form(&mut stream).await;
            assert_eq!(form["client_id"], original["client_id"]);
            if generation == 0 {
                assert_eq!(form["grant_type"], "authorization_code");
                assert_eq!(form["code"], "test-code");
                assert_eq!(form["redirect_uri"], original["redirect_uri"]);
                assert_eq!(URL_SAFE_NO_PAD.encode(Sha256::digest(form["code_verifier"].as_bytes())), original["code_challenge"]);
            } else {
                assert_eq!(form["grant_type"], "refresh_token");
                assert_eq!(form["refresh_token"], format!("test-refresh-{}", generation - 1));
            }
            observed.fetch_add(1, Ordering::Relaxed);
            token_reply(&mut stream, generation).await;
        }
    });
    let browser = reqwest::Client::builder().no_proxy().redirect(reqwest::redirect::Policy::none()).build().unwrap();
    let mut callback = Url::parse(&fields["redirect_uri"]).unwrap();
    callback.query_pairs_mut().append_pair("state", &fields["state"])
        .append_pair("iss", "https://wrong.example").append_pair("code", "test-code");
    let browser_flow = async {
        assert_eq!(browser.get(callback.clone()).send().await.unwrap().status(), 400);
        assert_eq!(exchanges.load(Ordering::Relaxed), 0);
        callback.set_query(None);
        callback.query_pairs_mut().append_pair("state", &fields["state"])
            .append_pair("iss", &origin).append_pair("code", "test-code");
        assert_eq!(browser.get(callback).send().await.unwrap().status(), 200);
    };
    let (received, ()) = tokio::join!(enrollment.receive(CancellationToken::new()), browser_flow);
    let ready = received.unwrap().commit(&mut store, now + 1).unwrap();
    assert_eq!((ready.state, ready.revision), (State::Ready, 1));

    drop(store);
    let mut store = Store::open_existing(&path, Default::default()).unwrap();
    let library = store.tls_store_identity().unwrap();
    let scope = plugin_oauth_secret::resource_scope(&library, &package, &origin);
    let record = store.load_outbound_authority(&account.reference()).unwrap().unwrap();
    assert_eq!(plugin_oauth_secret::bearer(&library, scope, &record).unwrap().as_str(), "Bearer test-access-0");
    assert!(plugin_oauth_secret::bearer(&[8; 32], scope, &record).is_err());
    assert!(plugin_oauth_secret::bearer(&library, [7; 32], &record).is_err());

    let next_time = ready.access_expires_ms.unwrap() + 1;
    let Refresh::Start(rotation) = account.begin_refresh(&mut store, next_time).unwrap() else {
        panic!("expected a single refresh claim");
    };
    assert!(matches!(account.begin_refresh(&mut store, next_time).unwrap(), Refresh::Pending(_)));
    let claim = store.load_outbound_authority(&account.reference()).unwrap().unwrap();
    assert!(plugin_oauth_secret::bearer(&library, scope, &claim).is_err());
    let rotated = rotation.exchange(next_time, CancellationToken::new()).await.commit(&mut store, next_time + 1).unwrap();
    assert_eq!((rotated.state, rotated.revision), (State::Ready, 3));

    let finish_time = rotated.access_expires_ms.unwrap() + 1;
    let Refresh::Start(last) = account.begin_refresh(&mut store, finish_time).unwrap() else {
        panic!("expected the next generation");
    };
    let late = last.exchange(finish_time, CancellationToken::new()).await;
    assert_eq!(account.sign_out(&mut store, 4, finish_time).unwrap().state, State::SignedOut);
    assert!(late.commit(&mut store, finish_time + 1).is_err());
    assert_eq!(account.status(&store, finish_time + 2).unwrap().state, State::SignedOut);
    provider_job.await.unwrap();
    assert_eq!(exchanges.load(Ordering::Relaxed), 3);
}

#[tokio::test]
async fn cancelling_the_original_listener_prevents_any_token_exchange() {
    let provider = Provider::fixture("http://127.0.0.1:38492");
    let login = Login::new(provider).await.unwrap();
    let cancel = CancellationToken::new();
    cancel.cancel();
    assert!(matches!(login.complete(1000, 5000, cancel).await, Err(Error::Expired)));
}
