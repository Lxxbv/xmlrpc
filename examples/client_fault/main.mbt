///|
fn main {
  try {
    let server = @rpc.Dispatcher::new()
    server.register("math.div", fn(params) {
      if params.length() != 2 {
        return @xmlrpc.MethodResponse::fault(
          @rpc.FAULT_INVALID_PARAMS,
          "math.div requires 2 integer arguments",
        )
      }
      match (params[0].as_int(), params[1].as_int()) {
        (Some(a), Some(b)) =>
          if b == 0 {
            @xmlrpc.MethodResponse::fault(100, "Division by zero")
          } else {
            @xmlrpc.MethodResponse::success(@xmlrpc.Value::int(a / b))
          }
        _ =>
          @xmlrpc.MethodResponse::fault(
            @rpc.FAULT_INVALID_PARAMS,
            "arguments must be integers",
          )
      }
    })

    // Wire a Client to the Dispatcher through the HTTP/1.1 framing layer
    let client = @rpc.Client::new(fn(req_xml) {
      let http_req = @http.HttpRequest::new("/RPC2", "127.0.0.1:8000", req_xml)
      let req_wire = @http.encode_http_request(http_req)
      let resp_wire = @http.handle_http_request(server, req_wire)
      try {
        let http_resp = @http.decode_http_response(resp_wire)
        Ok(http_resp.body)
      } catch {
        e => Err(Debug::to_repr(e).to_string())
      }
    })

    // 1. Successful RPC over HTTP framing
    let quotient = client.call("math.div", [
      @xmlrpc.Value::int(84),
      @xmlrpc.Value::int(2),
    ])
    println("math.div(84, 2) => \{quotient.as_int().unwrap()}")

    // 2. Application-level <fault> (division by zero)
    try {
      let _ = client.call("math.div", [
        @xmlrpc.Value::int(10),
        @xmlrpc.Value::int(0),
      ])
    } catch {
      @rpc.RemoteFault(f) =>
        println("Caught RemoteFault: code=\{f.code}, message=\"\{f.message}\"")
      e => println("Unexpected error: \{Debug::to_repr(e).to_string()}")
    }

    // 3. Unknown method <fault>
    try {
      let _ = client.call("math.pow", [
        @xmlrpc.Value::int(2),
        @xmlrpc.Value::int(8),
      ])
    } catch {
      @rpc.RemoteFault(f) =>
        println("Caught RemoteFault: code=\{f.code}, message=\"\{f.message}\"")
      e => println("Unexpected error: \{Debug::to_repr(e).to_string()}")
    }
  } catch {
    e => println("Setup error: \{Debug::to_repr(e).to_string()}")
  }
}
