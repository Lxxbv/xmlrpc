///|
/// Errors raised while parsing an XML-RPC Service IDL specification.
#derive(Debug, Eq)
pub(all) suberror IdlParseError {
  UnexpectedToken(Int32, String)
  UnexpectedEof(String)
  InvalidMethodName(String)
}

///|
priv struct IdlParser {
  chars : Array[Char]
  mut pos : Int32
}

///|
fn IdlParser::new(input : String) -> IdlParser {
  { chars: input.to_array(), pos: 0, }
}

///|
fn IdlParser::is_eof(self : IdlParser) -> Bool {
  self.pos >= self.chars.length()
}

///|
fn IdlParser::peek(self : IdlParser) -> Char? {
  if self.pos < self.chars.length() {
    Some(self.chars[self.pos])
  } else {
    None
  }
}

///|
fn IdlParser::peek_at(self : IdlParser, offset : Int32) -> Char? {
  let idx = self.pos + offset
  if idx >= 0 && idx < self.chars.length() {
    Some(self.chars[idx])
  } else {
    None
  }
}

///|
fn IdlParser::advance(self : IdlParser) -> Char? {
  if self.pos < self.chars.length() {
    let c = self.chars[self.pos]
    self.pos += 1
    Some(c)
  } else {
    None
  }
}

///|
fn IdlParser::skip_ws_and_comments(
  self : IdlParser,
) -> Unit raise IdlParseError {
  while !self.is_eof() {
    match self.peek() {
      Some(' ') | Some('\t') | Some('\r') | Some('\n') => self.pos += 1
      Some('/') if self.peek_at(1) == Some('/') => {
        self.pos += 2
        while !self.is_eof() && self.peek() != Some('\n') {
          self.pos += 1
        }
      }
      Some('/') if self.peek_at(1) == Some('*') => {
        self.pos += 2
        let mut closed = false
        while !self.is_eof() {
          if self.peek() == Some('*') && self.peek_at(1) == Some('/') {
            self.pos += 2
            closed = true
            break
          }
          self.pos += 1
        }
        if !closed {
          raise UnexpectedEof("unterminated block comment in IDL")
        }
      }
      _ => break
    }
  }
}

///|
fn is_idl_ident_char(c : Char) -> Bool {
  (c >= 'A' && c <= 'Z') ||
  (c >= 'a' && c <= 'z') ||
  (c >= '0' && c <= '9') ||
  c == '_' ||
  c == '.'
}

///|
fn is_idl_method_char(c : Char) -> Bool {
  is_idl_ident_char(c) || c == ':' || c == '/'
}

///|
fn IdlParser::read_method_name(self : IdlParser) -> String raise IdlParseError {
  self.skip_ws_and_comments()
  let buf = StringBuilder()
  while !self.is_eof() {
    match self.peek() {
      Some(c) if is_idl_method_char(c) => {
        buf.write_char(c)
        self.pos += 1
      }
      _ => break
    }
  }
  let s = buf.to_string()
  if s.length() == 0 {
    raise UnexpectedToken(self.pos, "expected method name")
  }
  s
}

///|
fn IdlParser::read_ident(self : IdlParser) -> String raise IdlParseError {
  self.skip_ws_and_comments()
  let buf = StringBuilder()
  while !self.is_eof() {
    match self.peek() {
      Some(c) if is_idl_ident_char(c) => {
        buf.write_char(c)
        self.pos += 1
      }
      _ => break
    }
  }
  let s = buf.to_string()
  if s.length() == 0 {
    raise UnexpectedToken(self.pos, "expected identifier")
  }
  s
}

///|
fn IdlParser::read_string_lit(self : IdlParser) -> String raise IdlParseError {
  self.skip_ws_and_comments()
  match self.advance() {
    Some('"') => ()
    _ => raise UnexpectedToken(self.pos, "expected quoted string literal")
  }
  let buf = StringBuilder()
  while !self.is_eof() {
    match self.advance() {
      Some('"') => return buf.to_string()
      Some('\\') =>
        match self.advance() {
          Some('"') => buf.write_char('"')
          Some('\\') => buf.write_char('\\')
          Some('n') => buf.write_char('\n')
          Some('t') => buf.write_char('\t')
          Some(c) => buf.write_char(c)
          None => raise UnexpectedEof("unterminated escape in IDL string")
        }
      Some(c) => buf.write_char(c)
      None => break
    }
  }
  raise UnexpectedEof("unterminated string literal in IDL")
}

///|
fn IdlParser::expect_char(
  self : IdlParser,
  ch : Char,
) -> Unit raise IdlParseError {
  self.skip_ws_and_comments()
  match self.advance() {
    Some(c) if c == ch => ()
    Some(c) =>
      raise UnexpectedToken(self.pos - 1, "expected '\{ch}', got '\{c}'")
    None => raise UnexpectedEof("expected '\{ch}'")
  }
}

///|
fn IdlParser::expect_keyword(
  self : IdlParser,
  kw : String,
) -> Unit raise IdlParseError {
  let id = self.read_ident()
  if id != kw {
    raise UnexpectedToken(self.pos, "expected keyword '\{kw}', got '\{id}'")
  }
}

///|
fn IdlParser::parse_atom_type(self : IdlParser) -> TypeSpec raise IdlParseError {
  self.skip_ws_and_comments()
  if self.peek() == Some('(') {
    self.pos += 1
    let items : Array[TypeSpec] = []
    self.skip_ws_and_comments()
    if self.peek() != Some(')') {
      while true {
        items.push(self.parse_type())
        self.skip_ws_and_comments()
        if self.peek() == Some(',') {
          self.pos += 1
        } else {
          break
        }
      }
    }
    self.expect_char(')')
    return TTuple(items)
  }
  let name = self.read_ident()
  match name {
    "any" => TAny
    "i4" | "int" => TypeSpec::int()
    "boolean" | "bool" => TBool
    "string" => TypeSpec::string()
    "double" => TypeSpec::double()
    "dateTime.iso8601" | "datetime" => TDateTime
    "base64" | "bytes" => TypeSpec::base64()
    "array" => {
      self.expect_char('<')
      let elem = self.parse_type()
      self.expect_char('>')
      TypeSpec::array_of(elem)
    }
    "struct" => {
      self.expect_char('{')
      let fields : Array[FieldSpec] = []
      let mut allow_extra = false
      self.skip_ws_and_comments()
      while !self.is_eof() && self.peek() != Some('}') {
        if self.peek() == Some('.') &&
          self.peek_at(1) == Some('.') &&
          self.peek_at(2) == Some('.') {
          self.pos += 3
          allow_extra = true
          self.skip_ws_and_comments()
          if self.peek() == Some(',') {
            self.pos += 1
          }
          self.skip_ws_and_comments()
          break
        }
        let fname = self.read_ident()
        self.skip_ws_and_comments()
        let required = if self.peek() == Some('?') {
          self.pos += 1
          false
        } else {
          true
        }
        self.expect_char(':')
        let ftype = self.parse_type()
        fields.push({
          name: fname,
          field_type: ftype,
          required,
          description: "",
        })
        self.skip_ws_and_comments()
        if self.peek() == Some(',') || self.peek() == Some(';') {
          self.pos += 1
          self.skip_ws_and_comments()
        } else {
          break
        }
      }
      self.expect_char('}')
      TStruct(fields, allow_extra)
    }
    other => raise UnexpectedToken(self.pos, "unknown IDL type '\{other}'")
  }
}

///|
fn IdlParser::parse_type(self : IdlParser) -> TypeSpec raise IdlParseError {
  let first = self.parse_atom_type()
  self.skip_ws_and_comments()
  if self.peek() != Some('|') {
    return first
  }
  let branches : Array[TypeSpec] = [first]
  while self.peek() == Some('|') {
    self.pos += 1
    branches.push(self.parse_atom_type())
    self.skip_ws_and_comments()
  }
  TOneOf(branches)
}

///|
/// Parse an XML-RPC Service IDL text into a `ServiceSchema`.
///
/// Example:
/// ```text
/// service Calc version "1.0.0" {
///   method math.add(a: i4, b: i4) -> i4;
///   method math.stats(nums: array<double>) -> struct{ mean: double, count: i4 };
/// }
/// ```
pub fn parse_idl(input : String) -> ServiceSchema raise IdlParseError {
  let p = IdlParser::new(input)
  p.expect_keyword("service")
  let svc_name = p.read_ident()
  p.skip_ws_and_comments()
  let version = if p.peek() == Some('v') {
    p.expect_keyword("version")
    p.read_string_lit()
  } else {
    "1.0.0"
  }
  p.expect_char('{')
  let schema = ServiceSchema::new(svc_name, version)
  p.skip_ws_and_comments()
  while !p.is_eof() && p.peek() != Some('}') {
    p.expect_keyword("method")
    let mname = p.read_method_name()
    p.expect_char('(')
    let params : Array[ParamSpec] = []
    p.skip_ws_and_comments()
    if p.peek() != Some(')') {
      while true {
        let pname = p.read_ident()
        p.expect_char(':')
        let ptype = p.parse_type()
        params.push(ParamSpec::new(pname, ptype))
        p.skip_ws_and_comments()
        if p.peek() == Some(',') {
          p.pos += 1
        } else {
          break
        }
      }
    }
    p.expect_char(')')
    p.skip_ws_and_comments()
    p.expect_char('-')
    p.expect_char('>')
    let ret = p.parse_type()
    p.skip_ws_and_comments()
    if p.peek() == Some(';') {
      p.pos += 1
    }
    schema.add_method(MethodSignature::new(mname, params, ret)) catch {
      e => raise InvalidMethodName(Debug::to_repr(e).to_string())
    }
    p.skip_ws_and_comments()
  }
  p.expect_char('}')
  p.skip_ws_and_comments()
  if !p.is_eof() {
    raise UnexpectedToken(
      p.pos,
      "unexpected trailing content after service block",
    )
  }
  schema
}
