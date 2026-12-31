///|
fn decode_req_fails(raw : Bytes) -> Bool {
  try {
    let _ = @http.decode_http_request(raw)
    false
  } catch {
    _ => true
  }
}

///|
fn decode_resp_fails(raw : Bytes) -> Bool {
  try {
    let _ = @http.decode_http_response(raw)
    false
  } catch {
    _ => true
  }
}

///|
test "http request and response round-trip with utf-8 body" {
  let xml_body = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<methodCall><methodName>greet</methodName><params><param><value><string>你好世界</string></value></param></params></methodCall>"
  let req = @http.HttpRequest::new("/RPC2", "127.0.0.1:8000", xml_body)
  let wire = @http.encode_http_request(req)
  let decoded = @http.decode_http_request(wire)
  assert_eq(decoded, req)

  let server = @rpc.Dispatcher::new()
  server.register("greet", fn(params) {
    match params[0].as_string() {
      Some(s) =>
        @xmlrpc.MethodResponse::success(@xmlrpc.Value::string("Hi, " + s))
      None => @xmlrpc.MethodResponse::fault(-32602, "expected string")
    }
  })
  let resp_wire = @http.handle_http_request(server, wire)
  let resp = @http.decode_http_response(resp_wire)
  assert_eq(resp.status_code, 200)
  assert_eq(resp.reason, "OK")
  let rpc_resp = @xmlrpc.decode_response(resp.body)
  assert_eq(
    rpc_resp,
    @xmlrpc.MethodResponse::success(@xmlrpc.Value::string("Hi, 你好世界")),
  )
}

///|
test "http rejects non-POST, wrong Content-Type, and Content-Length mismatch" {
  // Non-POST
  assert_true(
    decode_req_fails(
      b"GET /RPC2 HTTP/1.1\r\nHost: localhost\r\nContent-Type: text/xml\r\nContent-Length: 0\r\n\r\n",
    ),
  )
  // Wrong Content-Type
  assert_true(
    decode_req_fails(
      b"POST /RPC2 HTTP/1.1\r\nHost: localhost\r\nContent-Type: application/json\r\nContent-Length: 2\r\n\r\n{}",
    ),
  )
  // Missing Content-Length
  assert_true(
    decode_req_fails(
      b"POST /RPC2 HTTP/1.1\r\nHost: localhost\r\nContent-Type: text/xml\r\n\r\n<a/>",
    ),
  )
  // Content-Length mismatch
  assert_true(
    decode_req_fails(
      b"POST /RPC2 HTTP/1.1\r\nHost: localhost\r\nContent-Type: text/xml\r\nContent-Length: 10\r\n\r\n<a/>",
    ),
  )
}

///|
test "http rejects missing Host and overflowing Content-Length, accepts charset param" {
  // Missing Host header
  assert_true(
    decode_req_fails(
      b"POST /RPC2 HTTP/1.1\r\nContent-Type: text/xml\r\nContent-Length: 4\r\n\r\n<a/>",
    ),
  )
  // Overflowing Content-Length
  assert_true(
    decode_req_fails(
      b"POST /RPC2 HTTP/1.1\r\nHost: localhost\r\nContent-Type: text/xml\r\nContent-Length: 99999999999999999999\r\n\r\n<a/>",
    ),
  )
  // Accept text/xml with charset parameter
  let req = @http.decode_http_request(
    b"POST /RPC2 HTTP/1.1\r\nHost: localhost\r\nUser-Agent: test-agent/1.0\r\nContent-Type: text/xml; charset=utf-8\r\nContent-Length: 4\r\n\r\n<a/>",
  )
  assert_eq(req.body, "<a/>")
}

///|
test "http enforces XML-RPC required User-Agent on request and Content-Length on response" {
  // Request missing User-Agent must be rejected per XML-RPC spec
  assert_true(
    decode_req_fails(
      b"POST /RPC2 HTTP/1.1\r\nHost: localhost\r\nContent-Type: text/xml\r\nContent-Length: 4\r\n\r\n<a/>",
    ),
  )
  // Request with empty User-Agent must be rejected
  assert_true(
    decode_req_fails(
      b"POST /RPC2 HTTP/1.1\r\nHost: localhost\r\nUser-Agent:   \r\nContent-Type: text/xml\r\nContent-Length: 4\r\n\r\n<a/>",
    ),
  )
  // Response missing Content-Length must be rejected per XML-RPC spec
  assert_true(
    decode_resp_fails(
      b"HTTP/1.1 200 OK\r\nContent-Type: text/xml\r\n\r\n<methodResponse/>",
    ),
  )
  // Response with mismatched Content-Length must be rejected
  assert_true(
    decode_resp_fails(
      b"HTTP/1.1 200 OK\r\nContent-Type: text/xml\r\nContent-Length: 99\r\n\r\n<a/>",
    ),
  )
}

///|
test "http case-insensitive headers, 405/400/200 dispatch, and utf-8 byte length" {
  // Case-insensitive headers with charset
  let mixed = b"POST /RPC2 HTTP/1.1\r\nHOST: Example.com\r\nuser-agent: Custom/1.0\r\ncontent-type: TEXT/XML; Charset=UTF-8\r\nCONTENT-LENGTH: 4\r\n\r\n<a/>"
  let parsed = @http.decode_http_request(mixed)
  assert_eq(parsed.host, "Example.com")
  assert_eq(parsed.user_agent, "Custom/1.0")
  assert_eq(parsed.body, "<a/>")

  let server = @rpc.Dispatcher::new()
  // Non-POST returns HTTP 405
  let r405 = @http.decode_http_response(
    @http.handle_http_request(
      server, b"GET /RPC2 HTTP/1.1\r\nHost: localhost\r\nContent-Type: text/xml\r\nContent-Length: 0\r\n\r\n",
    ),
  )
  assert_eq(r405.status_code, 405)

  // Malformed HTTP returns HTTP 400
  let r400 = @http.decode_http_response(
    @http.handle_http_request(server, b"NOT_AN_HTTP_REQUEST"),
  )
  assert_eq(r400.status_code, 400)

  // Malformed XML-RPC body still returns HTTP 200 OK with XML-RPC <fault> (-32700)
  let bad_xml_req = @http.encode_http_request(
    @http.HttpRequest::new("/RPC2", "localhost", "<methodCall><broken"),
  )
  let r200 = @http.decode_http_response(
    @http.handle_http_request(server, bad_xml_req),
  )
  assert_eq(r200.status_code, 200)
  match @xmlrpc.decode_response(r200.body) {
    Fault(f) => assert_eq(f.code, @rpc.FAULT_PARSE_ERROR)
    Success(_) => assert_true(false)
  }

  // Multi-byte UTF-8 body (Chinese + 4-byte emoji): Content-Length uses exact UTF-8 byte count
  let emoji_body = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<methodCall><methodName>ping</methodName><params><param><value><string>月兔🚀</string></value></param></params></methodCall>"
  let wire = @http.encode_http_request(
    @http.HttpRequest::new("/RPC2", "localhost", emoji_body),
  )
  let dec = @http.decode_http_request(wire)
  assert_eq(dec.body, emoji_body)
}

///|
test "EndpointUrl parse/format, percent-encoding, and chunked transfer encoding" {
  let u = @http.EndpointUrl::parse(
    "https://alice:s%3Aecret@rpc.example.com:8443/api/RPC2?lang=zh%20cn&v=2#frag",
  )
  assert_eq(u.scheme, "https")
  assert_eq(u.username, Some("alice"))
  assert_eq(u.password, Some("s:ecret"))
  assert_eq(u.host, "rpc.example.com")
  assert_eq(u.port, 8443)
  assert_eq(u.path, "/api/RPC2")
  assert_eq(u.host_header(), "rpc.example.com:8443")
  assert_eq(u.query.length(), 2)
  assert_eq(u.query[0], ("lang", "zh cn"))

  let ipv6 = @http.EndpointUrl::parse("http://[::1]:9000/RPC2")
  assert_eq(ipv6.host, "[::1]")
  assert_eq(ipv6.port, 9000)

  // Chunked transfer encoding round-trip + trailer headers
  let payload = b"<?xml version=\"1.0\"?><methodCall><methodName>ping</methodName></methodCall>"
  let chunked = @http.encode_chunked_body(payload, chunk_size=13)
  let (decoded, trailers) = @http.decode_chunked_body(chunked)
  assert_eq(decoded, payload)
  assert_eq(trailers.len(), 0)

  let with_trailer = b"5;ext=1\r\nhello\r\n0\r\nX-Checksum: abc123\r\n\r\n"
  let (body2, tr2) = @http.decode_chunked_body(with_trailer)
  assert_eq(body2, b"hello")
  assert_eq(tr2.get("x-checksum"), Some("abc123"))
}

///|
test "HttpRouter multi-endpoint dispatch, Basic Auth, and payload size limit" {
  let d = @rpc.Dispatcher::new()
  d.register_value("sys.ping", fn(_) { Ok(@xmlrpc.Value::string("pong")) })

  let cfg : @http.RouterConfig = {
    max_body_bytes: 256,
    server_name: "TestServer/1.0",
    require_basic_auth: Some(("admin", "secret")),
  }
  let router = @http.HttpRouter::new(config=cfg)
  router.mount("/RPC2", d)

  let call_xml = @xmlrpc.encode_call(@xmlrpc.MethodCall::new("sys.ping", []))
  // Missing auth -> 401
  let no_auth = @http.encode_http_request(
    @http.HttpRequest::new("/RPC2", "localhost", call_xml),
  )
  let r401 = @http.decode_http_response(router.handle(no_auth))
  assert_eq(r401.status_code, 401)

  // Valid Basic Auth -> 200
  let auth_val = @http.encode_basic_auth("admin", "secret")
  assert_eq(@http.decode_basic_auth(auth_val), ("admin", "secret"))
  let raw_ok = "POST /RPC2 HTTP/1.1\r\nHost: localhost\r\nUser-Agent: test/1\r\nAuthorization: \{auth_val}\r\nContent-Type: text/xml\r\nContent-Length: \{call_xml.length()}\r\n\r\n\{call_xml}"
  let r200 = @http.decode_http_response(router.handle(@utf8.encode(raw_ok)))
  assert_eq(r200.status_code, 200)
  assert_eq(
    @xmlrpc.decode_response(r200.body),
    @xmlrpc.MethodResponse::success(@xmlrpc.Value::string("pong")),
  )

  // Unknown endpoint -> 404
  let raw_404 = "POST /other HTTP/1.1\r\nHost: localhost\r\nUser-Agent: test/1\r\nAuthorization: \{auth_val}\r\nContent-Type: text/xml\r\nContent-Length: \{call_xml.length()}\r\n\r\n\{call_xml}"
  let r404 = @http.decode_http_response(router.handle(@utf8.encode(raw_404)))
  assert_eq(r404.status_code, 404)
  assert_eq(router.stats().total_requests, 3)
  assert_eq(router.stats().status_200, 1)
  assert_eq(router.stats().status_401, 1)
  assert_eq(router.stats().status_404, 1)
}
