///|
fn write_value(buf : StringBuilder, value : Value) -> Unit raise XmlRpcError {
  buf.write_string("<value>")
  match value {
    Int(v) => {
      buf.write_string("<i4>")
      buf.write_string(v.to_string())
      buf.write_string("</i4>")
    }
    Bool(v) => {
      buf.write_string("<boolean>")
      buf.write_string(if v { "1" } else { "0" })
      buf.write_string("</boolean>")
    }
    String(v) => {
      validate_xml_string(v)
      buf.write_string("<string>")
      buf.write_string(@xml.escape_text(v))
      buf.write_string("</string>")
    }
    Double(v) => {
      let formatted = format_double(v)
      buf.write_string("<double>")
      buf.write_string(formatted)
      buf.write_string("</double>")
    }
    DateTime(dt) => {
      buf.write_string("<dateTime.iso8601>")
      buf.write_string(dt.to_iso8601())
      buf.write_string("</dateTime.iso8601>")
    }
    Base64(bytes) => {
      buf.write_string("<base64>")
      buf.write_string(base64_encode(bytes))
      buf.write_string("</base64>")
    }
    Array(items) => {
      buf.write_string("<array><data>")
      for item in items {
        write_value(buf, item)
      }
      buf.write_string("</data></array>")
    }
    Struct(map) => {
      buf.write_string("<struct>")
      let keys : Array[String] = []
      map.each(fn(k, _) { keys.push(k) })
      keys.sort()
      for k in keys {
        match map.get(k) {
          Some(v) => {
            validate_xml_string(k)
            buf.write_string("<member><name>")
            buf.write_string(@xml.escape_text(k))
            buf.write_string("</name>")
            write_value(buf, v)
            buf.write_string("</member>")
          }
          None => ()
        }
      }
      buf.write_string("</struct>")
    }
  }
  buf.write_string("</value>")
}

///|
/// Encode a standalone XML-RPC `<value>...</value>` element.
pub fn encode_value(value : Value) -> String raise XmlRpcError {
  let buf = StringBuilder()
  write_value(buf, value)
  buf.to_string()
}

///|
/// Encode an XML-RPC `<methodCall>` request document.
pub fn encode_call(call : MethodCall) -> String raise XmlRpcError {
  validate_method_name(call.method_name)
  let buf = StringBuilder()
  buf.write_string("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n")
  buf.write_string("<methodCall><methodName>")
  buf.write_string(call.method_name)
  buf.write_string("</methodName>")
  if call.params.length() > 0 {
    buf.write_string("<params>")
    for param in call.params {
      buf.write_string("<param>")
      write_value(buf, param)
      buf.write_string("</param>")
    }
    buf.write_string("</params>")
  }
  buf.write_string("</methodCall>")
  buf.to_string()
}

///|
/// Encode an XML-RPC `<methodResponse>` (either success or fault) document.
pub fn encode_response(resp : MethodResponse) -> String raise XmlRpcError {
  let buf = StringBuilder()
  buf.write_string("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n")
  buf.write_string("<methodResponse>")
  match resp {
    Success(v) => {
      buf.write_string("<params><param>")
      write_value(buf, v)
      buf.write_string("</param></params>")
    }
    Fault(f) => {
      validate_xml_string(f.message)
      buf.write_string("<fault><value><struct>")
      buf.write_string("<member><name>faultCode</name><value><i4>")
      buf.write_string(f.code.to_string())
      buf.write_string("</i4></value></member>")
      buf.write_string("<member><name>faultString</name><value><string>")
      buf.write_string(@xml.escape_text(f.message))
      buf.write_string("</string></value></member>")
      buf.write_string("</struct></value></fault>")
    }
  }
  buf.write_string("</methodResponse>")
  buf.to_string()
}

///|
/// Encode an XML-RPC `<methodCall>` with human-readable indentation.
pub fn encode_call_pretty(
  call : MethodCall,
  indent~ : Int32 = 2,
) -> String raise XmlRpcError {
  let compact = encode_call(call)
  let root = parse_xml_root(compact)
  "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" + root.to_pretty_xml(indent~)
}

///|
/// Encode an XML-RPC `<methodResponse>` with human-readable indentation.
pub fn encode_response_pretty(
  resp : MethodResponse,
  indent~ : Int32 = 2,
) -> String raise XmlRpcError {
  let compact = encode_response(resp)
  let root = parse_xml_root(compact)
  "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" + root.to_pretty_xml(indent~)
}
