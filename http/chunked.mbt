///|
/// Case-insensitive multi-value HTTP header container.
#derive(Debug, Eq)
pub struct HttpHeaders {
  entries : Array[(String, String)]
}

///|
pub fn HttpHeaders::new() -> HttpHeaders {
  { entries: [], }
}

///|
pub fn HttpHeaders::append(
  self : HttpHeaders,
  name : String,
  value : String,
) -> Unit {
  self.entries.push((name, value))
}

///|
pub fn HttpHeaders::set(
  self : HttpHeaders,
  name : String,
  value : String,
) -> Unit {
  let target = ascii_lower(name)
  let next : Array[(String, String)] = []
  let mut replaced = false
  for pair in self.entries {
    if ascii_lower(pair.0) == target {
      if !replaced {
        next.push((name, value))
        replaced = true
      }
    } else {
      next.push(pair)
    }
  }
  if !replaced {
    next.push((name, value))
  }
  self.entries.clear()
  for p in next {
    self.entries.push(p)
  }
}

///|
pub fn HttpHeaders::get(self : HttpHeaders, name : String) -> String? {
  let target = ascii_lower(name)
  for pair in self.entries {
    if ascii_lower(pair.0) == target {
      return Some(pair.1)
    }
  }
  None
}

///|
pub fn HttpHeaders::get_all(self : HttpHeaders, name : String) -> Array[String] {
  let target = ascii_lower(name)
  let out : Array[String] = []
  for pair in self.entries {
    if ascii_lower(pair.0) == target {
      out.push(pair.1)
    }
  }
  out
}

///|
pub fn HttpHeaders::contains(self : HttpHeaders, name : String) -> Bool {
  self.get(name) is Some(_)
}

///|
pub fn HttpHeaders::remove(self : HttpHeaders, name : String) -> Bool {
  let target = ascii_lower(name)
  let next : Array[(String, String)] = []
  let mut removed = false
  for pair in self.entries {
    if ascii_lower(pair.0) == target {
      removed = true
    } else {
      next.push(pair)
    }
  }
  if removed {
    self.entries.clear()
    for p in next {
      self.entries.push(p)
    }
  }
  removed
}

///|
pub fn HttpHeaders::len(self : HttpHeaders) -> Int32 {
  self.entries.length()
}

///|
fn int_to_hex_lower(n : Int32) -> String {
  if n == 0 {
    return "0"
  }
  let digits = [
    '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'a', 'b', 'c', 'd', 'e', 'f',
  ]
  let rev : Array[Char] = []
  let mut x = n
  while x > 0 {
    rev.push(digits[x & 0xF])
    x = x >> 4
  }
  let buf = StringBuilder()
  for i = rev.length() - 1; i >= 0; i = i - 1 {
    buf.write_char(rev[i])
  }
  buf.to_string()
}

///|
fn parse_hex_size(s : String) -> Int32? {
  let chars = s.to_array()
  if chars.length() == 0 {
    return None
  }
  let mut acc : Int64 = 0L
  for c in chars {
    let v = hex_digit_val(c)
    if v < 0 {
      return None
    }
    acc = acc * 16L + v.to_int64()
    if acc > 2147483647L {
      return None
    }
  }
  Some(acc.to_int())
}

///|
/// Encode raw payload bytes using RFC 9112 `Transfer-Encoding: chunked`.
pub fn encode_chunked_body(data : Bytes, chunk_size~ : Int32 = 1024) -> Bytes {
  let step = if chunk_size <= 0 { 1024 } else { chunk_size }
  let out : Array[Byte] = []
  let mut offset = 0
  while offset < data.length() {
    let end = if offset + step < data.length() {
      offset + step
    } else {
      data.length()
    }
    let size = end - offset
    let hdr = @utf8.encode(int_to_hex_lower(size) + "\r\n")
    for b in hdr {
      out.push(b)
    }
    for i = offset; i < end; i = i + 1 {
      out.push(data[i])
    }
    out.push(b'\r')
    out.push(b'\n')
    offset = end
  }
  let term = @utf8.encode("0\r\n\r\n")
  for b in term {
    out.push(b)
  }
  Bytes::from_array(out)
}

///|
fn find_crlf_bytes(data : Bytes, start : Int32) -> Int32 {
  for i = start; i + 1 < data.length(); i = i + 1 {
    if data[i] == b'\r' && data[i + 1] == b'\n' {
      return i
    }
  }
  -1
}

///|
/// Decode an RFC 9112 `Transfer-Encoding: chunked` body (supporting optional
/// chunk extensions and trailer headers).
pub fn decode_chunked_body(raw : Bytes) -> (Bytes, HttpHeaders) raise HttpError {
  let out : Array[Byte] = []
  let trailers = HttpHeaders::new()
  let mut pos = 0
  while true {
    let line_end = find_crlf_bytes(raw, pos)
    if line_end < 0 {
      raise InvalidHeader("unterminated chunk size line")
    }
    let line = decode_utf8_bytes(slice_bytes(raw, pos, line_end))
    pos = line_end + 2
    // Strip optional `;chunk-ext`
    let line_chars = line.to_array()
    let semi = find_char(line_chars, ';', 0)
    let size_part = if semi >= 0 {
      trim_ascii_ws(slice_chars(line_chars, 0, semi))
    } else {
      trim_ascii_ws(line)
    }
    let chunk_len = match parse_hex_size(size_part) {
      Some(n) => n
      None => raise InvalidHeader("invalid chunk size '\{size_part}'")
    }
    if chunk_len == 0 {
      // Parse optional trailer headers until empty CRLF line
      while true {
        let tr_end = find_crlf_bytes(raw, pos)
        if tr_end < 0 {
          raise InvalidHeader("unterminated chunked trailer section")
        }
        if tr_end == pos {
          pos = tr_end + 2
          break
        }
        let tr_line = decode_utf8_bytes(slice_bytes(raw, pos, tr_end))
        pos = tr_end + 2
        let tr_chars = tr_line.to_array()
        let colon = find_char(tr_chars, ':', 0)
        if colon <= 0 {
          raise InvalidHeader("malformed trailer header '\{tr_line}'")
        }
        let k = trim_ascii_ws(slice_chars(tr_chars, 0, colon))
        let v = trim_ascii_ws(
          slice_chars(tr_chars, colon + 1, tr_chars.length()),
        )
        trailers.append(k, v)
      }
      if pos != raw.length() {
        raise InvalidHeader("unexpected trailing bytes after chunked body")
      }
      return (Bytes::from_array(out), trailers)
    }
    if pos + chunk_len + 2 > raw.length() {
      raise ContentLengthMismatch(chunk_len, raw.length() - pos)
    }
    for i = 0; i < chunk_len; i = i + 1 {
      out.push(raw[pos + i])
    }
    pos += chunk_len
    if raw[pos] != b'\r' || raw[pos + 1] != b'\n' {
      raise InvalidHeader("missing CRLF after chunk payload")
    }
    pos += 2
  }
  (Bytes::from_array(out), trailers)
}
