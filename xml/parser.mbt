///|
const MAX_NESTING_DEPTH : Int32 = 256

///|
const MAX_ENTITY_EXPANSION_CHARS : Int32 = 1048576

///|
const MAX_ENTITY_DEPTH : Int32 = 32

///|
priv struct Parser {
  chars : Array[Char]
  mut pos : Int32
  entities : Map[String, String]
  mut entity_expanded : Int32
}

///|
fn Parser::new(input : String) -> Parser {
  { chars: input.to_array(), pos: 0, entities: Map([]), entity_expanded: 0, }
}

///|
fn Parser::is_eof(self : Parser) -> Bool {
  self.pos >= self.chars.length()
}

///|
fn Parser::peek(self : Parser) -> Char? {
  if self.pos < self.chars.length() {
    Some(self.chars[self.pos])
  } else {
    None
  }
}

///|
fn Parser::peek_at(self : Parser, offset : Int32) -> Char? {
  let idx = self.pos + offset
  if idx >= 0 && idx < self.chars.length() {
    Some(self.chars[idx])
  } else {
    None
  }
}

///|
fn Parser::advance(self : Parser) -> Char? {
  if self.pos < self.chars.length() {
    let c = self.chars[self.pos]
    self.pos += 1
    Some(c)
  } else {
    None
  }
}

///|
fn Parser::starts_with(self : Parser, s : String) -> Bool {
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
fn Parser::skip_whitespace(self : Parser) -> Unit {
  while !self.is_eof() {
    match self.peek() {
      Some(c) if is_xml_whitespace(c) => self.pos += 1
      _ => break
    }
  }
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
fn is_name_start_char(c : Char) -> Bool {
  let cp = c.to_int()
  (cp >= 'A'.to_int() && cp <= 'Z'.to_int()) ||
  (cp >= 'a'.to_int() && cp <= 'z'.to_int()) ||
  c == '_' ||
  c == ':' ||
  (cp >= 0xC0 && cp <= 0xD6) ||
  (cp >= 0xD8 && cp <= 0xF6) ||
  (cp >= 0xF8 && cp <= 0x2FF) ||
  (cp >= 0x370 && cp <= 0x37D) ||
  (cp >= 0x37F && cp <= 0x1FFF) ||
  (cp >= 0x200C && cp <= 0x200D) ||
  (cp >= 0x2070 && cp <= 0x218F) ||
  (cp >= 0x2C00 && cp <= 0x2FEF) ||
  (cp >= 0x3001 && cp <= 0xD7FF) ||
  (cp >= 0xF900 && cp <= 0xFDCF) ||
  (cp >= 0xFDF0 && cp <= 0xFFFD) ||
  (cp >= 0x10000 && cp <= 0xEFFFF)
}

///|
fn is_name_char(c : Char) -> Bool {
  if is_name_start_char(c) {
    return true
  }
  let cp = c.to_int()
  c == '-' ||
  c == '.' ||
  (cp >= '0'.to_int() && cp <= '9'.to_int()) ||
  cp == 0xB7 ||
  (cp >= 0x0300 && cp <= 0x036F) ||
  (cp >= 0x203F && cp <= 0x2040)
}

///|
fn is_valid_xml_char(cp : Int32) -> Bool {
  cp == 0x9 ||
  cp == 0xA ||
  cp == 0xD ||
  (cp >= 0x20 && cp <= 0xD7FF) ||
  (cp >= 0xE000 && cp <= 0xFFFD) ||
  (cp >= 0x10000 && cp <= 0x10FFFF)
}

///|
fn Parser::parse_name(self : Parser) -> String raise XmlError {
  match self.peek() {
    Some(c) if is_name_start_char(c) => {
      let buf = StringBuilder()
      buf.write_char(c)
      self.pos += 1
      while !self.is_eof() {
        match self.peek() {
          Some(ch) if is_name_char(ch) => {
            buf.write_char(ch)
            self.pos += 1
          }
          _ => break
        }
      }
      buf.to_string()
    }
    Some(c) =>
      raise InvalidTagName("unexpected character '\{c}' at \{self.pos}")
    None => raise UnexpectedEof("expected XML name")
  }
}

///|
fn Parser::parse_comment(self : Parser) -> Unit raise XmlError {
  // Assumes starts_with("<!--")
  self.pos += 4
  while !self.is_eof() {
    if self.starts_with("-->") {
      self.pos += 3
      return
    }
    if self.starts_with("--") {
      raise InvalidComment("'--' is forbidden inside XML comments")
    }
    match self.advance() {
      Some(c) =>
        if !is_valid_xml_char(c.to_int()) {
          raise InvalidComment("illegal XML 1.0 character in comment")
        }
      None => break
    }
  }
  raise UnexpectedEof("unterminated XML comment")
}

///|
/// Parse an XML 1.0 Processing Instruction (`<?target ...?>`).
/// Rejects targets matching `xml` case-insensitively per XML 1.0 Production [17].
fn Parser::parse_processing_instruction(self : Parser) -> Unit raise XmlError {
  // Assumes starts_with("<?")
  self.pos += 2
  let target = self.parse_name()
  if ascii_lower(target) == "xml" {
    raise InvalidProcessingInstruction(
      "PI target '\{target}' is reserved by XML 1.0",
    )
  }
  if self.starts_with("?>") {
    self.pos += 2
    return
  }
  match self.peek() {
    Some(c) if is_xml_whitespace(c) => self.pos += 1
    Some(c) =>
      raise InvalidProcessingInstruction(
        "expected whitespace or '?>' after PI target '\{target}', got '\{c}'",
      )
    None => raise UnexpectedEof("unterminated processing instruction")
  }
  while !self.is_eof() {
    if self.starts_with("?>") {
      self.pos += 2
      return
    }
    match self.advance() {
      Some(c) =>
        if !is_valid_xml_char(c.to_int()) {
          raise InvalidProcessingInstruction(
            "illegal XML 1.0 character U+\{c.to_int()} in processing instruction",
          )
        }
      None => break
    }
  }
  raise UnexpectedEof("unterminated processing instruction '<?\{target}'")
}

///|
fn is_valid_enc_name(s : String) -> Bool {
  let chars = s.to_array()
  if chars.length() == 0 {
    return false
  }
  let c0 = chars[0]
  if !((c0 >= 'A' && c0 <= 'Z') || (c0 >= 'a' && c0 <= 'z')) {
    return false
  }
  for i = 1; i < chars.length(); i = i + 1 {
    let c = chars[i]
    let ok = (c >= 'A' && c <= 'Z') ||
      (c >= 'a' && c <= 'z') ||
      (c >= '0' && c <= '9') ||
      c == '.' ||
      c == '_' ||
      c == '-'
    if !ok {
      return false
    }
  }
  true
}

///|
fn Parser::parse_xml_declaration(self : Parser) -> Unit raise XmlError {
  // Assumes starts_with("<?xml") followed by whitespace or '?'
  self.pos += 5
  match self.peek() {
    Some(c) if is_xml_whitespace(c) => self.skip_whitespace()
    _ => raise InvalidDeclaration("expected whitespace after '<?xml'")
  }
  let mut has_version = false
  let mut has_encoding = false
  let mut has_standalone = false
  while !self.is_eof() {
    if self.starts_with("?>") {
      self.pos += 2
      if !has_version {
        raise InvalidDeclaration("XML declaration missing 'version' attribute")
      }
      return
    }
    let attr_name = self.parse_name()
    self.skip_whitespace()
    match self.advance() {
      Some('=') => ()
      _ => raise InvalidDeclaration("expected '=' in XML declaration")
    }
    self.skip_whitespace()
    let quote = match self.advance() {
      Some('"') => '"'
      Some('\'') => '\''
      _ => raise InvalidDeclaration("expected quote in XML declaration")
    }
    let val_buf = StringBuilder()
    let mut closed = false
    while !self.is_eof() {
      match self.advance() {
        Some(c) if c == quote => {
          closed = true
          break
        }
        Some(c) => val_buf.write_char(c)
        None => break
      }
    }
    if !closed {
      raise UnexpectedEof("unterminated attribute in XML declaration")
    }
    let val = val_buf.to_string()
    if attr_name == "version" {
      if has_version || has_encoding || has_standalone {
        raise InvalidDeclaration(
          "'version' must appear once and first in XML declaration",
        )
      }
      if val != "1.0" && val != "1.1" {
        raise InvalidDeclaration("unsupported XML version: \{val}")
      }
      has_version = true
    } else if attr_name == "encoding" {
      if !has_version || has_encoding || has_standalone {
        raise InvalidDeclaration(
          "'encoding' must appear after 'version' and before 'standalone'",
        )
      }
      if !is_valid_enc_name(val) {
        raise InvalidDeclaration(
          "invalid XML 1.0 encoding name '\{val}' in XML declaration",
        )
      }
      has_encoding = true
    } else if attr_name == "standalone" {
      if !has_version || has_standalone {
        raise InvalidDeclaration(
          "'standalone' must appear once after 'version'",
        )
      }
      if val != "yes" && val != "no" {
        raise InvalidDeclaration(
          "XML declaration 'standalone' must be 'yes' or 'no', got '\{val}'",
        )
      }
      has_standalone = true
    } else {
      raise InvalidDeclaration(
        "unexpected attribute '\{attr_name}' in XML declaration",
      )
    }
    let had_ws = match self.peek() {
      Some(c) if is_xml_whitespace(c) => {
        self.skip_whitespace()
        true
      }
      _ => false
    }
    if !self.starts_with("?>") && !had_ws {
      raise InvalidDeclaration(
        "expected whitespace between attributes in XML declaration",
      )
    }
  }
  raise UnexpectedEof("unterminated XML declaration")
}

///|
fn Parser::parse_quoted_literal(self : Parser) -> String raise XmlError {
  let quote = match self.advance() {
    Some('"') => '"'
    Some('\'') => '\''
    Some(c) =>
      raise InvalidDoctype("expected quoted literal, got '\{c}' at \{self.pos}")
    None => raise UnexpectedEof("expected quoted literal")
  }
  let buf = StringBuilder()
  while !self.is_eof() {
    match self.advance() {
      Some(c) if c == quote => return buf.to_string()
      Some(c) => {
        if !is_valid_xml_char(c.to_int()) {
          raise InvalidDoctype("illegal XML 1.0 character in literal")
        }
        buf.write_char(c)
      }
      None => break
    }
  }
  raise UnexpectedEof("unterminated quoted literal")
}

///|
fn Parser::skip_markup_decl_rest(self : Parser) -> Unit raise XmlError {
  while !self.is_eof() {
    match self.peek() {
      Some('>') => {
        self.pos += 1
        return
      }
      Some('"') | Some('\'') => {
        let _ = self.parse_quoted_literal()
      }
      Some(_) => self.pos += 1
      None => break
    }
  }
  raise UnexpectedEof("unterminated markup declaration in DOCTYPE")
}

///|
fn Parser::parse_entity_decl(self : Parser) -> Unit raise XmlError {
  // Assumes starts_with("<!ENTITY")
  self.pos += 8
  match self.peek() {
    Some(c) if is_xml_whitespace(c) => self.skip_whitespace()
    _ => raise InvalidDoctype("expected whitespace after '<!ENTITY'")
  }
  // Parameter entity declaration: <!ENTITY % name ...>
  if self.peek() == Some('%') {
    self.pos += 1
    self.skip_whitespace()
    let _ = self.parse_name()
    self.skip_markup_decl_rest()
    return
  }
  let name = self.parse_name()
  match self.peek() {
    Some(c) if is_xml_whitespace(c) => self.skip_whitespace()
    _ => raise InvalidDoctype("expected whitespace after entity name '\{name}'")
  }
  if self.peek() == Some('"') || self.peek() == Some('\'') {
    let raw_val = self.parse_quoted_literal()
    self.skip_whitespace()
    match self.advance() {
      Some('>') => ()
      _ => raise InvalidDoctype("expected '>' closing <!ENTITY \{name}>")
    }
    // XML 1.0: first declaration wins
    if !self.entities.contains(name) {
      self.entities.set(name, raw_val)
    }
  } else if self.starts_with("SYSTEM") || self.starts_with("PUBLIC") {
    // External entity syntax accepted in DTD, but external resource fetching is disabled.
    self.skip_markup_decl_rest()
  } else {
    raise InvalidDoctype("invalid <!ENTITY \{name}> declaration")
  }
}

///|
fn Parser::parse_doctype(self : Parser) -> Unit raise XmlError {
  // Assumes starts_with("<!DOCTYPE")
  self.pos += 9
  match self.peek() {
    Some(c) if is_xml_whitespace(c) => self.skip_whitespace()
    _ => raise InvalidDoctype("expected whitespace after '<!DOCTYPE'")
  }
  let _ = self.parse_name()
  self.skip_whitespace()
  // Optional ExternalID (SYSTEM / PUBLIC)
  if self.starts_with("SYSTEM") {
    self.pos += 6
    self.skip_whitespace()
    let _ = self.parse_quoted_literal()
    self.skip_whitespace()
  } else if self.starts_with("PUBLIC") {
    self.pos += 6
    self.skip_whitespace()
    let _ = self.parse_quoted_literal()
    self.skip_whitespace()
    let _ = self.parse_quoted_literal()
    self.skip_whitespace()
  }
  // Optional internal subset: [ ... ]
  if self.peek() == Some('[') {
    self.pos += 1
    while !self.is_eof() {
      self.skip_whitespace()
      if self.peek() == Some(']') {
        self.pos += 1
        break
      } else if self.starts_with("<!--") {
        self.parse_comment()
      } else if self.starts_with("<?") {
        self.parse_processing_instruction()
      } else if self.starts_with("<!ENTITY") {
        self.parse_entity_decl()
      } else if self.starts_with("<!ELEMENT") ||
        self.starts_with("<!ATTLIST") ||
        self.starts_with("<!NOTATION") {
        self.pos += 2
        self.skip_markup_decl_rest()
      } else if self.peek() == Some('%') {
        // Parameter entity reference %name;
        self.pos += 1
        let _ = self.parse_name()
        match self.advance() {
          Some(';') => ()
          _ => raise InvalidDoctype("unterminated parameter entity reference")
        }
      } else {
        raise InvalidDoctype(
          "unexpected token in DOCTYPE internal subset at \{self.pos}",
        )
      }
    }
    self.skip_whitespace()
  }
  match self.advance() {
    Some('>') => ()
    Some(c) => raise InvalidDoctype("expected '>' to close DOCTYPE, got '\{c}'")
    None => raise UnexpectedEof("unterminated DOCTYPE declaration")
  }
}

///|
fn Parser::parse_cdata(self : Parser) -> String raise XmlError {
  // Assumes starts_with("<![CDATA[")
  self.pos += 9
  let buf = StringBuilder()
  while !self.is_eof() {
    if self.starts_with("]]>") {
      self.pos += 3
      return buf.to_string()
    }
    match self.advance() {
      Some('\r') => {
        if self.peek() == Some('\n') {
          self.pos += 1
        }
        buf.write_char('\n')
      }
      Some(c) => {
        if !is_valid_xml_char(c.to_int()) {
          raise UnexpectedChar(
            self.pos - 1,
            "illegal XML 1.0 character U+\{c.to_int()} in CDATA",
          )
        }
        buf.write_char(c)
      }
      None => break
    }
  }
  raise UnexpectedEof("unterminated CDATA section")
}

///|
fn Parser::expand_entity_value(
  self : Parser,
  raw : String,
  stack : Array[String],
) -> String raise XmlError {
  if stack.length() > MAX_ENTITY_DEPTH {
    raise InvalidEntity("entity expansion nesting too deep")
  }
  let sub = Parser::{
    chars: raw.to_array(),
    pos: 0,
    entities: self.entities,
    entity_expanded: self.entity_expanded,
  }
  let buf = StringBuilder()
  while !sub.is_eof() {
    if sub.peek() == Some('&') {
      let expanded = sub.parse_reference_with_stack(stack)
      buf.write_string(expanded)
    } else {
      match sub.advance() {
        Some('\r') => {
          if sub.peek() == Some('\n') {
            sub.pos += 1
          }
          buf.write_char('\n')
        }
        Some(c) => buf.write_char(c)
        None => break
      }
    }
  }
  self.entity_expanded = sub.entity_expanded
  buf.to_string()
}

///|
fn Parser::parse_reference_with_stack(
  self : Parser,
  stack : Array[String],
) -> String raise XmlError {
  // Assumes current char is '&'
  self.pos += 1
  if self.is_eof() {
    raise UnexpectedEof("unterminated entity or character reference")
  }
  if self.peek() == Some('#') {
    self.pos += 1
    if self.peek() == Some('x') {
      self.pos += 1
      let mut cp = 0
      let mut digits = 0
      while !self.is_eof() {
        match self.peek() {
          Some(';') => {
            self.pos += 1
            if digits == 0 {
              raise InvalidCharRef("empty hexadecimal character reference")
            }
            if !is_valid_xml_char(cp) {
              raise InvalidCharRef("invalid XML Unicode code point: \{cp}")
            }
            let b = StringBuilder()
            b.write_char(Int32::unsafe_to_char(cp))
            return b.to_string()
          }
          Some(c) => {
            let v = if c >= '0' && c <= '9' {
              c.to_int() - '0'.to_int()
            } else if c >= 'a' && c <= 'f' {
              c.to_int() - 'a'.to_int() + 10
            } else if c >= 'A' && c <= 'F' {
              c.to_int() - 'A'.to_int() + 10
            } else {
              raise InvalidCharRef(
                "invalid hex digit '\{c}' in character reference",
              )
            }
            if cp <= 0x10FFFF {
              cp = cp * 16 + v
            }
            digits += 1
            self.pos += 1
          }
          None => break
        }
      }
      raise UnexpectedEof("unterminated hexadecimal character reference")
    } else {
      let mut cp = 0
      let mut digits = 0
      while !self.is_eof() {
        match self.peek() {
          Some(';') => {
            self.pos += 1
            if digits == 0 {
              raise InvalidCharRef("empty decimal character reference")
            }
            if !is_valid_xml_char(cp) {
              raise InvalidCharRef("invalid XML Unicode code point: \{cp}")
            }
            let b = StringBuilder()
            b.write_char(Int32::unsafe_to_char(cp))
            return b.to_string()
          }
          Some(c) if c >= '0' && c <= '9' => {
            let v = c.to_int() - '0'.to_int()
            if cp <= 0x10FFFF {
              cp = cp * 10 + v
            }
            digits += 1
            self.pos += 1
          }
          Some(c) =>
            raise InvalidCharRef(
              "invalid decimal digit '\{c}' in character reference",
            )
          None => break
        }
      }
      raise UnexpectedEof("unterminated decimal character reference")
    }
  } else {
    let buf = StringBuilder()
    while !self.is_eof() {
      match self.peek() {
        Some(';') => {
          self.pos += 1
          let name = buf.to_string()
          match name {
            "lt" => return "<"
            "gt" => return ">"
            "amp" => return "&"
            "quot" => return "\""
            "apos" => return "'"
            _ =>
              match self.entities.get(name) {
                Some(raw_val) => {
                  for prev in stack {
                    if prev == name {
                      raise InvalidEntity(
                        "recursive entity reference '&\{name};'",
                      )
                    }
                  }
                  stack.push(name)
                  let expanded = self.expand_entity_value(raw_val, stack)
                  let _ = stack.pop()
                  self.entity_expanded += expanded.length()
                  if self.entity_expanded > MAX_ENTITY_EXPANSION_CHARS {
                    raise InvalidEntity("entity expansion exceeds safety limit")
                  }
                  return expanded
                }
                None => raise InvalidEntity("unknown entity '&\{name};'")
              }
          }
        }
        Some(c) if is_name_char(c) => {
          buf.write_char(c)
          self.pos += 1
        }
        Some(c) =>
          raise InvalidEntity("invalid character '\{c}' in entity reference")
        None => break
      }
    }
    raise UnexpectedEof("unterminated entity reference")
  }
}

///|
fn Parser::parse_reference(self : Parser) -> String raise XmlError {
  self.parse_reference_with_stack([])
}

///|
fn Parser::skip_attribute(
  self : Parser,
  seen : Map[String, Bool],
) -> Unit raise XmlError {
  let attr_name = self.parse_name()
  if seen.contains(attr_name) {
    raise DuplicateAttribute("duplicate attribute '\{attr_name}'")
  }
  seen.set(attr_name, true)
  self.skip_whitespace()
  match self.advance() {
    Some('=') => ()
    Some(c) =>
      raise UnexpectedChar(
        self.pos - 1,
        "expected '=' in attribute, got '\{c}'",
      )
    None => raise UnexpectedEof("expected '=' in attribute")
  }
  self.skip_whitespace()
  let quote = match self.advance() {
    Some('"') => '"'
    Some('\'') => '\''
    Some(c) =>
      raise UnexpectedChar(
        self.pos - 1,
        "expected quote for attribute value, got '\{c}'",
      )
    None => raise UnexpectedEof("expected attribute value")
  }
  while !self.is_eof() {
    match self.peek() {
      Some(c) if c == quote => {
        self.pos += 1
        return
      }
      Some('<') =>
        raise UnexpectedChar(self.pos, "'<' is not allowed in attribute value")
      Some('&') => {
        let _ = self.parse_reference()
      }
      Some(c) => {
        if !is_valid_xml_char(c.to_int()) {
          raise UnexpectedChar(
            self.pos,
            "illegal XML 1.0 character U+\{c.to_int()} in attribute value",
          )
        }
        self.pos += 1
      }
      None => break
    }
  }
  raise UnexpectedEof("unterminated attribute value")
}

///|
fn Parser::parse_element(
  self : Parser,
  depth : Int32,
) -> XmlElement raise XmlError {
  if depth > MAX_NESTING_DEPTH {
    raise NestingTooDeep(depth)
  }
  match self.advance() {
    Some('<') => ()
    Some(c) => raise UnexpectedChar(self.pos - 1, "expected '<', got '\{c}'")
    None => raise UnexpectedEof("expected '<'")
  }
  let tag_name = self.parse_name()
  // Parse optional attributes until '>' or '/>', enforcing Unique Att Spec
  let seen_attrs : Map[String, Bool] = Map([])
  let mut self_closing = false
  while !self.is_eof() {
    let had_ws = match self.peek() {
      Some(c) if is_xml_whitespace(c) => {
        self.skip_whitespace()
        true
      }
      _ => false
    }
    if self.starts_with("/>") {
      self.pos += 2
      self_closing = true
      break
    } else if self.peek() == Some('>') {
      self.pos += 1
      break
    } else if had_ws {
      self.skip_attribute(seen_attrs)
    } else {
      match self.peek() {
        Some(c) =>
          raise UnexpectedChar(
            self.pos,
            "expected '>', '/>', or whitespace in start tag <\{tag_name}>, got '\{c}'",
          )
        None => raise UnexpectedEof("unterminated start tag <\{tag_name}>")
      }
    }
  }
  if self_closing {
    return XmlElement::new(tag_name, [])
  }
  let children : Array[XmlNode] = []
  let text_buf = StringBuilder()
  let mut has_text = false
  while !self.is_eof() {
    if self.starts_with("</") {
      if has_text {
        children.push(Text(text_buf.to_string()))
        has_text = false
      }
      self.pos += 2
      let close_name = self.parse_name()
      self.skip_whitespace()
      match self.advance() {
        Some('>') => ()
        Some(c) =>
          raise UnexpectedChar(
            self.pos - 1,
            "expected '>' in closing tag </\{close_name}>, got '\{c}'",
          )
        None => raise UnexpectedEof("unterminated closing tag </\{close_name}>")
      }
      if close_name != tag_name {
        raise MismatchedTag(tag_name, close_name)
      }
      return XmlElement::new(tag_name, children)
    } else if self.starts_with("<!--") {
      if has_text {
        children.push(Text(text_buf.to_string()))
        text_buf.reset()
        has_text = false
      }
      self.parse_comment()
    } else if self.starts_with("<![CDATA[") {
      let cdata = self.parse_cdata()
      text_buf.write_string(cdata)
      has_text = true
    } else if self.starts_with("<?") {
      // XML 1.0 allows processing instructions inside element content
      self.parse_processing_instruction()
    } else if self.peek() == Some('<') {
      if has_text {
        children.push(Text(text_buf.to_string()))
        text_buf.reset()
        has_text = false
      }
      let child = self.parse_element(depth + 1)
      children.push(Element(child))
    } else if self.peek() == Some('&') {
      let resolved = self.parse_reference()
      text_buf.write_string(resolved)
      has_text = true
    } else if self.starts_with("]]>") {
      raise UnexpectedChar(self.pos, "']]>' is not allowed in character data")
    } else {
      match self.advance() {
        Some('\r') => {
          if self.peek() == Some('\n') {
            self.pos += 1
          }
          text_buf.write_char('\n')
          has_text = true
        }
        Some(c) => {
          if !is_valid_xml_char(c.to_int()) {
            raise UnexpectedChar(
              self.pos - 1,
              "illegal XML 1.0 character U+\{c.to_int()}",
            )
          }
          text_buf.write_char(c)
          has_text = true
        }
        None => break
      }
    }
  }
  raise UnexpectedEof("unclosed tag <\{tag_name}>")
}

///|
fn Parser::skip_misc(self : Parser) -> Unit raise XmlError {
  while !self.is_eof() {
    self.skip_whitespace()
    if self.starts_with("<!--") {
      self.parse_comment()
    } else if self.starts_with("<?") {
      self.parse_processing_instruction()
    } else {
      break
    }
  }
}

///|
fn Parser::is_xml_decl_start(self : Parser) -> Bool {
  if !self.starts_with("<?xml") {
    return false
  }
  match self.peek_at(5) {
    Some(c) => is_xml_whitespace(c) || c == '?'
    None => true
  }
}

///|
/// Parse a complete XML 1.0 document and return its root element.
pub fn parse_document(input : String) -> XmlElement raise XmlError {
  let p = Parser::new(input)
  // Optional UTF-8 BOM
  if p.peek() == Some('\u{FEFF}') {
    p.pos += 1
  }
  // Optional XML declaration at document start
  if p.is_xml_decl_start() {
    p.parse_xml_declaration()
  }
  p.skip_misc()
  // Optional DOCTYPE declaration in prolog
  if p.starts_with("<!DOCTYPE") {
    p.parse_doctype()
    p.skip_misc()
  }
  if p.is_eof() {
    raise EmptyDocument
  }
  if p.peek() != Some('<') ||
    p.peek_at(1) == Some('/') ||
    p.peek_at(1) == Some('!') ||
    p.peek_at(1) == Some('?') {
    raise UnexpectedChar(p.pos, "expected root element")
  }
  let root = p.parse_element(0)
  p.skip_misc()
  if !p.is_eof() {
    raise TrailingContent("unexpected content after root element at \{p.pos}")
  }
  root
}
