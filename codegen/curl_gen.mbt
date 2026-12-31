///|
fn shell_single_quote(s : String) -> String {
  let buf = StringBuilder()
  buf.write_char('\'')
  for c in s {
    if c == '\'' {
      buf.write_string("'\"'\"'")
    } else {
      buf.write_char(c)
    }
  }
  buf.write_char('\'')
  buf.to_string()
}

///|
/// Generate a copy-pasteable `curl` command sending a spec-compliant XML-RPC
/// HTTP/1.1 POST request (`Content-Type: text/xml`, `User-Agent`).
pub fn generate_curl_command(
  call : @xmlrpc.MethodCall,
  endpoint_url~ : String = "http://127.0.0.1:8000/RPC2",
  user_agent~ : String = "Lxxbv-xmlrpc/0.2.0",
) -> String raise @xmlrpc.XmlRpcError {
  let body = @xmlrpc.encode_call(call)
  "curl -i -X POST \{shell_single_quote(endpoint_url)} \\\n" +
  "  -H 'Content-Type: text/xml' \\\n" +
  "  -H \{shell_single_quote("User-Agent: " + user_agent)} \\\n" +
  "  --data-binary \{shell_single_quote(body)}"
}

///|
/// Generate raw HTTP/1.1 wire bytes for a `MethodCall` targeted at an `EndpointUrl`.
pub fn generate_http_wire_call(
  call : @xmlrpc.MethodCall,
  url : @http.EndpointUrl,
  user_agent~ : String = "Lxxbv-xmlrpc/0.2.0",
) -> Bytes raise @xmlrpc.XmlRpcError {
  let body = @xmlrpc.encode_call(call)
  let req = @http.HttpRequest::new(
    url.request_target(),
    url.host_header(),
    body,
    user_agent~,
  )
  @http.encode_http_request(req)
}

///|
/// Generate a collection of `curl` commands for every method in a `ServiceSchema`.
pub fn generate_schema_curl_cheatsheet(
  schema : @schema.ServiceSchema,
  endpoint_url~ : String = "http://127.0.0.1:8000/RPC2",
) -> String {
  let buf = StringBuilder()
  buf.write_string(
    "# curl Cheatsheet for \{schema.service_name} v\{schema.version}\n\n",
  )
  for m in schema.methods {
    let params : Array[@xmlrpc.Value] = []
    for p in m.params {
      params.push(p.param_type.sample_value())
    }
    let cmd = generate_curl_command(
      @xmlrpc.MethodCall::new(m.name, params),
      endpoint_url~,
    ) catch {
      _ => ""
    }
    if cmd.length() > 0 {
      buf.write_string("## `\{m.name}`\n\n```bash\n\{cmd}\n```\n\n")
    }
  }
  buf.to_string()
}
