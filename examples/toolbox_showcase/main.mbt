///|
fn main {
  try {
    // 1. Parse Service IDL into a typed ServiceSchema
    let idl =
      #|service Billing version "2.0.0" {
      #|  method billing.quote(qty: i4, unit_price: double) -> double;
      #|}
    let svc = @schema.parse_idl(idl)
    println("=== 1. Parsed IDL ===")
    println(@schema.generate_idl_summary(svc))

    // 2. Register handler and expose it through JsonGateway
    let server = @rpc.Dispatcher::new()
    server.register_value("billing.quote", fn(params) {
      match (@rpc.expect_int(params, 0), @rpc.expect_double(params, 1)) {
        (Ok(q), Ok(p)) => Ok(@xmlrpc.Value::double(q.to_double() * p))
        (Err(f), _) => Err(f)
        (_, Err(f)) => Err(f)
      }
    })
    let gw = @json_bridge.JsonGateway::new(server, mode=@json_bridge.Natural)
    let json_resp = gw.handle_json(
      "{\"method\":\"billing.quote\",\"params\":[4, 19.5]}",
    )
    println("=== 2. JSON <-> XML-RPC Gateway ===")
    println("JSON Response: \{json_resp}\n")

    // 3. Wire inspection & semantic fingerprint
    let call_xml = @xmlrpc.encode_call(
      @xmlrpc.MethodCall::new("billing.quote", [
        @xmlrpc.Value::int(4),
        @xmlrpc.Value::double(19.5),
      ]),
    )
    println("=== 3. Wire Inspection ===")
    println(@inspect.format_wire_report(call_xml))

    // 4. Built-in 50-vector XML-RPC 1999 & XML 1.0 conformance self-check
    let conf = @conformance.run_full_conformance()
    println("=== 4. Built-in Conformance Suite ===")
    println(conf.format_summary())

    // 5. Generate Python interop snippet from the schema
    let py = @codegen.generate_python_client_script(svc)
    println("=== 5. Generated Python Interop Snippet (first line) ===")
    println("Generated \{py.length()} chars of Python 3 xmlrpc.client code.")
  } catch {
    e => println("Error: \{Debug::to_repr(e).to_string()}")
  }
}
