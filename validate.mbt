///|
const I4_MAX : Int64 = 2147483647L

///|
const I4_MIN_ABS : Int64 = 2147483648L

///|
/// Validate XML-RPC `<methodName>` per specification:
/// only ASCII A-Z, a-z, 0-9, '_', '.', ':', '/' and must be non-empty.
pub fn validate_method_name(name : String) -> Unit raise XmlRpcError {
  if name.length() == 0 {
    raise InvalidMethodName("methodName must not be empty")
  }
  for c in name {
    let ok = (c >= 'A' && c <= 'Z') ||
      (c >= 'a' && c <= 'z') ||
      (c >= '0' && c <= '9') ||
      c == '_' ||
      c == '.' ||
      c == ':' ||
      c == '/'
    if !ok {
      raise InvalidMethodName(
        "illegal character '\{c}' in methodName '\{name}'",
      )
    }
  }
}

///|
/// Strictly parse an XML-RPC `<i4>` or `<int>` 32-bit signed integer.
/// Allows optional leading '+' or '-' and leading zeros; forbids whitespace,
/// decimals, and values outside [-2147483648, 2147483647].
pub fn parse_i4(s : String) -> Int32 raise XmlRpcError {
  let chars = s.to_array()
  if chars.length() == 0 {
    raise InvalidInt("empty integer literal")
  }
  let mut idx = 0
  let mut negative = false
  if chars[0] == '+' {
    idx = 1
  } else if chars[0] == '-' {
    negative = true
    idx = 1
  }
  if idx >= chars.length() {
    raise InvalidInt("integer literal has no digits: '\{s}'")
  }
  let limit = if negative { I4_MIN_ABS } else { I4_MAX }
  let mut acc : Int64 = 0L
  while idx < chars.length() {
    let c = chars[idx]
    if c < '0' || c > '9' {
      raise InvalidInt("invalid character '\{c}' in integer literal '\{s}'")
    }
    let digit = (c.to_int() - '0'.to_int()).to_int64()
    acc = acc * 10L + digit
    if acc > limit {
      raise InvalidInt("integer literal out of 32-bit signed range: '\{s}'")
    }
    idx += 1
  }
  if negative {
    if acc == I4_MIN_ABS {
      -2147483648
    } else {
      -acc.to_int()
    }
  } else {
    acc.to_int()
  }
}

///|
/// Strictly parse an XML-RPC `<boolean>`: only `"0"` or `"1"`.
pub fn parse_bool(s : String) -> Bool raise XmlRpcError {
  match s {
    "0" => false
    "1" => true
    _ => raise InvalidBool("boolean must be '0' or '1', got '\{s}'")
  }
}

///|
/// Validate that a string contains only legal XML 1.0 characters
/// (rejecting NUL and forbidden C0 control characters).
pub fn validate_xml_string(s : String) -> Unit raise XmlRpcError {
  for c in s {
    let cp = c.to_int()
    let ok = cp == 0x9 ||
      cp == 0xA ||
      cp == 0xD ||
      (cp >= 0x20 && cp <= 0xD7FF) ||
      (cp >= 0xE000 && cp <= 0xFFFD) ||
      (cp >= 0x10000 && cp <= 0x10FFFF)
    if !ok {
      raise InvalidStructure(
        "illegal XML 1.0 control character U+\{cp} in string",
      )
    }
  }
}

///|
/// Strictly parse an XML-RPC `<double>`.
/// Forbids whitespace, scientific notation (`e`/`E`), `Inf`, `Infinity`, and `NaN`.
pub fn parse_double(s : String) -> Double raise XmlRpcError {
  let chars = s.to_array()
  if chars.length() == 0 {
    raise InvalidDouble("empty double literal")
  }
  let mut idx = 0
  let negative = chars[0] == '-'
  if chars[0] == '+' || chars[0] == '-' {
    idx = 1
  }
  if idx >= chars.length() {
    raise InvalidDouble("double literal has no digits: '\{s}'")
  }
  let body_start = idx
  let mut has_dot = false
  let mut has_digit = false
  while idx < chars.length() {
    let c = chars[idx]
    if c >= '0' && c <= '9' {
      has_digit = true
    } else if c == '.' {
      if has_dot {
        raise InvalidDouble("multiple decimal points in double literal: '\{s}'")
      }
      has_dot = true
    } else {
      raise InvalidDouble("illegal character '\{c}' in double literal: '\{s}'")
    }
    idx += 1
  }
  if !has_digit {
    raise InvalidDouble(
      "double literal must contain at least one digit: '\{s}'",
    )
  }
  // Normalize optional leading '+', leading '.', and trailing '.' for
  // consistent cross-backend parsing across wasm, wasm-gc, js, and native.
  let norm = StringBuilder()
  if negative {
    norm.write_char('-')
  }
  if chars[body_start] == '.' {
    norm.write_char('0')
  }
  for i = body_start; i < chars.length(); i = i + 1 {
    norm.write_char(chars[i])
  }
  if chars[chars.length() - 1] == '.' {
    norm.write_char('0')
  }
  let parsed = @string.parse_double(norm.to_string()) catch {
    _ => raise InvalidDouble("failed to parse double literal: '\{s}'")
  }
  if parsed.is_nan() || parsed.is_inf() {
    raise InvalidDouble("double literal overflows to non-finite value: '\{s}'")
  }
  parsed
}

///|
fn expand_scientific_to_decimal(s : String) -> String {
  let chars = s.to_array()
  let mut e_idx = -1
  for i = 0; i < chars.length(); i = i + 1 {
    if chars[i] == 'e' || chars[i] == 'E' {
      e_idx = i
      break
    }
  }
  if e_idx < 0 {
    return s
  }
  let mut pos = 0
  let negative = if chars[0] == '-' {
    pos = 1
    true
  } else if chars[0] == '+' {
    pos = 1
    false
  } else {
    false
  }
  let digits = StringBuilder()
  let mut dot_pos = -1
  let mut digit_count = 0
  while pos < e_idx {
    let c = chars[pos]
    if c == '.' {
      dot_pos = digit_count
    } else {
      digits.write_char(c)
      digit_count += 1
    }
    pos += 1
  }
  if dot_pos < 0 {
    dot_pos = digit_count
  }
  let mut exp_pos = e_idx + 1
  let exp_neg = if exp_pos < chars.length() && chars[exp_pos] == '-' {
    exp_pos += 1
    true
  } else if exp_pos < chars.length() && chars[exp_pos] == '+' {
    exp_pos += 1
    false
  } else {
    false
  }
  let mut exp = 0
  while exp_pos < chars.length() {
    exp = exp * 10 + (chars[exp_pos].to_int() - '0'.to_int())
    exp_pos += 1
  }
  if exp_neg {
    exp = -exp
  }
  let new_dot = dot_pos + exp
  let d_chars = digits.to_string().to_array()
  let out = StringBuilder()
  if negative {
    out.write_char('-')
  }
  if new_dot <= 0 {
    out.write_string("0.")
    for i = 0; i < -new_dot; i = i + 1 {
      out.write_char('0')
    }
    for c in d_chars {
      out.write_char(c)
    }
  } else if new_dot >= d_chars.length() {
    for c in d_chars {
      out.write_char(c)
    }
    for i = 0; i < new_dot - d_chars.length(); i = i + 1 {
      out.write_char('0')
    }
  } else {
    for i = 0; i < d_chars.length(); i = i + 1 {
      if i == new_dot {
        out.write_char('.')
      }
      out.write_char(d_chars[i])
    }
  }
  out.to_string()
}

///|
/// Format a Double for XML-RPC `<double>` without scientific notation.
/// Rejects NaN and Infinity per the XML-RPC specification.
pub fn format_double(d : Double) -> String raise XmlRpcError {
  if d.is_nan() || d.is_inf() {
    raise InvalidDouble("NaN and Infinity are forbidden in XML-RPC <double>")
  }
  expand_scientific_to_decimal(d.to_string())
}

///|
fn parse_fixed_digits(
  chars : Array[Char],
  start : Int32,
  len : Int32,
  raw : String,
) -> Int32 raise XmlRpcError {
  let mut acc = 0
  for i = 0; i < len; i = i + 1 {
    let c = chars[start + i]
    if c < '0' || c > '9' {
      raise InvalidDateTime(
        "expected digit at position \{start + i} in dateTime '\{raw}'",
      )
    }
    acc = acc * 10 + (c.to_int() - '0'.to_int())
  }
  acc
}

///|
/// Strictly parse an XML-RPC `<dateTime.iso8601>` literal (`YYYYMMDDTHH:MM:SS`).
pub fn parse_datetime(s : String) -> DateTime raise XmlRpcError {
  let chars = s.to_array()
  if chars.length() != 17 {
    raise InvalidDateTime(
      "dateTime.iso8601 must be exactly 17 chars (YYYYMMDDTHH:MM:SS), got '\{s}'",
    )
  }
  if chars[8] != 'T' || chars[11] != ':' || chars[14] != ':' {
    raise InvalidDateTime(
      "invalid separators in dateTime.iso8601 (expected YYYYMMDDTHH:MM:SS): '\{s}'",
    )
  }
  let year = parse_fixed_digits(chars, 0, 4, s)
  let month = parse_fixed_digits(chars, 4, 2, s)
  let day = parse_fixed_digits(chars, 6, 2, s)
  let hour = parse_fixed_digits(chars, 9, 2, s)
  let minute = parse_fixed_digits(chars, 12, 2, s)
  let second = parse_fixed_digits(chars, 15, 2, s)
  DateTime::new(year, month, day, hour, minute, second)
}

///|
let base64_alphabet : Array[Char] = [
  'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M', 'N', 'O', 'P',
  'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z', 'a', 'b', 'c', 'd', 'e', 'f',
  'g', 'h', 'i', 'j', 'k', 'l', 'm', 'n', 'o', 'p', 'q', 'r', 's', 't', 'u', 'v',
  'w', 'x', 'y', 'z', '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', '+', '/',
]

///|
fn base64_char_val(c : Char) -> Int32 {
  let cp = c.to_int()
  if cp >= 'A'.to_int() && cp <= 'Z'.to_int() {
    cp - 'A'.to_int()
  } else if cp >= 'a'.to_int() && cp <= 'z'.to_int() {
    cp - 'a'.to_int() + 26
  } else if cp >= '0'.to_int() && cp <= '9'.to_int() {
    cp - '0'.to_int() + 52
  } else if c == '+' {
    62
  } else if c == '/' {
    63
  } else {
    -1
  }
}

///|
/// Encode raw bytes into standard RFC 4648 Base64.
pub fn base64_encode(data : Bytes) -> String {
  let len = data.length()
  if len == 0 {
    return ""
  }
  let buf = StringBuilder()
  let mut i = 0
  while i < len {
    let b0 = data[i].to_int()
    let has_b1 = i + 1 < len
    let has_b2 = i + 2 < len
    let b1 = if has_b1 { data[i + 1].to_int() } else { 0 }
    let b2 = if has_b2 { data[i + 2].to_int() } else { 0 }
    let triple = (b0 << 16) | (b1 << 8) | b2
    buf.write_char(base64_alphabet[(triple >> 18) & 0x3F])
    buf.write_char(base64_alphabet[(triple >> 12) & 0x3F])
    if has_b1 {
      buf.write_char(base64_alphabet[(triple >> 6) & 0x3F])
    } else {
      buf.write_char('=')
    }
    if has_b2 {
      buf.write_char(base64_alphabet[triple & 0x3F])
    } else {
      buf.write_char('=')
    }
    i += 3
  }
  buf.to_string()
}

///|
/// Decode RFC 4648 Base64 for XML-RPC `<base64>`.
/// Allows internal ASCII whitespace (SP, HTAB, CR, LF) per spec/transport practice,
/// while rejecting illegal characters, invalid lengths, and malformed padding.
pub fn base64_decode(s : String) -> Bytes raise XmlRpcError {
  let clean : Array[Char] = []
  for c in s {
    if c == ' ' || c == '\t' || c == '\r' || c == '\n' {
      continue
    }
    clean.push(c)
  }
  let len = clean.length()
  if len == 0 {
    return Bytes::make(0, b'\x00')
  }
  if len % 4 != 0 {
    raise InvalidBase64("base64 length must be a multiple of 4, got \{len}")
  }
  let out : Array[Byte] = []
  let mut i = 0
  while i < len {
    let c0 = clean[i]
    let c1 = clean[i + 1]
    let c2 = clean[i + 2]
    let c3 = clean[i + 3]
    let is_last = i + 4 == len
    let v0 = base64_char_val(c0)
    let v1 = base64_char_val(c1)
    if v0 < 0 || v1 < 0 {
      raise InvalidBase64("illegal base64 character in block at \{i}")
    }
    if c2 == '=' {
      if !is_last || c3 != '=' {
        raise InvalidBase64("invalid base64 padding at \{i}")
      }
      // 1 output byte
      let b0 = (v0 << 2) | (v1 >> 4)
      out.push(b0.to_byte())
    } else if c3 == '=' {
      if !is_last {
        raise InvalidBase64("invalid base64 padding before end at \{i}")
      }
      let v2 = base64_char_val(c2)
      if v2 < 0 {
        raise InvalidBase64("illegal base64 character '\{c2}' at \{i + 2}")
      }
      // 2 output bytes
      let b0 = (v0 << 2) | (v1 >> 4)
      let b1 = ((v1 & 0x0F) << 4) | (v2 >> 2)
      out.push(b0.to_byte())
      out.push(b1.to_byte())
    } else {
      let v2 = base64_char_val(c2)
      let v3 = base64_char_val(c3)
      if v2 < 0 || v3 < 0 {
        raise InvalidBase64("illegal base64 character in block at \{i}")
      }
      // 3 output bytes
      let b0 = (v0 << 2) | (v1 >> 4)
      let b1 = ((v1 & 0x0F) << 4) | (v2 >> 2)
      let b2 = ((v2 & 0x03) << 6) | v3
      out.push(b0.to_byte())
      out.push(b1.to_byte())
      out.push(b2.to_byte())
    }
    i += 4
  }
  Bytes::from_array(out)
}
