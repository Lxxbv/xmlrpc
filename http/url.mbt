///|
/// Parsed RFC 3986 HTTP/HTTPS endpoint URL for XML-RPC clients and routers.
#derive(Debug, Eq)
pub struct EndpointUrl {
  scheme : String
  username : String?
  password : String?
  host : String
  port : Int32
  path : String
  query : Array[(String, String)]
}

///|
fn is_unreserved_url_byte(b : Byte) -> Bool {
  let n = b.to_int()
  (n >= 'A'.to_int() && n <= 'Z'.to_int()) ||
  (n >= 'a'.to_int() && n <= 'z'.to_int()) ||
  (n >= '0'.to_int() && n <= '9'.to_int()) ||
  n == '-'.to_int() ||
  n == '_'.to_int() ||
  n == '.'.to_int() ||
  n == '~'.to_int()
}

///|
fn hex_char_upper(v : Int32) -> Char {
  let digits = [
    '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'A', 'B', 'C', 'D', 'E', 'F',
  ]
  digits[v & 0xF]
}

///|
fn hex_digit_val(c : Char) -> Int32 {
  if c >= '0' && c <= '9' {
    c.to_int() - '0'.to_int()
  } else if c >= 'a' && c <= 'f' {
    c.to_int() - 'a'.to_int() + 10
  } else if c >= 'A' && c <= 'F' {
    c.to_int() - 'A'.to_int() + 10
  } else {
    -1
  }
}

///|
/// Percent-encode a UTF-8 string per RFC 3986.
pub fn percent_encode(s : String) -> String {
  let bytes = @utf8.encode(s)
  let buf = StringBuilder()
  for b in bytes {
    if is_unreserved_url_byte(b) {
      buf.write_char(Int32::unsafe_to_char(b.to_int()))
    } else {
      let n = b.to_int()
      buf.write_char('%')
      buf.write_char(hex_char_upper(n >> 4))
      buf.write_char(hex_char_upper(n & 0xF))
    }
  }
  buf.to_string()
}

///|
/// Percent-decode a UTF-8 string per RFC 3986.
pub fn percent_decode(s : String) -> String raise HttpError {
  let chars = s.to_array()
  let out : Array[Byte] = []
  let mut i = 0
  while i < chars.length() {
    if chars[i] == '%' {
      if i + 2 >= chars.length() {
        raise InvalidRequestLine("truncated percent-encoding in '\{s}'")
      }
      let hi = hex_digit_val(chars[i + 1])
      let lo = hex_digit_val(chars[i + 2])
      if hi < 0 || lo < 0 {
        raise InvalidRequestLine("invalid percent-encoding in '\{s}'")
      }
      out.push(((hi << 4) | lo).to_byte())
      i += 3
    } else {
      let encoded = @utf8.encode(chars[i].to_string())
      for b in encoded {
        out.push(b)
      }
      i += 1
    }
  }
  decode_utf8_bytes(Bytes::from_array(out))
}

///|
fn find_char(chars : Array[Char], target : Char, start : Int32) -> Int32 {
  for i = start; i < chars.length(); i = i + 1 {
    if chars[i] == target {
      return i
    }
  }
  -1
}

///|
fn slice_chars(chars : Array[Char], start : Int32, end : Int32) -> String {
  let buf = StringBuilder()
  for i = start; i < end; i = i + 1 {
    buf.write_char(chars[i])
  }
  buf.to_string()
}

///|
/// Parse an `http://` or `https://` URL into an `EndpointUrl`.
pub fn EndpointUrl::parse(input : String) -> EndpointUrl raise HttpError {
  let chars = input.to_array()
  let colon = find_char(chars, ':', 0)
  if colon <= 0 ||
    colon + 2 >= chars.length() ||
    chars[colon + 1] != '/' ||
    chars[colon + 2] != '/' {
    raise InvalidRequestLine("URL missing scheme '://': '\{input}'")
  }
  let scheme = ascii_lower(slice_chars(chars, 0, colon))
  if scheme != "http" && scheme != "https" {
    raise InvalidRequestLine("unsupported URL scheme '\{scheme}'")
  }
  let default_port = if scheme == "https" { 443 } else { 80 }
  let auth_start = colon + 3
  let mut auth_end = chars.length()
  for i = auth_start; i < chars.length(); i = i + 1 {
    if chars[i] == '/' || chars[i] == '?' || chars[i] == '#' {
      auth_end = i
      break
    }
  }
  let authority = slice_chars(chars, auth_start, auth_end)
  let auth_chars = authority.to_array()
  let at_idx = find_char(auth_chars, '@', 0)
  let mut username : String? = None
  let mut password : String? = None
  let hostport = if at_idx >= 0 {
    let userinfo = slice_chars(auth_chars, 0, at_idx)
    let ui_chars = userinfo.to_array()
    let ui_colon = find_char(ui_chars, ':', 0)
    if ui_colon >= 0 {
      username = Some(percent_decode(slice_chars(ui_chars, 0, ui_colon)))
      password = Some(
        percent_decode(slice_chars(ui_chars, ui_colon + 1, ui_chars.length())),
      )
    } else {
      username = Some(percent_decode(userinfo))
    }
    slice_chars(auth_chars, at_idx + 1, auth_chars.length())
  } else {
    authority
  }
  let hp_chars = hostport.to_array()
  if hp_chars.length() == 0 {
    raise InvalidRequestLine("URL missing host: '\{input}'")
  }
  let mut host = ""
  let mut port = default_port
  if hp_chars[0] == '[' {
    let close_br = find_char(hp_chars, ']', 1)
    if close_br < 0 {
      raise InvalidRequestLine("unterminated IPv6 host in URL: '\{input}'")
    }
    host = slice_chars(hp_chars, 0, close_br + 1)
    if close_br + 1 < hp_chars.length() {
      if hp_chars[close_br + 1] != ':' {
        raise InvalidRequestLine("unexpected chars after IPv6 host in URL")
      }
      let port_str = slice_chars(hp_chars, close_br + 2, hp_chars.length())
      match parse_nonneg_int(port_str) {
        Some(p) if p >= 1 && p <= 65535 => port = p
        _ => raise InvalidRequestLine("invalid URL port '\{port_str}'")
      }
    }
  } else {
    let p_colon = find_char(hp_chars, ':', 0)
    if p_colon >= 0 {
      host = slice_chars(hp_chars, 0, p_colon)
      let port_str = slice_chars(hp_chars, p_colon + 1, hp_chars.length())
      match parse_nonneg_int(port_str) {
        Some(p) if p >= 1 && p <= 65535 => port = p
        _ => raise InvalidRequestLine("invalid URL port '\{port_str}'")
      }
    } else {
      host = hostport
    }
  }
  if host.length() == 0 {
    raise InvalidRequestLine("empty host in URL: '\{input}'")
  }
  // Parse path and optional query (ignore fragment '#...')
  let mut end_idx = chars.length()
  let hash_idx = find_char(chars, '#', auth_end)
  if hash_idx >= 0 {
    end_idx = hash_idx
  }
  let q_idx = find_char(chars, '?', auth_end)
  let path_end = if q_idx >= 0 && q_idx < end_idx { q_idx } else { end_idx }
  let raw_path = slice_chars(chars, auth_end, path_end)
  let path = if raw_path.length() == 0 { "/" } else { raw_path }
  let query : Array[(String, String)] = []
  if q_idx >= 0 && q_idx < end_idx {
    let q_str = slice_chars(chars, q_idx + 1, end_idx)
    let q_chars = q_str.to_array()
    let mut seg_start = 0
    while seg_start <= q_chars.length() {
      let amp = find_char(q_chars, '&', seg_start)
      let seg_end = if amp >= 0 { amp } else { q_chars.length() }
      if seg_end > seg_start {
        let eq = find_char(q_chars, '=', seg_start)
        if eq >= 0 && eq < seg_end {
          let k = percent_decode(slice_chars(q_chars, seg_start, eq))
          let v = percent_decode(slice_chars(q_chars, eq + 1, seg_end))
          query.push((k, v))
        } else {
          let k = percent_decode(slice_chars(q_chars, seg_start, seg_end))
          query.push((k, ""))
        }
      }
      if amp < 0 {
        break
      }
      seg_start = amp + 1
    }
  }
  { scheme, username, password, host, port, path, query, }
}

///|
/// Return the HTTP `Host` header value (`host` or `host:port` when non-default).
pub fn EndpointUrl::host_header(self : EndpointUrl) -> String {
  let is_default = (self.scheme == "http" && self.port == 80) ||
    (self.scheme == "https" && self.port == 443)
  if is_default {
    self.host
  } else {
    "\{self.host}:\{self.port}"
  }
}

///|
/// Return the HTTP request-target (`path` or `path?query`).
pub fn EndpointUrl::request_target(self : EndpointUrl) -> String {
  if self.query.length() == 0 {
    return self.path
  }
  let buf = StringBuilder()
  buf.write_string(self.path)
  buf.write_char('?')
  for i = 0; i < self.query.length(); i = i + 1 {
    if i > 0 {
      buf.write_char('&')
    }
    buf.write_string(percent_encode(self.query[i].0))
    buf.write_char('=')
    buf.write_string(percent_encode(self.query[i].1))
  }
  buf.to_string()
}

///|
/// Format back into a canonical URL string.
pub fn EndpointUrl::to_url_string(self : EndpointUrl) -> String {
  let buf = StringBuilder()
  buf.write_string(self.scheme)
  buf.write_string("://")
  match self.username {
    Some(u) => {
      buf.write_string(percent_encode(u))
      match self.password {
        Some(p) => {
          buf.write_char(':')
          buf.write_string(percent_encode(p))
        }
        None => ()
      }
      buf.write_char('@')
    }
    None => ()
  }
  buf.write_string(self.host_header())
  buf.write_string(self.request_target())
  buf.to_string()
}
