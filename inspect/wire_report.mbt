///|
/// Comprehensive diagnostic summary of an XML-RPC wire payload, combining
/// lexical token statistics, DOM metrics, value type distribution, canonical
/// fingerprint, and compliance observations.
pub fn format_wire_report(input : String) -> String {
  let audit = audit_xml_message(input)
  let buf = StringBuilder()
  buf.write_string("=== XML-RPC Wire Inspection Report ===\n")
  buf.write_string("Root Element : \{audit.root_kind}\n")
  buf.write_string(
    "Valid XML-RPC: \{if audit.valid_xmlrpc { "YES" } else { "NO" }}\n",
  )
  match audit.error_message {
    Some(err) => buf.write_string("Error        : \{err}\n")
    None => ()
  }
  match audit.xml_stats {
    Some(st) =>
      buf.write_string(
        "XML DOM      : \{st.element_count} elements, \{st.text_node_count} text nodes, max depth \{st.max_depth}, \{st.unique_tag_names} unique tags\n",
      )
    None => ()
  }
  match audit.value_profile {
    Some(vp) => {
      buf.write_string(
        "Value Tree   : \{vp.total_nodes} nodes (max depth \{vp.max_depth})\n",
      )
      buf.write_string(
        "Scalars      : i4=\{vp.int_count}, bool=\{vp.bool_count}, string=\{vp.string_count}(\{vp.total_string_chars} chars), double=\{vp.double_count}, dateTime=\{vp.datetime_count}, base64=\{vp.base64_count}(\{vp.total_base64_bytes} bytes)\n",
      )
      buf.write_string(
        "Composites   : array=\{vp.array_count}, struct=\{vp.struct_count}\n",
      )
    }
    None => ()
  }
  if audit.valid_xmlrpc {
    if audit.root_kind == "methodCall" {
      try {
        let call = @xmlrpc.decode_call(input)
        buf.write_string("Method Name  : \{call.method_name}\n")
        buf.write_string("Param Count  : \{call.params.length()}\n")
        buf.write_string("Fingerprint  : \{fingerprint_call(call)}\n")
      } catch {
        _ => ()
      }
    } else if audit.root_kind == "methodResponse" {
      try {
        let resp = @xmlrpc.decode_response(input)
        match resp {
          Success(_) => buf.write_string("Outcome      : Success\n")
          Fault(f) =>
            buf.write_string("Outcome      : Fault(\{f.code}: \{f.message})\n")
        }
        buf.write_string("Fingerprint  : \{fingerprint_response(resp)}\n")
      } catch {
        _ => ()
      }
    }
  }
  if audit.notes.length() > 0 {
    buf.write_string("Notes:\n")
    for note in audit.notes {
      buf.write_string("  - \{note}\n")
    }
  }
  buf.to_string()
}

///|
/// Compare two raw XML-RPC `<methodCall>` wire strings semantically and render
/// a unified human-readable diff report.
pub fn compare_call_wire(
  left_xml : String,
  right_xml : String,
) -> String raise @xmlrpc.XmlRpcError {
  let c1 = @xmlrpc.decode_call(left_xml)
  let c2 = @xmlrpc.decode_call(right_xml)
  let diff = diff_calls(c1, c2)
  let buf = StringBuilder()
  buf.write_string("Left  Fingerprint: \{fingerprint_call(c1)}\n")
  buf.write_string("Right Fingerprint: \{fingerprint_call(c2)}\n")
  buf.write_string(diff.format())
  buf.to_string()
}

///|
/// Compare two raw XML-RPC `<methodResponse>` wire strings semantically and render
/// a unified human-readable diff report.
pub fn compare_response_wire(
  left_xml : String,
  right_xml : String,
) -> String raise @xmlrpc.XmlRpcError {
  let r1 = @xmlrpc.decode_response(left_xml)
  let r2 = @xmlrpc.decode_response(right_xml)
  let diff = diff_responses(r1, r2)
  let buf = StringBuilder()
  buf.write_string("Left  Fingerprint: \{fingerprint_response(r1)}\n")
  buf.write_string("Right Fingerprint: \{fingerprint_response(r2)}\n")
  buf.write_string(diff.format())
  buf.to_string()
}
