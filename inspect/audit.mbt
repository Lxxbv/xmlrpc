///|
/// Type distribution profile of an XML-RPC value tree.
#derive(Debug, Eq)
pub struct ValueProfile {
  total_nodes : Int32
  max_depth : Int32
  int_count : Int32
  bool_count : Int32
  string_count : Int32
  double_count : Int32
  datetime_count : Int32
  base64_count : Int32
  array_count : Int32
  struct_count : Int32
  total_string_chars : Int32
  total_base64_bytes : Int32
}

///|
fn profile_rec(v : @xmlrpc.Value, depth : Int32, acc : Array[Int32]) -> Unit {
  // acc:
  // 0: total_nodes, 1: max_depth, 2: int, 3: bool, 4: string, 5: double,
  // 6: datetime, 7: base64, 8: array, 9: struct, 10: str_chars, 11: b64_bytes
  acc[0] += 1
  if depth > acc[1] {
    acc[1] = depth
  }
  match v {
    Int(_) => acc[2] += 1
    Bool(_) => acc[3] += 1
    String(s) => {
      acc[4] += 1
      acc[10] += s.length()
    }
    Double(_) => acc[5] += 1
    DateTime(_) => acc[6] += 1
    Base64(bs) => {
      acc[7] += 1
      acc[11] += bs.length()
    }
    Array(items) => {
      acc[8] += 1
      for item in items {
        profile_rec(item, depth + 1, acc)
      }
    }
    Struct(map) => {
      acc[9] += 1
      map.each(fn(_, val) { profile_rec(val, depth + 1, acc) })
    }
  }
}

///|
/// Compute structural and type distribution metrics for an XML-RPC `Value`.
pub fn profile_value(v : @xmlrpc.Value) -> ValueProfile {
  let acc = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
  profile_rec(v, 1, acc)
  {
    total_nodes: acc[0],
    max_depth: acc[1],
    int_count: acc[2],
    bool_count: acc[3],
    string_count: acc[4],
    double_count: acc[5],
    datetime_count: acc[6],
    base64_count: acc[7],
    array_count: acc[8],
    struct_count: acc[9],
    total_string_chars: acc[10],
    total_base64_bytes: acc[11],
  }
}

///|
/// Informational audit notes highlighting valid alternative encodings or XML features.
#derive(Debug, Eq)
pub struct AuditReport {
  root_kind : String
  valid_xmlrpc : Bool
  error_message : String?
  xml_stats : @xml.TreeStats?
  value_profile : ValueProfile?
  notes : Array[String]
}

///|
/// Audit a raw XML-RPC wire message (either `<methodCall>` or `<methodResponse>`),
/// collecting DOM stats, value type profile, and alternative-encoding observations.
pub fn audit_xml_message(input : String) -> AuditReport {
  let notes : Array[String] = []
  // Check token-level features (comments, PIs, CDATA, DOCTYPE)
  let tok_res : Result[@xml.TokenSummary, @xml.XmlError] = Ok(
    @xml.summarize_tokens(@xml.tokenize(input)),
  ) catch {
    e => Err(e)
  }
  match tok_res {
    Ok(ts) => {
      if ts.comments > 0 {
        notes.push("contains \{ts.comments} XML comment(s)")
      }
      if ts.processing_instructions > 0 {
        notes.push(
          "contains \{ts.processing_instructions} XML processing instruction(s)",
        )
      }
      if ts.cdata_sections > 0 {
        notes.push("contains \{ts.cdata_sections} CDATA section(s)")
      }
      if ts.self_closing_tags > 0 {
        notes.push("uses \{ts.self_closing_tags} self-closing tag(s)")
      }
    }
    Err(_) => ()
  }
  let root = @xml.parse_document(input) catch {
    e =>
      return {
        root_kind: "invalid-xml",
        valid_xmlrpc: false,
        error_message: Some(Debug::to_repr(e).to_string()),
        xml_stats: None,
        value_profile: None,
        notes,
      }
  }
  let xstats = root.stats()
  // Detect alternative encodings in DOM
  let int_aliases = root.find_descendants("int")
  if int_aliases.length() > 0 {
    notes.push("uses <int> alias \{int_aliases.length()} time(s)")
  }
  let values = root.find_descendants("value")
  let mut untyped_values = 0
  for v in values {
    let mut has_child_elem = false
    for c in v.children {
      if c is Element(_) {
        has_child_elem = true
        break
      }
    }
    if !has_child_elem {
      untyped_values += 1
    }
  }
  if untyped_values > 0 {
    notes.push(
      "uses untyped <value> string shorthand \{untyped_values} time(s)",
    )
  }
  if root.name == "methodCall" {
    try {
      let call = @xmlrpc.decode_call(input)
      let prof = profile_value(@xmlrpc.Value::array(call.params))
      {
        root_kind: "methodCall",
        valid_xmlrpc: true,
        error_message: None,
        xml_stats: Some(xstats),
        value_profile: Some(prof),
        notes,
      }
    } catch {
      e =>
        {
          root_kind: "methodCall",
          valid_xmlrpc: false,
          error_message: Some(Debug::to_repr(e).to_string()),
          xml_stats: Some(xstats),
          value_profile: None,
          notes,
        }
    }
  } else if root.name == "methodResponse" {
    try {
      let resp = @xmlrpc.decode_response(input)
      let prof = match resp {
        Success(v) => Some(profile_value(v))
        Fault(_) => None
      }
      {
        root_kind: "methodResponse",
        valid_xmlrpc: true,
        error_message: None,
        xml_stats: Some(xstats),
        value_profile: prof,
        notes,
      }
    } catch {
      e =>
        {
          root_kind: "methodResponse",
          valid_xmlrpc: false,
          error_message: Some(Debug::to_repr(e).to_string()),
          xml_stats: Some(xstats),
          value_profile: None,
          notes,
        }
    }
  } else {
    {
      root_kind: root.name,
      valid_xmlrpc: false,
      error_message: Some(
        "unexpected root element <\{root.name}>; expected <methodCall> or <methodResponse>",
      ),
      xml_stats: Some(xstats),
      value_profile: None,
      notes,
    }
  }
}
