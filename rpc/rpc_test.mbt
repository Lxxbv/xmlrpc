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
