///|
/// XML AST node: either an element or character data text.
#derive(Debug, Eq)
pub(all) enum XmlNode {
  Element(XmlElement)
  Text(String)
}

///|
/// An XML element with its tag name and ordered child nodes.
#derive(Debug, Eq)
pub struct XmlElement {
  name : String
  children : Array[XmlNode]
}

///|
/// Errors returned by the XML parser.
#derive(Debug, Eq)
pub suberror XmlError {
  EmptyDocument
  UnexpectedEof(String)
  UnexpectedChar(Int32, String)
  MismatchedTag(String, String)
  InvalidTagName(String)
  InvalidEntity(String)
  InvalidCharRef(String)
  InvalidDeclaration(String)
  InvalidComment(String)
  InvalidProcessingInstruction(String)
  InvalidDoctype(String)
  DuplicateAttribute(String)
  TrailingContent(String)
  NestingTooDeep(Int32)
}

///|
/// Create a new XML element.
pub fn XmlElement::new(name : String, children : Array[XmlNode]) -> XmlElement {
  { name, children, }
}

///|
/// Concatenate all direct text children of an element.
/// Returns None if the element contains any child elements.
pub fn XmlElement::text_only(self : XmlElement) -> String? {
  let buf = StringBuilder()
  for child in self.children {
    match child {
      Text(s) => buf.write_string(s)
      Element(_) => return None
    }
  }
  Some(buf.to_string())
}

///|
/// Return all direct child elements, ensuring that any text children
/// between elements consist solely of XML whitespace.
pub fn XmlElement::child_elements_strict(
  self : XmlElement,
) -> Array[XmlElement]? {
  let elems : Array[XmlElement] = []
  for child in self.children {
    match child {
      Element(e) => elems.push(e)
      Text(s) => if !is_all_xml_whitespace(s) { return None }
    }
  }
  Some(elems)
}

///|
/// Check whether a character is XML 1.0 whitespace (SP, HTAB, CR, LF).
pub fn is_xml_whitespace(c : Char) -> Bool {
  c == ' ' || c == '\t' || c == '\r' || c == '\n'
}

///|
/// Check whether a string contains only XML 1.0 whitespace characters.
pub fn is_all_xml_whitespace(s : String) -> Bool {
  for c in s {
    if !is_xml_whitespace(c) {
      return false
    }
  }
  true
}
