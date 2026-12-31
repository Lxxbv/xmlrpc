///|
/// Generate Markdown API reference documentation (including sample XML-RPC
/// request and response payloads) from a `ServiceSchema`.
pub fn generate_markdown_doc(schema : ServiceSchema) -> String {
  let buf = StringBuilder()
  buf.write_string("# \{schema.service_name} (v\{schema.version})\n\n")
  if schema.description.length() > 0 {
    buf.write_string("\{schema.description}\n\n")
  }
  buf.write_string("## Methods (\{schema.methods.length()})\n\n")
  buf.write_string("| Method | Parameters | Returns | Description |\n")
  buf.write_string("|---|---|---|---|\n")
  for m in schema.methods {
    let p_buf = StringBuilder()
    for i = 0; i < m.params.length(); i = i + 1 {
      if i > 0 {
        p_buf.write_string(", ")
      }
      p_buf.write_string(
        "`\{m.params[i].name}: \{m.params[i].param_type.describe()}`",
      )
    }
    let p_str = if m.params.length() == 0 {
      "_none_"
    } else {
      p_buf.to_string()
    }
    buf.write_string(
      "| `\{m.name}` | \{p_str} | `\{m.returns.describe()}` | \{m.description} |\n",
    )
  }
  buf.write_string("\n")
  for m in schema.methods {
    buf.write_string("---\n\n### `\{m.name}`\n\n")
    if m.description.length() > 0 {
      buf.write_string("\{m.description}\n\n")
    }
    if m.params.length() > 0 {
      buf.write_string("**Parameters**\n\n")
      for i = 0; i < m.params.length(); i = i + 1 {
        let p = m.params[i]
        buf.write_string(
          "- `params[\{i}]` **\{p.name}** (`\{p.param_type.describe()}`)",
        )
        if p.description.length() > 0 {
          buf.write_string(" — \{p.description}")
        }
        buf.write_char('\n')
      }
      buf.write_char('\n')
    }
    buf.write_string("**Returns**: `\{m.returns.describe()}`\n\n")
    if m.fault_codes.length() > 0 {
      buf.write_string("**Fault Codes**\n\n")
      for fc in m.fault_codes {
        buf.write_string("- `\{fc.0}`: \{fc.1}\n")
      }
      buf.write_char('\n')
    }
    // Synthesize sample XML-RPC call and response
    let sample_params : Array[@xmlrpc.Value] = []
    for p in m.params {
      sample_params.push(p.param_type.sample_value())
    }
    let call_xml = @xmlrpc.encode_call_pretty(
      @xmlrpc.MethodCall::new(m.name, sample_params),
    ) catch {
      _ => ""
    }
    let resp_xml = @xmlrpc.encode_response_pretty(
      @xmlrpc.MethodResponse::success(m.returns.sample_value()),
    ) catch {
      _ => ""
    }
    if call_xml.length() > 0 {
      buf.write_string("**Example Request**\n\n```xml\n\{call_xml}\n```\n\n")
    }
    if resp_xml.length() > 0 {
      buf.write_string("**Example Response**\n\n```xml\n\{resp_xml}\n```\n\n")
    }
  }
  buf.to_string()
}

///|
/// Render a compact plain-text interface summary (IDL-like) for quick CLI display.
pub fn generate_idl_summary(schema : ServiceSchema) -> String {
  let buf = StringBuilder()
  buf.write_string(
    "service \{schema.service_name} version \"\{schema.version}\" {\n",
  )
  for m in schema.methods {
    buf.write_string("  method \{m.name}(")
    for i = 0; i < m.params.length(); i = i + 1 {
      if i > 0 {
        buf.write_string(", ")
      }
      buf.write_string(
        "\{m.params[i].name}: \{m.params[i].param_type.describe()}",
      )
    }
    buf.write_string(") -> \{m.returns.describe()};\n")
  }
  buf.write_string("}\n")
  buf.to_string()
}
