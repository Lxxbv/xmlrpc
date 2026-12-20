///|
fn main {
  try {
    let dt = @xmlrpc.DateTime::new(2026, 12, 20, 20, 30, 0)
    let sample : Map[String, @xmlrpc.Value] = {
      "int_min": @xmlrpc.Value::int(-2147483648),
      "int_max": @xmlrpc.Value::int(2147483647),
      "flag": @xmlrpc.Value::bool(true),
      "ratio": @xmlrpc.Value::double(-12.214),
      "when": @xmlrpc.Value::datetime(dt),
      "bytes": @xmlrpc.Value::base64(b"XML-RPC"),
      "note": @xmlrpc.Value::string("MoonBit <xml> & 中文"),
    }
    let call = @xmlrpc.MethodCall::new("interop.verify", [
      @xmlrpc.Value::struct_(sample),
    ])
    println("=== Pretty <methodCall> Vector ===")
    println(@xmlrpc.encode_call_pretty(call))

    let ok = @xmlrpc.MethodResponse::success(@xmlrpc.Value::string("OK"))
    println("\n=== Pretty Success <methodResponse> Vector ===")
    println(@xmlrpc.encode_response_pretty(ok))

    let fault = @xmlrpc.MethodResponse::fault(404, "Resource <missing> & gone")
    println("\n=== Pretty Fault <methodResponse> Vector ===")
    println(@xmlrpc.encode_response_pretty(fault))
  } catch {
    e => println("Error: \{Debug::to_repr(e).to_string()}")
  }
}
