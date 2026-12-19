///|
fn parse_xml_root(input : String) -> @xml.XmlElement raise XmlRpcError {
  @xml.parse_document(input) catch {
    e => raise XmlParseError(Debug::to_repr(e).to_string())
  }
}

///|
fn expect_child_elements(
  elem : @xml.XmlElement,
) -> Array[@xml.XmlElement] raise XmlRpcError {
  match elem.child_elements_strict() {
    Some(children) => children
    None =>
      raise InvalidStructure(
        "unexpected non-whitespace character data inside <\{elem.name}>",
      )
  }
}

///|
fn expect_text_only(elem : @xml.XmlElement) -> String raise XmlRpcError {
  match elem.text_only() {
    Some(s) => s
    None =>
      raise InvalidStructure("unexpected child element inside <\{elem.name}>")
  }
}

///|
fn decode_array_elem(elem : @xml.XmlElement) -> Value raise XmlRpcError {
  let children = expect_child_elements(elem)
  if children.length() != 1 || children[0].name != "data" {
    raise InvalidStructure("<array> must contain exactly one <data> child")
  }
  let data_children = expect_child_elements(children[0])
  let items : Array[Value] = []
  for child in data_children {
    if child.name != "value" {
      raise InvalidStructure(
        "<data> may only contain <value> elements, got <\{child.name}>",
      )
    }
    items.push(decode_value_elem(child))
  }
  Array(items)
}

///|
fn decode_struct_elem(elem : @xml.XmlElement) -> Value raise XmlRpcError {
  let children = expect_child_elements(elem)
  let map : Map[String, Value] = Map([])
  for child in children {
    if child.name != "member" {
      raise InvalidStructure(
        "<struct> may only contain <member> elements, got <\{child.name}>",
      )
    }
    let member_children = expect_child_elements(child)
    if member_children.length() != 2 {
      raise InvalidStructure(
        "<member> must contain exactly one <name> and one <value>",
      )
    }
    let mut member_name : String? = None
    let mut member_val : Value? = None
    for mc in member_children {
      if mc.name == "name" {
        if member_name is Some(_) {
          raise InvalidStructure("duplicate <name> in <member>")
        }
        member_name = Some(expect_text_only(mc))
      } else if mc.name == "value" {
        if member_val is Some(_) {
          raise InvalidStructure("duplicate <value> in <member>")
        }
        member_val = Some(decode_value_elem(mc))
      } else {
        raise InvalidStructure("unexpected <\{mc.name}> inside <member>")
      }
    }
    match (member_name, member_val) {
      (Some(k), Some(v)) => {
        if map.contains(k) {
          raise DuplicateMember("duplicate struct member '\{k}'")
        }
        map.set(k, v)
      }
      _ =>
        raise InvalidStructure("<member> must contain both <name> and <value>")
    }
  }
  Struct(map)
}

///|
fn decode_value_elem(elem : @xml.XmlElement) -> Value raise XmlRpcError {
  if elem.name != "value" {
    raise InvalidStructure("expected <value>, got <\{elem.name}>")
  }
  let mut child_elem : @xml.XmlElement? = None
  let text_buf = StringBuilder()
  let mut has_non_ws_text = false
  for node in elem.children {
    match node {
      Element(e) => {
        if child_elem is Some(_) {
          raise InvalidStructure(
            "<value> must contain at most one type element",
          )
        }
        child_elem = Some(e)
      }
      Text(s) => {
        if !@xml.is_all_xml_whitespace(s) {
          has_non_ws_text = true
        }
        text_buf.write_string(s)
      }
    }
  }
  match child_elem {
    None =>
      // Spec: If no type is indicated, the type is string (preserving all text/whitespace).
      String(text_buf.to_string())
    Some(inner) => {
      if has_non_ws_text {
        raise InvalidStructure(
          "unexpected character data alongside <\{inner.name}> inside <value>",
        )
      }
      match inner.name {
        "i4" | "int" => Int(parse_i4(expect_text_only(inner)))
        "boolean" => Bool(parse_bool(expect_text_only(inner)))
        "string" => String(expect_text_only(inner))
        "double" => Double(parse_double(expect_text_only(inner)))
        "dateTime.iso8601" => DateTime(parse_datetime(expect_text_only(inner)))
        "base64" => Base64(base64_decode(expect_text_only(inner)))
        "array" => decode_array_elem(inner)
        "struct" => decode_struct_elem(inner)
        other => raise UnsupportedType("unsupported XML-RPC type <\{other}>")
      }
    }
  }
}

///|
fn decode_param_elem(elem : @xml.XmlElement) -> Value raise XmlRpcError {
  if elem.name != "param" {
    raise InvalidStructure("expected <param>, got <\{elem.name}>")
  }
  let children = expect_child_elements(elem)
  if children.length() != 1 || children[0].name != "value" {
    raise InvalidStructure("<param> must contain exactly one <value>")
  }
  decode_value_elem(children[0])
}

///|
/// Decode a standalone XML-RPC `<value>...</value>` element.
pub fn decode_value(input : String) -> Value raise XmlRpcError {
  let root = parse_xml_root(input)
  decode_value_elem(root)
}

///|
/// Decode an XML-RPC `<methodCall>` request document.
pub fn decode_call(input : String) -> MethodCall raise XmlRpcError {
  let root = parse_xml_root(input)
  if root.name != "methodCall" {
    raise InvalidStructure("expected <methodCall>, got <\{root.name}>")
  }
  let children = expect_child_elements(root)
  let mut method_name : String? = None
  let mut params : Array[Value]? = None
  for child in children {
    if child.name == "methodName" {
      if method_name is Some(_) {
        raise InvalidStructure("duplicate <methodName> in <methodCall>")
      }
      let name = expect_text_only(child)
      validate_method_name(name)
      method_name = Some(name)
    } else if child.name == "params" {
      if params is Some(_) {
        raise InvalidStructure("duplicate <params> in <methodCall>")
      }
      let param_elems = expect_child_elements(child)
      let arr : Array[Value] = []
      for pe in param_elems {
        arr.push(decode_param_elem(pe))
      }
      params = Some(arr)
    } else {
      raise InvalidStructure("unexpected <\{child.name}> inside <methodCall>")
    }
  }
  match method_name {
    Some(name) => MethodCall::new(name, params.unwrap_or([]))
    None => raise InvalidStructure("<methodCall> missing <methodName>")
  }
}

///|
/// Decode an XML-RPC `<methodResponse>` document (success or fault).
pub fn decode_response(input : String) -> MethodResponse raise XmlRpcError {
  let root = parse_xml_root(input)
  if root.name != "methodResponse" {
    raise InvalidStructure("expected <methodResponse>, got <\{root.name}>")
  }
  let children = expect_child_elements(root)
  if children.length() != 1 {
    raise InvalidStructure(
      "<methodResponse> must contain exactly one <params> or <fault>, got \{children.length()} elements",
    )
  }
  let child = children[0]
  if child.name == "params" {
    let param_elems = expect_child_elements(child)
    if param_elems.length() != 1 {
      raise InvalidStructure(
        "<methodResponse> <params> must contain exactly one <param>, got \{param_elems.length()}",
      )
    }
    let val = decode_param_elem(param_elems[0])
    Success(val)
  } else if child.name == "fault" {
    let fault_children = expect_child_elements(child)
    if fault_children.length() != 1 || fault_children[0].name != "value" {
      raise InvalidFault("<fault> must contain exactly one <value>")
    }
    let val = decode_value_elem(fault_children[0])
    match val {
      Struct(map) => {
        if map.length() != 2 {
          raise InvalidFault(
            "<fault> struct must contain exactly 'faultCode' and 'faultString', got \{map.length()} members",
          )
        }
        let code = match map.get("faultCode") {
          Some(Int(c)) => c
          Some(_) => raise InvalidFault("'faultCode' must be an integer")
          None => raise InvalidFault("<fault> struct missing 'faultCode'")
        }
        let msg = match map.get("faultString") {
          Some(String(s)) => s
          Some(_) => raise InvalidFault("'faultString' must be a string")
          None => raise InvalidFault("<fault> struct missing 'faultString'")
        }
        Fault(Fault::new(code, msg))
      }
      _ => raise InvalidFault("<fault> value must be a <struct>")
    }
  } else {
    raise InvalidStructure(
      "<methodResponse> child must be <params> or <fault>, got <\{child.name}>",
    )
  }
}
