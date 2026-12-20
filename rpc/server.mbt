///|
pub const FAULT_PARSE_ERROR : Int32 = -32700

///|
pub const FAULT_INVALID_REQUEST : Int32 = -32600

///|
pub const FAULT_METHOD_NOT_FOUND : Int32 = -32601

///|
pub const FAULT_INVALID_PARAMS : Int32 = -32602

///|
pub const FAULT_INTERNAL_ERROR : Int32 = -32603

///|
/// Minimal XML-RPC server method registry and request dispatcher.
pub struct Dispatcher {
  handlers : Map[String, (Array[@xmlrpc.Value]) -> @xmlrpc.MethodResponse]
}

///|
/// Create an empty XML-RPC method dispatcher.
pub fn Dispatcher::new() -> Dispatcher {
  { handlers: Map([]), }
}

///|
/// Register a handler for `method_name` (validates `method_name` per XML-RPC spec).
pub fn Dispatcher::register(
  self : Dispatcher,
  method_name : String,
  handler : (Array[@xmlrpc.Value]) -> @xmlrpc.MethodResponse,
) -> Unit raise @xmlrpc.XmlRpcError {
  @xmlrpc.validate_method_name(method_name)
  self.handlers.set(method_name, handler)
}

///|
/// Check whether a method name is registered.
pub fn Dispatcher::has_method(self : Dispatcher, method_name : String) -> Bool {
  self.handlers.contains(method_name)
}

///|
/// Dispatch a decoded `MethodCall` to its registered handler.
/// Returns a standard fault (`-32601`) if the method is not registered.
pub fn Dispatcher::dispatch_call(
  self : Dispatcher,
  call : @xmlrpc.MethodCall,
) -> @xmlrpc.MethodResponse {
  match self.handlers.get(call.method_name) {
    Some(handler) => handler(call.params)
    None =>
      @xmlrpc.MethodResponse::fault(
        FAULT_METHOD_NOT_FOUND,
        "Method not found: \{call.method_name}",
      )
  }
}

///|
/// Handle a raw XML-RPC `<methodCall>` string and return a `<methodResponse>` string.
/// Malformed or invalid requests are converted into standard XML-RPC `<fault>` responses.
pub fn Dispatcher::handle_xml(
  self : Dispatcher,
  request_xml : String,
) -> String {
  let resp : @xmlrpc.MethodResponse = try {
    let call = @xmlrpc.decode_call(request_xml)
    self.dispatch_call(call)
  } catch {
    @xmlrpc.XmlParseError(msg) =>
      @xmlrpc.MethodResponse::fault(FAULT_PARSE_ERROR, "Parse error: \{msg}")
    e =>
      @xmlrpc.MethodResponse::fault(
        FAULT_INVALID_REQUEST,
        "Invalid request: \{Debug::to_repr(e).to_string()}",
      )
  }
  @xmlrpc.encode_response(resp) catch {
    e =>
      // Fallback fault guaranteed to encode cleanly
      @xmlrpc.encode_response(
        @xmlrpc.MethodResponse::fault(
          FAULT_INTERNAL_ERROR,
          "Internal encoding error: \{Debug::to_repr(e).to_string()}",
        ),
      ) catch {
        _ =>
          "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<methodResponse><fault><value><struct><member><name>faultCode</name><value><i4>-32603</i4></value></member><member><name>faultString</name><value><string>Internal error</string></value></member></struct></value></fault></methodResponse>"
      }
  }
}

///|
/// Convenience registration helper for handlers returning `Result[Value, Fault]`.
pub fn Dispatcher::register_value(
  self : Dispatcher,
  method_name : String,
  handler : (Array[@xmlrpc.Value]) -> Result[@xmlrpc.Value, @xmlrpc.Fault],
) -> Unit raise @xmlrpc.XmlRpcError {
  self.register(method_name, fn(params) {
    match handler(params) {
      Ok(v) => @xmlrpc.MethodResponse::success(v)
      Err(f) => @xmlrpc.MethodResponse::fault(f.code, f.message)
    }
  })
}

///|
/// Unregister a previously registered method. Returns true if it existed.
pub fn Dispatcher::unregister(self : Dispatcher, method_name : String) -> Bool {
  if self.handlers.contains(method_name) {
    self.handlers.remove(method_name)
    true
  } else {
    false
  }
}

///|
/// Return the number of registered methods on this dispatcher.
pub fn Dispatcher::method_count(self : Dispatcher) -> Int32 {
  self.handlers.length()
}

///|
/// Return a sorted list of locally registered method names.
pub fn Dispatcher::registered_methods(self : Dispatcher) -> Array[String] {
  let names : Array[String] = []
  self.handlers.each(fn(k, _) { names.push(k) })
  names.sort()
  names
}
