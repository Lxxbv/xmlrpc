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
