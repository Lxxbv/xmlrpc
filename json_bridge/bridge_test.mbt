///|
test "lossless TaggedLossless XML-RPC <-> JSON round-trip for all types" {
  let dt = @xmlrpc.DateTime::new(2026, 12, 31, 19, 30, 0)
  let orig = @xmlrpc.MethodCall::new("bridge.echo", [
    @xmlrpc.Value::struct_({
      "n": @xmlrpc.Value::int(42),
      "f": @xmlrpc.Value::double(3.0), // exact integer double stays Double via $type
      "b": @xmlrpc.Value::bool(true),
      "s": @xmlrpc.Value::string("hello \"中文\" 😀\nline2"),
      "dt": @xmlrpc.Value::datetime(dt),
      "bin": @xmlrpc.Value::base64(b"\x00\xFFAB"),
      "arr": @xmlrpc.Value::array([@xmlrpc.Value::int(-1)]),
    }),
  ])
  let j = @json_bridge.call_to_json(orig, mode=@json_bridge.TaggedLossless)
  let text = j.to_pretty_json()
  let reparsed = @json_bridge.parse_json(text)
  let restored = @json_bridge.json_to_call(reparsed)
  assert_eq(restored, orig)
}

///|
test "JSON gateway dispatches JSON requests through XML-RPC Dispatcher" {
  let server = @rpc.Dispatcher::new()
  server.register_value("math.mul", fn(params) {
    match (@rpc.expect_int(params, 0), @rpc.expect_int(params, 1)) {
      (Ok(a), Ok(b)) => Ok(@xmlrpc.Value::int(a * b))
      (Err(f), _) => Err(f)
      (_, Err(f)) => Err(f)
    }
  })
  let gw = @json_bridge.JsonGateway::new(server, mode=@json_bridge.Natural)
  let out = gw.handle_json("{\"method\":\"math.mul\",\"params\":[6,7]}")
  assert_eq(out, "{\"result\":42}")

  // JSON null rejected cleanly as a fault
  let err_out = gw.handle_json("{\"method\":\"math.mul\",\"params\":[null,7]}")
  assert_true(err_out.contains("\"fault\""))
}
