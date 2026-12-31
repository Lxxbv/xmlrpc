///|
/// Errors raised while parsing or validating XML-RPC HTTP/1.1 frames.
#derive(Debug, Eq)
pub suberror HttpError {
  InvalidRequestLine(String)
  MethodNotAllowed(String)
  InvalidStatusLine(String)
  InvalidHeader(String)
  MissingHeader(String)
  InvalidContentType(String)
  ContentLengthMismatch(Int32, Int32)
  InvalidUtf8(String)
}

///|
/// Minimal XML-RPC HTTP/1.1 POST request frame.
#derive(Debug, Eq)
pub struct HttpRequest {
  path : String
  host : String
  user_agent : String
  body : String
}

///|
pub fn HttpRequest::new(
  path : String,
  host : String,
  body : String,
  user_agent~ : String = "Lxxbv-xmlrpc/0.1.0",
) -> HttpRequest {
  { path, host, user_agent, body, }
}

///|
/// Minimal XML-RPC HTTP/1.1 response frame.
#derive(Debug, Eq)
pub struct HttpResponse {
  status_code : Int32
  reason : String
  server : String
  body : String
}

///|
pub fn HttpResponse::ok(
  body : String,
  server~ : String = "Lxxbv-xmlrpc/0.1.0",
) -> HttpResponse {
  { status_code: 200, reason: "OK", server, body, }
}

///|
fn ascii_lower(s : String) -> String {
  let buf = StringBuilder()
  for c in s {
    if c >= 'A' && c <= 'Z' {
      buf.write_char(Int32::unsafe_to_char(c.to_int() + 32))
    } else {
      buf.write_char(c)
    }
  }
  buf.to_string()
}

///|
fn trim_ascii_ws(s : String) -> String {
  let chars = s.to_array()
  let mut start = 0
  let mut end = chars.length()
  while start < end &&
        (chars[start] == ' ' || chars[start] == '\t' || chars[start] == '\r') {
    start += 1
  }
  while end > start &&
        (
          chars[end - 1] == ' ' ||
          chars[end - 1] == '\t' ||
          chars[end - 1] == '\r'
        ) {
    end -= 1
  }
  let buf = StringBuilder()
  for i = start; i < end; i = i + 1 {
    buf.write_char(chars[i])
  }
  buf.to_string()
}

///|
fn parse_nonneg_int(s : String) -> Int32? {
  let chars = s.to_array()
  if chars.length() == 0 {
    return None
  }
  let mut acc : Int64 = 0L
  for c in chars {
    if c < '0' || c > '9' {
      return None
    }
    acc = acc * 10L + (c.to_int() - '0'.to_int()).to_int64()
    if acc > 2147483647L {
      return None
    }
  }
  Some(acc.to_int())
}

///|
fn is_text_xml_content_type(ct : String) -> Bool {
  let lower = ascii_lower(trim_ascii_ws(ct))
  if lower == "text/xml" {
    return true
  }
  if lower.has_prefix("text/xml;") || lower.has_prefix("text/xml ") {
    return true
  }
  false
}

///|
fn find_header_body_split(raw : Bytes) -> (Int32, Int32)? {
  let len = raw.length()
  for i = 0; i < len; i = i + 1 {
    if i + 3 < len &&
      raw[i] == b'\r' &&
      raw[i + 1] == b'\n' &&
      raw[i + 2] == b'\r' &&
      raw[i + 3] == b'\n' {
      return Some((i, i + 4))
    }
    if i + 1 < len && raw[i] == b'\n' && raw[i + 1] == b'\n' {
      return Some((i, i + 2))
    }
  }
  None
}

///|
fn slice_bytes(data : Bytes, start : Int32, end : Int32) -> Bytes {
  let out : Array[Byte] = []
  for i = start; i < end; i = i + 1 {
    out.push(data[i])
  }
  Bytes::from_array(out)
}

///|
fn decode_utf8_bytes(data : Bytes) -> String raise HttpError {
  @utf8.decode(data) catch {
    _ => raise InvalidUtf8("HTTP payload is not valid UTF-8")
  }
}

///|
fn split_lines(s : String) -> Array[String] {
  let lines : Array[String] = []
  let buf = StringBuilder()
  let chars = s.to_array()
  let mut i = 0
  while i < chars.length() {
    if chars[i] == '\r' && i + 1 < chars.length() && chars[i + 1] == '\n' {
      lines.push(buf.to_string())
      buf.reset()
      i += 2
    } else if chars[i] == '\n' {
      lines.push(buf.to_string())
      buf.reset()
      i += 1
    } else {
      buf.write_char(chars[i])
      i += 1
    }
  }
  lines.push(buf.to_string())
  lines
}

///|
fn split_spaces(s : String) -> Array[String] {
  let parts : Array[String] = []
  let buf = StringBuilder()
  for c in s {
    if c == ' ' {
      if buf.to_string().length() > 0 {
        parts.push(buf.to_string())
        buf.reset()
      }
    } else {
      buf.write_char(c)
    }
  }
  if buf.to_string().length() > 0 {
    parts.push(buf.to_string())
  }
  parts
}

///|
fn parse_headers(lines : Array[String]) -> Map[String, String] raise HttpError {
  let headers : Map[String, String] = Map([])
  for i = 1; i < lines.length(); i = i + 1 {
    let line = lines[i]
    if line.length() == 0 {
      continue
    }
    let chars = line.to_array()
    let mut colon = -1
    for j = 0; j < chars.length(); j = j + 1 {
      if chars[j] == ':' {
        colon = j
        break
      }
    }
    if colon <= 0 {
      raise InvalidHeader("malformed header line: '\{line}'")
    }
    let k_buf = StringBuilder()
    for j = 0; j < colon; j = j + 1 {
      k_buf.write_char(chars[j])
    }
    let v_buf = StringBuilder()
    for j = colon + 1; j < chars.length(); j = j + 1 {
      v_buf.write_char(chars[j])
    }
    headers.set(
      ascii_lower(trim_ascii_ws(k_buf.to_string())),
      trim_ascii_ws(v_buf.to_string()),
    )
  }
  headers
}

///|
/// Encode an XML-RPC HTTP/1.1 POST request with exact UTF-8 Content-Length.
pub fn encode_http_request(req : HttpRequest) -> Bytes {
  let body_bytes = @utf8.encode(req.body)
  let header = "POST \{req.path} HTTP/1.1\r\n" +
    "Host: \{req.host}\r\n" +
    "User-Agent: \{req.user_agent}\r\n" +
    "Content-Type: text/xml\r\n" +
    "Content-Length: \{body_bytes.length()}\r\n" +
    "Connection: close\r\n" +
    "\r\n"
  let header_bytes = @utf8.encode(header)
  let out : Array[Byte] = []
  for b in header_bytes {
    out.push(b)
  }
  for b in body_bytes {
    out.push(b)
  }
  Bytes::from_array(out)
}

///|
/// Decode and validate an incoming XML-RPC HTTP/1.1 POST request frame.
pub fn decode_http_request(raw : Bytes) -> HttpRequest raise HttpError {
  let (head_end, body_start) = match find_header_body_split(raw) {
    Some(pair) => pair
    None => raise InvalidRequestLine("missing HTTP header/body separator")
  }
  let head_str = decode_utf8_bytes(slice_bytes(raw, 0, head_end))
  let lines = split_lines(head_str)
  if lines.length() == 0 {
    raise InvalidRequestLine("empty HTTP request")
  }
  let req_parts = split_spaces(lines[0])
  if req_parts.length() != 3 || !req_parts[2].has_prefix("HTTP/1.") {
    raise InvalidRequestLine("invalid HTTP request line: '\{lines[0]}'")
  }
  if req_parts[0] != "POST" {
    raise MethodNotAllowed("XML-RPC requires HTTP POST, got '\{req_parts[0]}'")
  }
  let path = req_parts[1]
  let headers = parse_headers(lines)
  match headers.get("content-type") {
    Some(ct) =>
      if !is_text_xml_content_type(ct) {
        raise InvalidContentType(
          "XML-RPC requires Content-Type: text/xml, got '\{ct}'",
        )
      }
    None => raise MissingHeader("Content-Type")
  }
  let expected_len = match headers.get("content-length") {
    Some(cl) =>
      match parse_nonneg_int(cl) {
        Some(n) => n
        None => raise InvalidHeader("invalid Content-Length: '\{cl}'")
      }
    None => raise MissingHeader("Content-Length")
  }
  let body_bytes = slice_bytes(raw, body_start, raw.length())
  if body_bytes.length() != expected_len {
    raise ContentLengthMismatch(expected_len, body_bytes.length())
  }
  let body = decode_utf8_bytes(body_bytes)
  let host = match headers.get("host") {
    Some(h) if h.length() > 0 => h
    _ => raise MissingHeader("Host")
  }
  let user_agent = match headers.get("user-agent") {
    Some(ua) if ua.length() > 0 => ua
    _ => raise MissingHeader("User-Agent")
  }
  { path, host, user_agent, body, }
}

///|
/// Encode an XML-RPC HTTP/1.1 response with exact UTF-8 Content-Length.
pub fn encode_http_response(resp : HttpResponse) -> Bytes {
  let body_bytes = @utf8.encode(resp.body)
  let header = "HTTP/1.1 \{resp.status_code} \{resp.reason}\r\n" +
    "Server: \{resp.server}\r\n" +
    "Content-Type: text/xml\r\n" +
    "Content-Length: \{body_bytes.length()}\r\n" +
    "Connection: close\r\n" +
    "\r\n"
  let header_bytes = @utf8.encode(header)
  let out : Array[Byte] = []
  for b in header_bytes {
    out.push(b)
  }
  for b in body_bytes {
    out.push(b)
  }
  Bytes::from_array(out)
}

///|
/// Decode and validate an XML-RPC HTTP/1.1 response frame.
pub fn decode_http_response(raw : Bytes) -> HttpResponse raise HttpError {
  let (head_end, body_start) = match find_header_body_split(raw) {
    Some(pair) => pair
    None => raise InvalidStatusLine("missing HTTP header/body separator")
  }
  let head_str = decode_utf8_bytes(slice_bytes(raw, 0, head_end))
  let lines = split_lines(head_str)
  if lines.length() == 0 {
    raise InvalidStatusLine("empty HTTP response")
  }
  let status_line = lines[0]
  let parts = split_spaces(status_line)
  if parts.length() < 2 || !parts[0].has_prefix("HTTP/1.") {
    raise InvalidStatusLine("invalid HTTP status line: '\{status_line}'")
  }
  let status_code = match parse_nonneg_int(parts[1]) {
    Some(n) => n
    None => raise InvalidStatusLine("invalid HTTP status code: '\{parts[1]}'")
  }
  let reason_buf = StringBuilder()
  for i = 2; i < parts.length(); i = i + 1 {
    if i > 2 {
      reason_buf.write_char(' ')
    }
    reason_buf.write_string(parts[i])
  }
  let headers = parse_headers(lines)
  match headers.get("content-type") {
    Some(ct) =>
      if !is_text_xml_content_type(ct) {
        raise InvalidContentType(
          "XML-RPC response requires Content-Type: text/xml, got '\{ct}'",
        )
      }
    None => raise MissingHeader("Content-Type")
  }
  let body_bytes = slice_bytes(raw, body_start, raw.length())
  match headers.get("content-length") {
    Some(cl) =>
      match parse_nonneg_int(cl) {
        Some(expected_len) =>
          if body_bytes.length() != expected_len {
            raise ContentLengthMismatch(expected_len, body_bytes.length())
          }
        None => raise InvalidHeader("invalid Content-Length: '\{cl}'")
      }
    None => raise MissingHeader("Content-Length")
  }
  let body = decode_utf8_bytes(body_bytes)
  let server = headers.get("server").unwrap_or("")
  { status_code, reason: reason_buf.to_string(), server, body, }
}

///|
/// Process a raw HTTP/1.1 XML-RPC request frame using a `Dispatcher`
/// and return a raw HTTP/1.1 response frame.
pub fn handle_http_request(dispatcher : @rpc.Dispatcher, raw : Bytes) -> Bytes {
  try {
    let req = decode_http_request(raw)
    let resp_xml = dispatcher.handle_xml(req.body)
    encode_http_response(HttpResponse::ok(resp_xml))
  } catch {
    MethodNotAllowed(msg) =>
      encode_http_response({
        status_code: 405,
        reason: "Method Not Allowed",
        server: "Lxxbv-xmlrpc/0.1.0",
        body: msg,
      })
    e =>
      encode_http_response({
        status_code: 400,
        reason: "Bad Request",
        server: "Lxxbv-xmlrpc/0.1.0",
        body: Debug::to_repr(e).to_string(),
      })
  }
}
