///|
fn python_sample_literal(v : @xmlrpc.Value) -> String {
  match v {
    Int(i) => i.to_string()
    Bool(b) => if b { "True" } else { "False" }
    String(s) => {
      let buf = StringBuilder()
      buf.write_char('"')
      for c in s {
        match c {
          '"' => buf.write_string("\\\"")
          '\\' => buf.write_string("\\\\")
          '\n' => buf.write_string("\\n")
          '\r' => buf.write_string("\\r")
          '\t' => buf.write_string("\\t")
          _ => buf.write_char(c)
        }
      }
      buf.write_char('"')
      buf.to_string()
    }
    Double(d) => d.to_string()
    DateTime(dt) => "xmlrpc.client.DateTime(\"\{dt.to_iso8601()}\")"
    Base64(bs) =>
      "xmlrpc.client.Binary(base64.b64decode(\"\{@xmlrpc.base64_encode(bs)}\"))"
    Array(items) => {
      let buf = StringBuilder()
      buf.write_char('[')
      for i = 0; i < items.length(); i = i + 1 {
        if i > 0 {
          buf.write_string(", ")
        }
        buf.write_string(python_sample_literal(items[i]))
      }
      buf.write_char(']')
      buf.to_string()
    }
    Struct(map) => {
      let keys : Array[String] = []
      map.each(fn(k, _) { keys.push(k) })
      keys.sort()
      let buf = StringBuilder()
      buf.write_char('{')
      for i = 0; i < keys.length(); i = i + 1 {
        if i > 0 {
          buf.write_string(", ")
        }
        let k = keys[i]
        buf.write_string("\{python_sample_literal(@xmlrpc.Value::string(k))}: ")
        buf.write_string(python_sample_literal(map.get(k).unwrap()))
      }
      buf.write_char('}')
      buf.to_string()
    }
  }
}

///|
/// Generate a runnable Python 3 `xmlrpc.client.ServerProxy` smoke-test script
/// from a `ServiceSchema` for cross-language verification.
pub fn generate_python_client_script(
  schema : @schema.ServiceSchema,
  endpoint_url~ : String = "http://127.0.0.1:8000/RPC2",
) -> String {
  let buf = StringBuilder()
  buf.write_string(
    "# Auto-generated Python 3 XML-RPC client for \{schema.service_name} v\{schema.version}\n",
  )
  buf.write_string("import base64\nimport xmlrpc.client\n\n")
  buf.write_string("ENDPOINT = \"\{endpoint_url}\"\n\n")
  buf.write_string("def run_smoke_calls(endpoint: str = ENDPOINT) -> None:\n")
  buf.write_string("    proxy = xmlrpc.client.ServerProxy(endpoint)\n")
  for m in schema.methods {
    let args_buf = StringBuilder()
    for i = 0; i < m.params.length(); i = i + 1 {
      if i > 0 {
        args_buf.write_string(", ")
      }
      args_buf.write_string(
        python_sample_literal(m.params[i].param_type.sample_value()),
      )
    }
    buf.write_string("    # \{m.name} -> \{m.returns.describe()}\n")
    buf.write_string(
      "    print(\"\{m.name} =>\", getattr(proxy, \"\{m.name}\")(\{args_buf.to_string()}))\n",
    )
  }
  buf.write_string("\nif __name__ == \"__main__\":\n    run_smoke_calls()\n")
  buf.to_string()
}

///|
/// Generate a Python 3 `xmlrpc.server.SimpleXMLRPCServer` mock server script
/// returning schema-conformant sample responses for each method.
pub fn generate_python_mock_server(
  schema : @schema.ServiceSchema,
  host~ : String = "127.0.0.1",
  port~ : Int32 = 8000,
) -> String {
  let buf = StringBuilder()
  buf.write_string(
    "# Auto-generated Python 3 mock XML-RPC server for \{schema.service_name} v\{schema.version}\n",
  )
  buf.write_string(
    "import base64\nimport xmlrpc.client\nfrom xmlrpc.server import SimpleXMLRPCServer\n\n",
  )
  buf.write_string("def main() -> None:\n")
  buf.write_string("    server = SimpleXMLRPCServer((\"\{host}\", \{port}))\n")
  for m in schema.methods {
    let fn_name = "handle_" + sanitize_ident(m.name)
    let ret_lit = python_sample_literal(m.returns.sample_value())
    buf.write_string("    def \{fn_name}(*args):\n")
    buf.write_string("        return \{ret_lit}\n")
    buf.write_string(
      "    server.register_function(\{fn_name}, \"\{m.name}\")\n",
    )
  }
  buf.write_string(
    "    print(\"Serving \{schema.service_name} on http://\{host}:\{port}/RPC2\")\n",
  )
  buf.write_string("    server.serve_forever()\n\n")
  buf.write_string("if __name__ == \"__main__\":\n    main()\n")
  buf.to_string()
}
