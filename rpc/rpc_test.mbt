///|
test "dispatcher and client end-to-end success and fault" {
  let server = @rpc.Dispatcher::new()
  server.register("math.add", fn(params) {
    if params.length() != 2 {
      return @xmlrpc.MethodResponse::fault(
        @rpc.FAULT_INVALID_PARAMS,
        "math.add expects exactly 2 integer arguments",
      )
    }
    match (params[0].as_int(), params[1].as_int()) {
      (Some(a), Some(b)) =>
        @xmlrpc.MethodResponse::success(@xmlrpc.Value::int(a + b))
      _ =>
        @xmlrpc.MethodResponse::fault(
          @rpc.FAULT_INVALID_PARAMS,
          "arguments must be integers",
        )
    }
  })

  let client = @rpc.Client::new(fn(req_xml) { Ok(server.handle_xml(req_xml)) })

  // Normal call
  let sum = client.call("math.add", [
    @xmlrpc.Value::int(19),
    @xmlrpc.Value::int(23),
  ])
  assert_eq(sum, @xmlrpc.Value::int(42))

  // Application fault: wrong param count
  let bad_params_err = try {
    let _ = client.call("math.add", [@xmlrpc.Value::int(1)])
    None
  } catch {
    e => Some(e)
  }
  assert_eq(
    bad_params_err,
    Some(
      @rpc.RemoteFault(
        @xmlrpc.Fault::new(
          @rpc.FAULT_INVALID_PARAMS,
          "math.add expects exactly 2 integer arguments",
        ),
      ),
    ),
  )

  // Method not found fault
  let missing_err = try {
    let _ = client.call("math.sub", [])
    None
  } catch {
    e => Some(e)
  }
  assert_eq(
    missing_err,
    Some(
      @rpc.RemoteFault(
        @xmlrpc.Fault::new(
          @rpc.FAULT_METHOD_NOT_FOUND,
          "Method not found: math.sub",
        ),
      ),
    ),
  )
}

///|
test "dispatcher converts malformed xml into parse error fault" {
  let server = @rpc.Dispatcher::new()
  let resp_xml = server.handle_xml("<methodCall><methodName>broken")
  let resp = @xmlrpc.decode_response(resp_xml)
  match resp {
    Fault(f) => assert_eq(f.code, @rpc.FAULT_PARSE_ERROR)
    Success(_) => assert_true(false)
  }
}

///|
test "dispatcher register_value, unregister, and registry queries" {
  let server = @rpc.Dispatcher::new()
  server.register_value("kv.ping", fn(_) { Ok(@xmlrpc.Value::string("pong")) })
  server.register_value("kv.fail", fn(_) {
    Err(@xmlrpc.Fault::new(503, "unavailable"))
  })
  assert_eq(server.method_count(), 2)
  assert_true(server.has_method("kv.ping"))
  assert_eq(server.registered_methods().length(), 2)

  let client = @rpc.Client::new(fn(req) { Ok(server.handle_xml(req)) })
  assert_eq(client.call("kv.ping", []), @xmlrpc.Value::string("pong"))

  let fail_res = try {
    let _ = client.call("kv.fail", [])
    None
  } catch {
    e => Some(e)
  }
  assert_eq(
    fail_res,
    Some(@rpc.RemoteFault(@xmlrpc.Fault::new(503, "unavailable"))),
  )

  assert_true(server.unregister("kv.ping"))
  assert_true(!server.unregister("kv.ping"))
  assert_eq(server.method_count(), 1)
}

///|
test "typed parameter extraction helpers" {
  let dt = @xmlrpc.DateTime::new(2026, 12, 20, 20, 40, 0)
  let params = [
    @xmlrpc.Value::int(7),
    @xmlrpc.Value::bool(true),
    @xmlrpc.Value::string("hi"),
    @xmlrpc.Value::double(2.5),
    @xmlrpc.Value::datetime(dt),
    @xmlrpc.Value::base64(b"xy"),
    @xmlrpc.Value::array([]),
    @xmlrpc.Value::struct_(Map([])),
  ]
  assert_eq(@rpc.expect_arity(params, 8), Ok(()))
  assert_eq(@rpc.expect_int(params, 0), Ok(7))
  assert_eq(@rpc.expect_bool(params, 1), Ok(true))
  assert_eq(@rpc.expect_string(params, 2), Ok("hi"))
  assert_eq(@rpc.expect_double(params, 3), Ok(2.5))
  assert_eq(@rpc.expect_datetime(params, 4), Ok(dt))
  assert_eq(@rpc.expect_base64(params, 5), Ok(b"xy"))
  assert_eq(@rpc.expect_array(params, 6), Ok([]))
  assert_eq(@rpc.expect_struct(params, 7), Ok(Map([])))

  // Mismatch cases produce FAULT_INVALID_PARAMS (-32602)
  assert_true(@rpc.expect_arity(params, 2) is Err(_))
  assert_true(@rpc.expect_int(params, 2) is Err(_))
  assert_true(@rpc.expect_string(params, 0) is Err(_))
  assert_true(@rpc.expect_int(params, 99) is Err(_))
}
