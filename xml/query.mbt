///|
/// Structural metrics computed over an `XmlElement` DOM tree.
#derive(Debug, Eq)
pub struct TreeStats {
  element_count : Int32
  text_node_count : Int32
  max_depth : Int32
  total_text_chars : Int32
  unique_tag_names : Int32
}

///|
fn collect_stats(
  elem : XmlElement,
  depth : Int32,
  tags : Map[String, Bool],
  acc : Array[Int32],
) -> Unit {
  // acc = [elements, text_nodes, max_depth, total_text_chars]
  acc[0] += 1
  if depth > acc[2] {
    acc[2] = depth
  }
  tags.set(elem.name, true)
  for child in elem.children {
    match child {
      Element(e) => collect_stats(e, depth + 1, tags, acc)
      Text(s) => {
        acc[1] += 1
        acc[3] += s.length()
      }
    }
  }
}

///|
/// Compute element count, text count, max depth, text length, and unique tags.
pub fn XmlElement::stats(self : XmlElement) -> TreeStats {
  let tags : Map[String, Bool] = Map([])
  let acc = [0, 0, 0, 0]
  collect_stats(self, 1, tags, acc)
  {
    element_count: acc[0],
    text_node_count: acc[1],
    max_depth: acc[2],
    total_text_chars: acc[3],
    unique_tag_names: tags.length(),
  }
}

///|
/// Find the first direct child element with the given tag name.
pub fn XmlElement::find_child(self : XmlElement, name : String) -> XmlElement? {
  for child in self.children {
    match child {
      Element(e) if e.name == name => return Some(e)
      _ => ()
    }
  }
  None
}

///|
/// Find all direct child elements with the given tag name.
pub fn XmlElement::find_children(
  self : XmlElement,
  name : String,
) -> Array[XmlElement] {
  let out : Array[XmlElement] = []
  for child in self.children {
    match child {
      Element(e) if e.name == name => out.push(e)
      _ => ()
    }
  }
  out
}

///|
fn find_descendants_rec(
  elem : XmlElement,
  name : String,
  out : Array[XmlElement],
) -> Unit {
  for child in elem.children {
    match child {
      Element(e) => {
        if e.name == name {
          out.push(e)
        }
        find_descendants_rec(e, name, out)
      }
      Text(_) => ()
    }
  }
}

///|
/// Recursively find all descendant elements matching `name` in document order.
pub fn XmlElement::find_descendants(
  self : XmlElement,
  name : String,
) -> Array[XmlElement] {
  let out : Array[XmlElement] = []
  find_descendants_rec(self, name, out)
  out
}

///|
fn split_path_segments(path : String) -> Array[String] {
  let segs : Array[String] = []
  let buf = StringBuilder()
  for c in path {
    if c == '/' {
      let s = buf.to_string()
      if s.length() > 0 {
        segs.push(s)
      }
      buf.reset()
    } else {
      buf.write_char(c)
    }
  }
  let last = buf.to_string()
  if last.length() > 0 {
    segs.push(last)
  }
  segs
}

///|
/// Select all elements matching a slash-separated path relative to `self`.
/// Supports wildcard `*` for any single child tag name, e.g. `"params/param/value/*"`.
pub fn XmlElement::select_path(
  self : XmlElement,
  path : String,
) -> Array[XmlElement] {
  let segs = split_path_segments(path)
  let mut current : Array[XmlElement] = [self]
  for seg in segs {
    let next : Array[XmlElement] = []
    for elem in current {
      for child in elem.children {
        match child {
          Element(e) => if seg == "*" || e.name == seg { next.push(e) }
          Text(_) => ()
        }
      }
    }
    current = next
    if current.length() == 0 {
      break
    }
  }
  current
}

///|
/// Select the first element matching a slash-separated path, if any.
pub fn XmlElement::select_first(
  self : XmlElement,
  path : String,
) -> XmlElement? {
  let matches = self.select_path(path)
  if matches.length() > 0 {
    Some(matches[0])
  } else {
    None
  }
}

///|
/// Collect all descendant text content concatenated in document order.
pub fn XmlElement::inner_text(self : XmlElement) -> String {
  let buf = StringBuilder()
  fn walk(e : XmlElement) {
    for child in e.children {
      match child {
        Text(s) => buf.write_string(s)
        Element(sub) => walk(sub)
      }
    }
  }

  walk(self)
  buf.to_string()
}

///|
/// Walk every element in the subtree in preorder, invoking `visit(elem, depth)`.
pub fn XmlElement::walk_preorder(
  self : XmlElement,
  visit : (XmlElement, Int32) -> Unit,
) -> Unit {
  fn go(e : XmlElement, d : Int32) {
    visit(e, d)
    for child in e.children {
      match child {
        Element(sub) => go(sub, d + 1)
        Text(_) => ()
      }
    }
  }

  go(self, 0)
}

///|
/// Return a new `XmlElement` tree with all whitespace-only text nodes between
/// sibling elements stripped.
pub fn XmlElement::strip_inter_element_whitespace(
  self : XmlElement,
) -> XmlElement {
  let has_elem = has_element_child(self)
  let next_children : Array[XmlNode] = []
  for child in self.children {
    match child {
      Element(e) =>
        next_children.push(Element(e.strip_inter_element_whitespace()))
      Text(s) =>
        if !(has_elem && is_all_xml_whitespace(s)) {
          next_children.push(Text(s))
        }
    }
  }
  XmlElement::new(self.name, next_children)
}
