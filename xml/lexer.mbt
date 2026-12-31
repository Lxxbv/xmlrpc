///|
/// Source span tracking 0-based character offset and 1-based line/column coordinates.
#derive(Debug, Eq)
pub struct Span {
  start : Int32
  end : Int32
  line : Int32
  col : Int32
}

///|
pub fn Span::new(start : Int32, end : Int32, line : Int32, col : Int32) -> Span {
  { start, end, line, col, }
}

///|
/// Token kinds emitted by the XML 1.0 lexical scanner.
#derive(Debug, Eq)
pub(all) enum XmlTokenKind {
  XmlDecl(String)
  Doctype(String)
  Comment(String)
  ProcessingInstruction(String, String)
  Cdata(String)
  StartTag(String, Array[(String, String)], Bool)
  EndTag(String)
  Text(String)
}

///|
/// A lexed XML token paired with its exact source span.
#derive(Debug, Eq)
pub struct XmlToken {
  kind : XmlTokenKind
  span : Span
}

///|
priv struct Lexer {
  chars : Array[Char]
  mut pos : Int32
  mut line : Int32
  mut col : Int32
}

///|
fn Lexer::new(input : String) -> Lexer {
  { chars: input.to_array(), pos: 0, line: 1, col: 1, }
}

///|
fn Lexer::is_eof(self : Lexer) -> Bool {
  self.pos >= self.chars.length()
}

///|
fn Lexer::peek(self : Lexer) -> Char? {
  if self.pos < self.chars.length() {
    Some(self.chars[self.pos])
  } else {
    None
  }
}

///|
fn Lexer::advance(self : Lexer) -> Char? {
  if self.pos >= self.chars.length() {
    return None
  }
  let c = self.chars[self.pos]
  self.pos += 1
  if c == '\n' {
    self.line += 1
    self.col = 1
  } else {
    self.col += 1
  }
  Some(c)
}

///|
fn Lexer::starts_with(self : Lexer, s : String) -> Bool {
  let target = s.to_array()
  if self.pos + target.length() > self.chars.length() {
    return false
  }
  for i = 0; i < target.length(); i = i + 1 {
    if self.chars[self.pos + i] != target[i] {
      return false
    }
  }
  true
}

///|
fn Lexer::skip_n(self : Lexer, n : Int32) -> Unit {
  for i = 0; i < n; i = i + 1 {
    let _ = self.advance()
  }
}

///|
fn Lexer::skip_ws(self : Lexer) -> Unit {
  while !self.is_eof() {
    match self.peek() {
      Some(c) if is_xml_whitespace(c) => {
        let _ = self.advance()
      }
      _ => break
    }
  }
}

///|
fn Lexer::read_name(self : Lexer) -> String raise XmlError {
  match self.peek() {
    Some(c) if is_name_start_char(c) => {
      let buf = StringBuilder()
      buf.write_char(c)
      let _ = self.advance()
      while !self.is_eof() {
        match self.peek() {
          Some(ch) if is_name_char(ch) => {
            buf.write_char(ch)
            let _ = self.advance()
          }
          _ => break
        }
      }
      buf.to_string()
    }
    Some(c) =>
      raise InvalidTagName(
        "unexpected char '\{c}' at line \{self.line}, col \{self.col}",
      )
    None => raise UnexpectedEof("expected XML name")
  }
}

///|
fn Lexer::read_quoted(self : Lexer) -> String raise XmlError {
  let quote = match self.advance() {
    Some('"') => '"'
    Some('\'') => '\''
    Some(c) =>
      raise UnexpectedChar(
        self.pos - 1,
        "expected quote at line \{self.line}, col \{self.col}, got '\{c}'",
      )
    None => raise UnexpectedEof("expected quoted string")
  }
  let buf = StringBuilder()
  while !self.is_eof() {
    match self.advance() {
      Some(c) if c == quote => return buf.to_string()
      Some(c) => buf.write_char(c)
      None => break
    }
  }
  raise UnexpectedEof("unterminated quoted string")
}

///|
fn Lexer::lex_comment(
  self : Lexer,
  start : Int32,
  line : Int32,
  col : Int32,
) -> XmlToken raise XmlError {
  self.skip_n(4) // <!--
  let buf = StringBuilder()
  while !self.is_eof() {
    if self.starts_with("-->") {
      self.skip_n(3)
      return {
        kind: Comment(buf.to_string()),
        span: Span::new(start, self.pos, line, col),
      }
    }
    if self.starts_with("--") {
      raise InvalidComment("'--' is forbidden inside XML comment")
    }
    match self.advance() {
      Some(c) => buf.write_char(c)
      None => break
    }
  }
  raise UnexpectedEof("unterminated XML comment")
}

///|
fn Lexer::lex_cdata(
  self : Lexer,
  start : Int32,
  line : Int32,
  col : Int32,
) -> XmlToken raise XmlError {
  self.skip_n(9) // <![CDATA[
  let buf = StringBuilder()
  while !self.is_eof() {
    if self.starts_with("]]>") {
      self.skip_n(3)
      return {
        kind: Cdata(buf.to_string()),
        span: Span::new(start, self.pos, line, col),
      }
    }
    match self.advance() {
      Some(c) => buf.write_char(c)
      None => break
    }
  }
  raise UnexpectedEof("unterminated CDATA section")
}

///|
fn Lexer::lex_doctype(
  self : Lexer,
  start : Int32,
  line : Int32,
  col : Int32,
) -> XmlToken raise XmlError {
  self.skip_n(9) // <!DOCTYPE
  let buf = StringBuilder()
  let mut bracket_depth = 0
  while !self.is_eof() {
    match self.peek() {
      Some('"') | Some('\'') => {
        let q = self.peek().unwrap()
        let lit = self.read_quoted()
        buf.write_char(q)
        buf.write_string(lit)
        buf.write_char(q)
      }
      Some('[') => {
        bracket_depth += 1
        buf.write_char('[')
        let _ = self.advance()
      }
      Some(']') => {
        if bracket_depth > 0 {
          bracket_depth -= 1
        }
        buf.write_char(']')
        let _ = self.advance()
      }
      Some('>') if bracket_depth == 0 => {
        let _ = self.advance()
        return {
          kind: Doctype(buf.to_string()),
          span: Span::new(start, self.pos, line, col),
        }
      }
      Some(c) => {
        buf.write_char(c)
        let _ = self.advance()
      }
      None => break
    }
  }
  raise UnexpectedEof("unterminated DOCTYPE declaration")
}

///|
fn Lexer::lex_pi_or_decl(
  self : Lexer,
  start : Int32,
  line : Int32,
  col : Int32,
) -> XmlToken raise XmlError {
  self.skip_n(2) // <?
  let target = self.read_name()
  let data = StringBuilder()
  if self.starts_with("?>") {
    self.skip_n(2)
  } else {
    match self.peek() {
      Some(c) if is_xml_whitespace(c) => {
        let _ = self.advance()
      }
      _ =>
        raise InvalidProcessingInstruction(
          "expected whitespace or '?>' after target '\{target}'",
        )
    }
    let mut closed = false
    while !self.is_eof() {
      if self.starts_with("?>") {
        self.skip_n(2)
        closed = true
        break
      }
      match self.advance() {
        Some(c) => data.write_char(c)
        None => break
      }
    }
    if !closed {
      raise UnexpectedEof("unterminated processing instruction '<?\{target}'")
    }
  }
  let kind = if target == "xml" && start == 0 {
    XmlDecl(data.to_string())
  } else if ascii_lower(target) == "xml" {
    raise InvalidProcessingInstruction(
      "reserved PI target '\{target}' at line \{line}, col \{col}",
    )
  } else {
    ProcessingInstruction(target, data.to_string())
  }
  { kind, span: Span::new(start, self.pos, line, col), }
}

///|
fn Lexer::lex_end_tag(
  self : Lexer,
  start : Int32,
  line : Int32,
  col : Int32,
) -> XmlToken raise XmlError {
  self.skip_n(2) // </
  let name = self.read_name()
  self.skip_ws()
  match self.advance() {
    Some('>') =>
      { kind: EndTag(name), span: Span::new(start, self.pos, line, col), }
    Some(c) =>
      raise UnexpectedChar(
        self.pos - 1,
        "expected '>' in </\{name}>, got '\{c}'",
      )
    None => raise UnexpectedEof("unterminated closing tag </\{name}>")
  }
}

///|
fn Lexer::lex_start_tag(
  self : Lexer,
  start : Int32,
  line : Int32,
  col : Int32,
) -> XmlToken raise XmlError {
  let _ = self.advance() // <
  let name = self.read_name()
  let attrs : Array[(String, String)] = []
  let seen : Map[String, Bool] = Map([])
  while !self.is_eof() {
    let had_ws = match self.peek() {
      Some(c) if is_xml_whitespace(c) => {
        self.skip_ws()
        true
      }
      _ => false
    }
    if self.starts_with("/>") {
      self.skip_n(2)
      return {
        kind: StartTag(name, attrs, true),
        span: Span::new(start, self.pos, line, col),
      }
    }
    if self.peek() == Some('>') {
      let _ = self.advance()
      return {
        kind: StartTag(name, attrs, false),
        span: Span::new(start, self.pos, line, col),
      }
    }
    if !had_ws {
      raise UnexpectedChar(
        self.pos,
        "expected whitespace, '>', or '/>' in <\{name}>",
      )
    }
    let attr_name = self.read_name()
    if seen.contains(attr_name) {
      raise DuplicateAttribute(
        "duplicate attribute '\{attr_name}' in <\{name}>",
      )
    }
    seen.set(attr_name, true)
    self.skip_ws()
    match self.advance() {
      Some('=') => ()
      _ => raise UnexpectedChar(self.pos - 1, "expected '=' in attribute")
    }
    self.skip_ws()
    let attr_val = self.read_quoted()
    attrs.push((attr_name, attr_val))
  }
  raise UnexpectedEof("unterminated start tag <\{name}>")
}

///|
fn Lexer::lex_text(
  self : Lexer,
  start : Int32,
  line : Int32,
  col : Int32,
) -> XmlToken {
  let buf = StringBuilder()
  while !self.is_eof() && self.peek() != Some('<') {
    match self.advance() {
      Some(c) => buf.write_char(c)
      None => break
    }
  }
  { kind: Text(buf.to_string()), span: Span::new(start, self.pos, line, col), }
}

///|
/// Tokenize an XML 1.0 document into a sequence of `XmlToken`s with line/column spans.
pub fn tokenize(input : String) -> Array[XmlToken] raise XmlError {
  let lex = Lexer::new(input)
  if lex.peek() == Some('\u{FEFF}') {
    let _ = lex.advance()
  }
  let tokens : Array[XmlToken] = []
  while !lex.is_eof() {
    let start = lex.pos
    let line = lex.line
    let col = lex.col
    if lex.starts_with("<!--") {
      tokens.push(lex.lex_comment(start, line, col))
    } else if lex.starts_with("<![CDATA[") {
      tokens.push(lex.lex_cdata(start, line, col))
    } else if lex.starts_with("<!DOCTYPE") {
      tokens.push(lex.lex_doctype(start, line, col))
    } else if lex.starts_with("<?") {
      tokens.push(lex.lex_pi_or_decl(start, line, col))
    } else if lex.starts_with("</") {
      tokens.push(lex.lex_end_tag(start, line, col))
    } else if lex.peek() == Some('<') {
      tokens.push(lex.lex_start_tag(start, line, col))
    } else {
      tokens.push(lex.lex_text(start, line, col))
    }
  }
  tokens
}

///|
/// Return a compact human-readable summary of token counts by category.
#derive(Debug, Eq)
pub struct TokenSummary {
  total : Int32
  start_tags : Int32
  end_tags : Int32
  self_closing_tags : Int32
  text_nodes : Int32
  comments : Int32
  processing_instructions : Int32
  cdata_sections : Int32
}

///|
/// Compute structural statistics over a token stream produced by `tokenize`.
pub fn summarize_tokens(tokens : Array[XmlToken]) -> TokenSummary {
  let mut start_tags = 0
  let mut end_tags = 0
  let mut self_closing_tags = 0
  let mut text_nodes = 0
  let mut comments = 0
  let mut processing_instructions = 0
  let mut cdata_sections = 0
  for tok in tokens {
    match tok.kind {
      StartTag(_, _, true) => self_closing_tags += 1
      StartTag(_, _, false) => start_tags += 1
      EndTag(_) => end_tags += 1
      Text(_) => text_nodes += 1
      Comment(_) => comments += 1
      ProcessingInstruction(_, _) => processing_instructions += 1
      Cdata(_) => cdata_sections += 1
      XmlDecl(_) | Doctype(_) => ()
    }
  }
  {
    total: tokens.length(),
    start_tags,
    end_tags,
    self_closing_tags,
    text_nodes,
    comments,
    processing_instructions,
    cdata_sections,
  }
}
