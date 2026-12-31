///|
/// Options controlling W3C Canonical XML 1.0 (C14N) output.
#derive(Debug, Eq)
pub struct C14nOptions {
  with_comments : Bool
  strip_inter_element_ws : Bool
}

///|
pub fn C14nOptions::default() -> C14nOptions {
  { with_comments: false, strip_inter_element_ws: false, }
}

///|
/// Escape character data according to W3C Canonical XML 1.0:
/// `&` -> `&amp;`, `<` -> `&lt;`, `>` -> `&gt;`, `\r` -> `&#xD;`.
pub fn escape_c14n_text(s : String) -> String {
  let buf = StringBuilder()
  for c in s {
    match c {
      '&' => buf.write_string("&amp;")
      '<' => buf.write_string("&lt;")
      '>' => buf.write_string("&gt;")
      '\r' => buf.write_string("&#xD;")
      _ => buf.write_char(c)
    }
  }
  buf.to_string()
}

///|
/// Escape attribute values according to W3C Canonical XML 1.0:
/// `&`, `<`, `"`, `\t` (`&#x9;`), `\n` (`&#xA;`), `\r` (`&#xD;`).
pub fn escape_c14n_attr(s : String) -> String {
  let buf = StringBuilder()
  for c in s {
    match c {
      '&' => buf.write_string("&amp;")
      '<' => buf.write_string("&lt;")
      '"' => buf.write_string("&quot;")
      '\t' => buf.write_string("&#x9;")
      '\n' => buf.write_string("&#xA;")
      '\r' => buf.write_string("&#xD;")
      _ => buf.write_char(c)
    }
  }
  buf.to_string()
}

///|
fn write_c14n_element(
  buf : StringBuilder,
  elem : XmlElement,
  strip_ws : Bool,
) -> Unit {
  // W3C C14N always uses explicit start/end tags, never self-closing `<tag/>`.
  buf.write_char('<')
  buf.write_string(elem.name)
  buf.write_char('>')
  let has_elem = has_element_child(elem)
  for child in elem.children {
    match child {
      Element(e) => write_c14n_element(buf, e, strip_ws)
      Text(s) =>
        if !(strip_ws && has_elem && is_all_xml_whitespace(s)) {
          buf.write_string(escape_c14n_text(s))
        }
    }
  }
  buf.write_string("</")
  buf.write_string(elem.name)
  buf.write_char('>')
}

///|
/// Render an `XmlElement` tree into W3C Canonical XML 1.0 form.
/// Self-closing tags are expanded into `<tag></tag>`, and text is escaped per C14N.
pub fn XmlElement::to_c14n(
  self : XmlElement,
  options~ : C14nOptions = C14nOptions::default(),
) -> String {
  let buf = StringBuilder()
  write_c14n_element(buf, self, options.strip_inter_element_ws)
  buf.to_string()
}

///|
/// Parse an XML 1.0 document and produce its Canonical XML 1.0 representation.
pub fn canonicalize_document(
  input : String,
  options~ : C14nOptions = C14nOptions::default(),
) -> String raise XmlError {
  let root = parse_document(input)
  root.to_c14n(options~)
}

///|
/// Check whether two XML 1.0 documents are structurally equivalent after
/// canonicalization (ignoring XML declarations, comments, PIs, and formatting).
pub fn xml_equivalent(
  a : String,
  b : String,
  ignore_inter_element_ws~ : Bool = true,
) -> Bool raise XmlError {
  let opts : C14nOptions = {
    with_comments: false,
    strip_inter_element_ws: ignore_inter_element_ws,
  }
  canonicalize_document(a, options=opts) ==
  canonicalize_document(b, options=opts)
}
