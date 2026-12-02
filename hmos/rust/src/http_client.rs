//! The outbound-only portion of the desktop network_node HTTP client.
use std::net::{IpAddr, SocketAddr};

use futures_util::StreamExt;
use morrow_core::{
    io::{self, Header, HttpOutcome, HttpSubmission, Status},
    outbound_authority::proto::Endpoint,
};
use reqwest::header::{HeaderMap, HeaderName, HeaderValue};
use url::{Host, Url};

use crate::plugin_endpoints::{canonical_origin, public_ip};

const MAX_DNS_ADDRESSES: usize = 32;

fn header_cost(header: &Header) -> usize {
    header.name.len() + header.value.len() + 4
}

pub(crate) fn validate(endpoint: &Endpoint, request: &HttpSubmission) -> Result<Url, Status> {
    io::validate_http_submission(request).map_err(|_| Status::Denied)?;
    if !endpoint.methods.contains(&request.method)
        || request.credential != crate::hex(&endpoint.credential_reference).as_bytes()
    {
        return Err(Status::Denied);
    }
    if request.body.len() as u64 > endpoint.max_request_bytes
        || request.headers.iter().map(header_cost).sum::<usize>() as u64 > endpoint.max_header_bytes
    {
        return Err(Status::Quota);
    }
    let origin = canonical_origin(&endpoint.origin, endpoint.profile).map_err(|_| Status::Denied)?;
    let target = Url::parse(&format!("{origin}{}", request.relative_target)).map_err(|_| Status::Denied)?;
    if target.origin().ascii_serialization() != origin || target.fragment().is_some() {
        return Err(Status::Denied);
    }
    Ok(target)
}

async fn addresses(target: &Url, local: bool) -> Result<Vec<SocketAddr>, Status> {
    let port = target.port_or_known_default().ok_or(Status::Denied)?;
    let addresses = match target.host().ok_or(Status::Denied)? {
        Host::Ipv4(ip) => vec![SocketAddr::new(IpAddr::V4(ip), port)],
        Host::Ipv6(ip) => vec![SocketAddr::new(IpAddr::V6(ip), port)],
        Host::Domain(name) => tokio::net::lookup_host((name, port))
            .await
            .map_err(|_| Status::Failed)?
            .take(MAX_DNS_ADDRESSES + 1)
            .collect(),
    };
    if addresses.is_empty() || addresses.len() > MAX_DNS_ADDRESSES || addresses.iter().any(|address| {
        if local { !address.ip().is_loopback() } else { !public_ip(address.ip()) }
    }) {
        return Err(Status::Denied);
    }
    Ok(addresses)
}

pub(crate) async fn send(
    endpoint: &Endpoint, request: HttpSubmission, target: Url,
    begin: impl FnOnce() -> Result<(), Status>,
    observe: Option<&dyn Fn(&[u8])>,
    resolve_credential: impl FnOnce() -> Result<Option<(HeaderName, HeaderValue)>, Status>,
) -> Result<HttpOutcome, Status> {
    let mut headers = HeaderMap::new();
    let mut request_header_bytes = 0;
    for header in request.headers {
        request_header_bytes += header_cost(&header);
        let name = HeaderName::from_bytes(header.name.as_bytes()).map_err(|_| Status::Denied)?;
        let value = HeaderValue::from_bytes(&header.value).map_err(|_| Status::Denied)?;
        headers.append(name, value);
    }
    let host = target.host_str().ok_or(Status::Denied)?;
    let addresses = addresses(&target, endpoint.profile != 1).await?;
    // Use a fresh connector pinned to validated addresses and exactly one request.
    let mut builder = reqwest::Client::builder()
        .no_proxy()
        .redirect(reqwest::redirect::Policy::none())
        .retry(reqwest::retry::never())
        .no_gzip()
        .no_brotli()
        .no_deflate()
        .no_zstd()
        .resolve_to_addrs(host, &addresses);
    if !endpoint.root_certificate.is_empty() {
        let certificate = reqwest::Certificate::from_der(&endpoint.root_certificate).map_err(|_| Status::Denied)?;
        builder = builder.add_root_certificate(certificate);
    }
    let client = builder.build().map_err(|_| Status::Failed)?;
    let method = reqwest::Method::from_bytes(request.method.as_bytes()).map_err(|_| Status::Denied)?;
    let is_head = method == reqwest::Method::HEAD;
    match resolve_credential()? {
        Some((name, value)) if !request.credential.is_empty() => {
            if headers.contains_key(&name) { return Err(Status::Denied); }
            let total = request_header_bytes + name.as_str().len() + value.as_bytes().len() + 4;
            if headers.len() >= io::MAX_HEADERS || total as u64 > endpoint.max_header_bytes {
                return Err(Status::Quota);
            }
            headers.insert(name, value);
        }
        None if request.credential.is_empty() => {}
        _ => return Err(Status::Denied),
    }
    let outbound = client.request(method, target).headers(headers).body(request.body);
    begin()?;
    let response = outbound.send().await.map_err(|_| Status::Failed)?;
    if !response.remote_addr().is_some_and(|actual| addresses.contains(&actual)) {
        return Err(Status::Denied);
    }
    let status = response.status().as_u16();
    if !is_head && !matches!(status, 204 | 304)
        && response.content_length().is_some_and(|size| size > endpoint.max_response_bytes)
    {
        return Err(Status::Quota);
    }
    let observer = observe.filter(|_| {
        response.status().is_success() && response.headers().get(reqwest::header::CONTENT_TYPE)
            .and_then(|value| value.to_str().ok())
            .and_then(|value| value.split(';').next())
            .is_some_and(|value| value.trim().eq_ignore_ascii_case("text/event-stream"))
    });
    let mut headers = Vec::new();
    let mut header_bytes = 0;
    for (name, value) in response.headers() {
        let header = Header { name: name.as_str().to_owned(), value: value.as_bytes().to_vec() };
        header_bytes += header_cost(&header);
        if header_bytes as u64 > endpoint.max_header_bytes || headers.len() == io::MAX_HEADERS {
            return Err(Status::Quota);
        }
        headers.push(header);
    }
    let mut stream = response.bytes_stream();
    let mut body = Vec::new();
    while let Some(chunk) = stream.next().await {
        let chunk = chunk.map_err(|_| Status::Failed)?;
        if (body.len() + chunk.len()) as u64 > endpoint.max_response_bytes {
            return Err(Status::Quota);
        }
        body.extend_from_slice(&chunk);
        if let Some(receive) = observer { receive(&chunk); }
    }
    Ok(HttpOutcome { status: Status::Completed, http_status: status, headers, body })
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::{
        io::{Read, Write}, net::TcpListener,
        sync::atomic::{AtomicBool, Ordering},
        time::Duration,
    };

    #[test]
    fn supplied_header_cannot_shadow_the_approved_credential() {
        let listener = TcpListener::bind("127.0.0.1:0").unwrap();
        let endpoint = Endpoint {
            origin: format!("http://{}", listener.local_addr().unwrap()), profile: 2,
            methods: vec!["GET".into()], credential_reference: vec![4; 32],
            max_request_bytes: 1024, max_response_bytes: 1024, max_header_bytes: 1024,
            ..Endpoint::default()
        };
        let mut submission = HttpSubmission {
            operation_id: b"credential-test".to_vec(), endpoint: b"fixture".to_vec(), method: "GET".into(),
            relative_target: "/".into(), body: Vec::new(), credential: Vec::new(), deadline_ms: 2000,
            headers: vec![Header { name: "X-Test-Key".into(), value: b"ordinary header".to_vec() }],
        };
        assert!(matches!(validate(&endpoint, &submission), Err(Status::Denied)));
        submission.credential = crate::hex(&endpoint.credential_reference).into_bytes();
        let target = validate(&endpoint, &submission).unwrap();
        let runtime = tokio::runtime::Builder::new_current_thread().enable_all().build().unwrap();
        let reply = runtime.block_on(async {
            tokio::time::timeout(Duration::from_secs(2), send(&endpoint, submission, target, || {
                panic!("credential header conflict passed admission")
            }, None, || Ok(Some((HeaderName::from_static("x-test-key"), HeaderValue::from_static("fixture"))))))
                .await.unwrap()
        });
        assert!(matches!(reply, Err(Status::Denied)));
        listener.set_nonblocking(true).unwrap();
        assert_eq!(listener.accept().unwrap_err().kind(), std::io::ErrorKind::WouldBlock);
    }

    #[test]
    fn preserves_response_bytes_and_leaves_same_origin_redirect_unfollowed() {
        let listener = TcpListener::bind("127.0.0.1:0").unwrap();
        let endpoint = Endpoint {
            origin: format!("http://{}", listener.local_addr().unwrap()), profile: 2, methods: vec!["GET".into()],
            max_request_bytes: 1024, max_response_bytes: 1024, max_header_bytes: 4096,
            ..Endpoint::default()
        };
        let submission = HttpSubmission {
            operation_id: b"http-test".to_vec(), endpoint: b"local-test".to_vec(), method: "GET".into(),
            relative_target: "/first".into(), headers: Vec::new(), body: Vec::new(),
            credential: Vec::new(), deadline_ms: 2000,
        };
        let server = std::thread::spawn(move || {
            let (mut stream, _) = listener.accept().unwrap();
            stream.set_read_timeout(Some(Duration::from_secs(2))).unwrap();
            let mut request = [0; 2048];
            let mut size = 0;
            while !request[..size].ends_with(b"\r\n\r\n") {
                let count = stream.read(&mut request[size..]).unwrap();
                assert!(count > 0);
                size += count;
            }
            assert!(request[..size].starts_with(b"GET /first HTTP/1.1\r\n"));
            stream.write_all(b"HTTP/1.1 302 Found\r\nLocation: /second\r\nContent-Length: 2\r\n\
                Connection: close\r\nX-Bytes: a\r\nX-Bytes: \xff\r\n\r\n\x00\xff").unwrap();
            listener
        });
        let target = validate(&endpoint, &submission).unwrap();
        let boundary = AtomicBool::new(false);
        let runtime = tokio::runtime::Builder::new_current_thread().enable_all().build().unwrap();
        let result = runtime.block_on(async {
            tokio::time::timeout(Duration::from_secs(2), send(&endpoint, submission, target, || {
                boundary.store(true, Ordering::Release);
                Ok(())
            }, None, || Ok(None))).await.unwrap().unwrap()
        });
        assert!(boundary.load(Ordering::Acquire));
        assert_eq!(result.http_status, 302);
        assert_eq!(result.body, b"\x00\xff");
        let bytes: Vec<_> = result.headers.iter().filter(|h| h.name == "x-bytes").map(|h| h.value.as_slice()).collect();
        assert_eq!(bytes, [b"a", b"\xff"]);
        let listener = server.join().unwrap();
        listener.set_nonblocking(true).unwrap();
        assert_eq!(listener.accept().unwrap_err().kind(), std::io::ErrorKind::WouldBlock);
    }
}
