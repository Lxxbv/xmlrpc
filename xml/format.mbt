///|
fn write_indent(buf : StringBuilder, spaces : Int32) -> Unit {
  for i = 0; i < spaces; i = i + 1 {
    buf.write_char(' ')
  }
}

///|
fn write_compact(buf : StringBuilder, elem : XmlElement) -> Unit {
  buf.write_char('<')
  buf.write_string(elem.name)
  if elem.children.length() == 0 {
    buf.write_string("/>")
    return
  }
  buf.write_char('>')
  for child in elem.children {
    match child {
      Text(s) => buf.write_string(escape_text(s))
      Element(e) => write_compact(buf, e)
    }
  }
  buf.write_string("</")
  buf.write_string(elem.name)
  buf.write_char('>')
}

///|
fn has_element_child(elem : XmlElement) -> Bool {
  for child in elem.children {
    if child is Element(_) {
      return true
    }
  }
  false
}

///|
fn write_pretty(
  buf : StringBuilder,
  elem : XmlElement,
  level : Int32,
  indent : Int32,
) -> Unit {
  write_indent(buf, level * indent)
  buf.write_char('<')
  buf.write_string(elem.name)
  if elem.children.length() == 0 {
    buf.write_string("/>")
    return
  }
  buf.write_char('>')
  if !has_element_child(elem) {
    for child in elem.children {
      match child {
        Text(s) => buf.write_string(escape_text(s))
        Element(_) => ()
      }
    }
    buf.write_string("</")
    buf.write_string(elem.name)
    buf.write_char('>')
    return
  }
  buf.write_char('\n')
  for child in elem.children {
    match child {
      Element(e) => {
        write_pretty(buf, e, level + 1, indent)
        buf.write_char('\n')
      }
      Text(s) =>
        if !is_all_xml_whitespace(s) {
          write_indent(buf, (level + 1) * indent)
          buf.write_string(escape_text(s))
          buf.write_char('\n')
        }
    }
  }
  write_indent(buf, level * indent)
  buf.write_string("</")
  buf.write_string(elem.name)
  buf.write_char('>')
}

///|
/// Serialize an `XmlElement` into a compact XML string.
pub fn XmlElement::to_xml_string(self : XmlElement) -> String {
  let buf = StringBuilder()
  write_compact(buf, self)
  buf.to_string()
}

///|
/// Serialize an `XmlElement` into an indented, human-readable XML string.
pub fn XmlElement::to_pretty_xml(
  self : XmlElement,
  indent~ : Int32 = 2,
) -> String {
  let buf = StringBuilder()
  write_pretty(buf, self, 0, if indent < 0 { 0 } else { indent })
  buf.to_string()
}
