///|
/// Errors raised during JSON parsing or JSON <-> XML-RPC conversion.
#derive(Debug, Eq)
pub(all) suberror BridgeError {
  JsonSyntaxError(Int32, String)
  ConversionError(String)
  XmlRpcCodecError(@xmlrpc.XmlRpcError)
}

///|
/// Standalone RFC 8259 JSON value model.
#derive(Debug, Eq)
pub(all) enum JsonValue {
  JNull
  JBool(Bool)
  JNumber(Double, Bool) // value, is_integer_literal
  JString(String)
  JArray(Array[JsonValue])
  JObject(Map[String, JsonValue])
}

///|
const MAX_JSON_DEPTH : Int32 = 256

///|
priv struct JsonParser {
  chars : Array[Char]
  mut pos : Int32
}

///|
fn JsonParser::new(input : String) -> JsonParser {
  { chars: input.to_array(), pos: 0, }
}

///|
fn JsonParser::is_eof(self : JsonParser) -> Bool {
  self.pos >= self.chars.length()
}

///|
fn JsonParser::peek(self : JsonParser) -> Char? {
  if self.pos < self.chars.length() {
    Some(self.chars[self.pos])
  } else {
    None
  }
}

///|
fn JsonParser::advance(self : JsonParser) -> Char? {
  if self.pos < self.chars.length() {
    let c = self.chars[self.pos]
    self.pos += 1
    Some(c)
  } else {
    None
  }
}

///|
fn JsonParser::skip_ws(self : JsonParser) -> Unit {
  while !self.is_eof() {
    match self.peek() {
      Some(' ') | Some('\t') | Some('\r') | Some('\n') => self.pos += 1
      _ => break
    }
  }
}

///|
fn JsonParser::expect_literal(
  self : JsonParser,
  lit : String,
) -> Unit raise BridgeError {
  let target = lit.to_array()
  for c in target {
    match self.advance() {
      Some(ch) if ch == c => ()
      _ => raise JsonSyntaxError(self.pos, "expected literal '\{lit}'")
    }
  }
}

///|
fn parse_hex4(p : JsonParser) -> Int32 raise BridgeError {
  let mut val = 0
  for i = 0; i < 4; i = i + 1 {
    match p.advance() {
      Some(c) => {
        let d = if c >= '0' && c <= '9' {
          c.to_int() - '0'.to_int()
        } else if c >= 'a' && c <= 'f' {
          c.to_int() - 'a'.to_int() + 10
        } else if c >= 'A' && c <= 'F' {
          c.to_int() - 'A'.to_int() + 10
        } else {
          raise JsonSyntaxError(
            p.pos - 1,
            "invalid hex digit '\{c}' in \\u escape",
          )
        }
        val = val * 16 + d
      }
      None => raise JsonSyntaxError(p.pos, "unterminated \\u escape")
    }
  }
  val
}

///|
fn JsonParser::parse_string(self : JsonParser) -> String raise BridgeError {
  match self.advance() {
    Some('"') => ()
    _ => raise JsonSyntaxError(self.pos, "expected '\"'")
  }
  let buf = StringBuilder()
  while !self.is_eof() {
    match self.advance() {
      Some('"') => return buf.to_string()
      Some('\\') =>
        match self.advance() {
          Some('"') => buf.write_char('"')
          Some('\\') => buf.write_char('\\')
          Some('/') => buf.write_char('/')
          Some('b') => buf.write_char('\u{0008}')
          Some('f') => buf.write_char('\u{000C}')
          Some('n') => buf.write_char('\n')
          Some('r') => buf.write_char('\r')
          Some('t') => buf.write_char('\t')
          Some('u') => {
            let hi = parse_hex4(self)
            if hi >= 0xD800 && hi <= 0xDBFF {
              // UTF-16 surrogate pair
              if self.advance() != Some('\\') || self.advance() != Some('u') {
                raise JsonSyntaxError(
                  self.pos,
                  "high surrogate must be followed by low surrogate \\uXXXX",
                )
              }
              let lo = parse_hex4(self)
              if lo < 0xDC00 || lo > 0xDFFF {
                raise JsonSyntaxError(
                  self.pos,
                  "invalid low surrogate code unit",
                )
              }
              let cp = 0x10000 + ((hi - 0xD800) << 10) + (lo - 0xDC00)
              buf.write_char(Int32::unsafe_to_char(cp))
            } else if hi >= 0xDC00 && hi <= 0xDFFF {
              raise JsonSyntaxError(self.pos, "unpaired low surrogate")
            } else {
              buf.write_char(Int32::unsafe_to_char(hi))
            }
          }
          Some(c) =>
            raise JsonSyntaxError(self.pos - 1, "invalid escape '\\\{c}'")
          None =>
            raise JsonSyntaxError(self.pos, "unterminated escape sequence")
        }
      Some(c) => {
        if c.to_int() < 0x20 {
          raise JsonSyntaxError(
            self.pos - 1,
            "unescaped control character in JSON string",
          )
        }
        buf.write_char(c)
      }
      None => break
    }
  }
  raise JsonSyntaxError(self.pos, "unterminated JSON string")
}

///|
fn JsonParser::parse_number(self : JsonParser) -> JsonValue raise BridgeError {
  let start = self.pos
  let buf = StringBuilder()
  let mut is_int = true
  if self.peek() == Some('-') {
    buf.write_char('-')
    self.pos += 1
  }
  match self.peek() {
    Some('0') => {
      buf.write_char('0')
      self.pos += 1
    }
    Some(c) if c >= '1' && c <= '9' =>
      while !self.is_eof() {
        match self.peek() {
          Some(d) if d >= '0' && d <= '9' => {
            buf.write_char(d)
            self.pos += 1
          }
          _ => break
        }
      }
    _ => raise JsonSyntaxError(self.pos, "invalid JSON number")
  }
  if self.peek() == Some('.') {
    is_int = false
    buf.write_char('.')
    self.pos += 1
    let mut frac_digits = 0
    while !self.is_eof() {
      match self.peek() {
        Some(d) if d >= '0' && d <= '9' => {
          buf.write_char(d)
          self.pos += 1
          frac_digits += 1
        }
        _ => break
      }
    }
    if frac_digits == 0 {
      raise JsonSyntaxError(self.pos, "expected digit after decimal point")
    }
  }
  if self.peek() == Some('e') || self.peek() == Some('E') {
    is_int = false
    buf.write_char(self.advance().unwrap())
    if self.peek() == Some('+') || self.peek() == Some('-') {
      buf.write_char(self.advance().unwrap())
    }
    let mut exp_digits = 0
    while !self.is_eof() {
      match self.peek() {
        Some(d) if d >= '0' && d <= '9' => {
          buf.write_char(d)
          self.pos += 1
          exp_digits += 1
        }
        _ => break
      }
    }
    if exp_digits == 0 {
      raise JsonSyntaxError(self.pos, "expected exponent digits")
    }
  }
  let raw = buf.to_string()
  let d = @string.parse_double(raw) catch {
    _ => raise JsonSyntaxError(start, "failed to parse JSON number '\{raw}'")
  }
  if d.is_nan() || d.is_inf() {
    raise JsonSyntaxError(start, "JSON number out of finite range '\{raw}'")
  }
  JNumber(d, is_int)
}

///|
fn JsonParser::parse_value(
  self : JsonParser,
  depth : Int32,
) -> JsonValue raise BridgeError {
  if depth > MAX_JSON_DEPTH {
    raise JsonSyntaxError(self.pos, "JSON nesting exceeds limit")
  }
  self.skip_ws()
  match self.peek() {
    Some('n') => {
      self.expect_literal("null")
      JNull
    }
    Some('t') => {
      self.expect_literal("true")
      JBool(true)
    }
    Some('f') => {
      self.expect_literal("false")
      JBool(false)
    }
    Some('"') => JString(self.parse_string())
    Some('[') => {
      self.pos += 1
      self.skip_ws()
      let items : Array[JsonValue] = []
      if self.peek() == Some(']') {
        self.pos += 1
        return JArray(items)
      }
      while true {
        items.push(self.parse_value(depth + 1))
        self.skip_ws()
        match self.advance() {
          Some(',') => continue
          Some(']') => break
          _ =>
            raise JsonSyntaxError(self.pos, "expected ',' or ']' in JSON array")
        }
      }
      JArray(items)
    }
    Some('{') => {
      self.pos += 1
      self.skip_ws()
      let map : Map[String, JsonValue] = Map([])
      if self.peek() == Some('}') {
        self.pos += 1
        return JObject(map)
      }
      while true {
        self.skip_ws()
        let key = self.parse_string()
        self.skip_ws()
        match self.advance() {
          Some(':') => ()
          _ => raise JsonSyntaxError(self.pos, "expected ':' in JSON object")
        }
        let val = self.parse_value(depth + 1)
        map.set(key, val)
        self.skip_ws()
        match self.advance() {
          Some(',') => continue
          Some('}') => break
          _ =>
            raise JsonSyntaxError(
              self.pos,
              "expected ',' or '}' in JSON object",
            )
        }
      }
      JObject(map)
    }
    Some(c) if c == '-' || (c >= '0' && c <= '9') => self.parse_number()
    Some(c) => raise JsonSyntaxError(self.pos, "unexpected char '\{c}'")
    None => raise JsonSyntaxError(self.pos, "unexpected end of JSON input")
  }
}

///|
/// Parse an RFC 8259 JSON string into a `JsonValue`.
pub fn parse_json(input : String) -> JsonValue raise BridgeError {
  let p = JsonParser::new(input)
  let val = p.parse_value(0)
  p.skip_ws()
  if !p.is_eof() {
    raise JsonSyntaxError(p.pos, "unexpected trailing content in JSON")
  }
  val
}

///|
fn write_json_string(buf : StringBuilder, s : String) -> Unit {
  buf.write_char('"')
  for c in s {
    match c {
      '"' => buf.write_string("\\\"")
      '\\' => buf.write_string("\\\\")
      '\n' => buf.write_string("\\n")
      '\r' => buf.write_string("\\r")
      '\t' => buf.write_string("\\t")
      '\u{0008}' => buf.write_string("\\b")
      '\u{000C}' => buf.write_string("\\f")
      _ =>
        if c.to_int() < 0x20 {
          let hex_digits = [
            '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'a', 'b', 'c', 'd',
            'e', 'f',
          ]
          let cp = c.to_int()
          buf.write_string("\\u00")
          buf.write_char(hex_digits[(cp >> 4) & 0xF])
          buf.write_char(hex_digits[cp & 0xF])
        } else {
          buf.write_char(c)
        }
    }
  }
  buf.write_char('"')
}

///|
fn write_json_value(
  buf : StringBuilder,
  val : JsonValue,
  indent : Int32,
  level : Int32,
) -> Unit {
  match val {
    JNull => buf.write_string("null")
    JBool(b) => buf.write_string(if b { "true" } else { "false" })
    JNumber(d, is_int) =>
      if is_int && d >= -2147483648.0 && d <= 2147483647.0 {
        buf.write_string(d.to_int().to_string())
      } else {
        buf.write_string(d.to_string())
      }
    JString(s) => write_json_string(buf, s)
    JArray(items) => {
      if items.length() == 0 {
        buf.write_string("[]")
        return
      }
      buf.write_char('[')
      for i = 0; i < items.length(); i = i + 1 {
        if i > 0 {
          buf.write_char(',')
        }
        if indent > 0 {
          buf.write_char('\n')
          for k = 0; k < (level + 1) * indent; k = k + 1 {
            buf.write_char(' ')
          }
        }
        write_json_value(buf, items[i], indent, level + 1)
      }
      if indent > 0 {
        buf.write_char('\n')
        for k = 0; k < level * indent; k = k + 1 {
          buf.write_char(' ')
        }
      }
      buf.write_char(']')
    }
    JObject(map) => {
      if map.length() == 0 {
        buf.write_string("{}")
        return
      }
      let keys : Array[String] = []
      map.each(fn(k, _) { keys.push(k) })
      keys.sort()
      buf.write_char('{')
      for i = 0; i < keys.length(); i = i + 1 {
        if i > 0 {
          buf.write_char(',')
        }
        if indent > 0 {
          buf.write_char('\n')
          for k = 0; k < (level + 1) * indent; k = k + 1 {
            buf.write_char(' ')
          }
        }
        let k = keys[i]
        write_json_string(buf, k)
        buf.write_string(if indent > 0 { ": " } else { ":" })
        write_json_value(buf, map.get(k).unwrap(), indent, level + 1)
      }
      if indent > 0 {
        buf.write_char('\n')
        for k = 0; k < level * indent; k = k + 1 {
          buf.write_char(' ')
        }
      }
      buf.write_char('}')
    }
  }
}

///|
/// Serialize a `JsonValue` to compact JSON text.
pub fn JsonValue::to_json_string(self : JsonValue) -> String {
  let buf = StringBuilder()
  write_json_value(buf, self, 0, 0)
  buf.to_string()
}

///|
/// Serialize a `JsonValue` to pretty-printed JSON text.
pub fn JsonValue::to_pretty_json(
  self : JsonValue,
  indent~ : Int32 = 2,
) -> String {
  let buf = StringBuilder()
  write_json_value(buf, self, if indent < 0 { 0 } else { indent }, 0)
  buf.to_string()
}
