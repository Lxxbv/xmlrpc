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
    b"POST /RPC2 HTTP/1.1\r\nHost: localhost\r\nContent-Type: text/xml; charset=utf-8\r\nContent-Length: 4\r\n\r\n<a/>",
  )
  assert_eq(req.body, "<a/>")
}
