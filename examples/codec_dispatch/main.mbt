///|
fn main {
  try {
    // 1. Register methods on a minimal XML-RPC Dispatcher
    let server = @rpc.Dispatcher::new()
    server.register("inventory.summarize", fn(params) {
      if params.length() != 1 {
        return @xmlrpc.MethodResponse::fault(
          @rpc.FAULT_INVALID_PARAMS,
          "expected 1 struct parameter",
        )
      }
      match params[0].as_struct() {
        Some(item) => {
          let name = item
            .get("name")
            .bind(fn(v) { v.as_string() })
            .unwrap_or("unknown")
          let qty = item.get("qty").bind(fn(v) { v.as_int() }).unwrap_or(0)
          let price = item
            .get("price")
            .bind(fn(v) { v.as_double() })
            .unwrap_or(0.0)
          let total = price * qty.to_double()
          let summary : Map[String, @xmlrpc.Value] = {
            "label": @xmlrpc.Value::string(name),
            "in_stock": @xmlrpc.Value::bool(qty > 0),
            "total_cost": @xmlrpc.Value::double(total),
          }
          @xmlrpc.MethodResponse::success(@xmlrpc.Value::struct_(summary))
        }
        None =>
          @xmlrpc.MethodResponse::fault(
            @rpc.FAULT_INVALID_PARAMS,
            "parameter must be a struct",
          )
      }
    })

    // 2. Encode a rich <methodCall> with scalars, DateTime, Base64, Array, Struct
    let dt = @xmlrpc.DateTime::new(2026, 12, 19, 18, 0, 0)
    let payload : Map[String, @xmlrpc.Value] = {
      "name": @xmlrpc.Value::string("MoonBit Widget <v1> & Co."),
      "qty": @xmlrpc.Value::int(3),
      "price": @xmlrpc.Value::double(12.5),
      "created_at": @xmlrpc.Value::datetime(dt),
      "tag_bytes": @xmlrpc.Value::base64(b"MB26"),
      "tags": @xmlrpc.Value::array([
        @xmlrpc.Value::string("rpc"),
        @xmlrpc.Value::string("xml"),
      ]),
    }
    let call = @xmlrpc.MethodCall::new("inventory.summarize", [
      @xmlrpc.Value::struct_(payload),
    ])
    let req_xml = @xmlrpc.encode_call(call)
    println("=== Encoded <methodCall> ===")
    println(req_xml)

    // 3. Dispatch the raw XML request and decode the response
    let resp_xml = server.handle_xml(req_xml)
    println("\n=== Dispatched <methodResponse> ===")
    println(resp_xml)

    let decoded = @xmlrpc.decode_response(resp_xml)
    match decoded {
      Success(Struct(m)) => {
        let label = m.get("label").bind(fn(v) { v.as_string() }).unwrap_or("")
        let in_stock = m
          .get("in_stock")
          .bind(fn(v) { v.as_bool() })
          .unwrap_or(false)
        let total = m
          .get("total_cost")
          .bind(fn(v) { v.as_double() })
          .unwrap_or(0.0)
        println("\n=== Decoded Result ===")
        println("label=\{label}, in_stock=\{in_stock}, total_cost=\{total}")
      }
      _ => println("Unexpected response")
    }
  } catch {
    e => println("Error: \{Debug::to_repr(e).to_string()}")
  }
}
