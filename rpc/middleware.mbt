///|
/// Per-method invocation counters collected by `MetricsCollector`.
#derive(Debug, Eq)
pub struct MethodMetrics {
  mut total_calls : Int32
  mut success_count : Int32
  mut fault_count : Int32
}

///|
pub fn MethodMetrics::new() -> MethodMetrics {
  { total_calls: 0, success_count: 0, fault_count: 0, }
}

///|
/// Aggregate call metrics across all methods handled by a `MiddlewarePipeline`.
pub struct MetricsCollector {
  mut total_calls : Int32
  mut total_success : Int32
  mut total_faults : Int32
  per_method : Map[String, MethodMetrics]
}

///|
pub fn MetricsCollector::new() -> MetricsCollector {
  { total_calls: 0, total_success: 0, total_faults: 0, per_method: Map([]), }
}

///|
pub fn MetricsCollector::record(
  self : MetricsCollector,
  method_name : String,
  resp : @xmlrpc.MethodResponse,
) -> Unit {
  self.total_calls += 1
  let entry = match self.per_method.get(method_name) {
    Some(m) => m
    None => {
      let m = MethodMetrics::new()
      self.per_method.set(method_name, m)
      m
    }
  }
  entry.total_calls += 1
  match resp {
    Success(_) => {
      self.total_success += 1
      entry.success_count += 1
    }
    Fault(_) => {
      self.total_faults += 1
      entry.fault_count += 1
    }
  }
}

///|
pub fn MetricsCollector::for_method(
  self : MetricsCollector,
  method_name : String,
) -> MethodMetrics? {
  self.per_method.get(method_name)
}

///|
/// Structured trace record emitted for each dispatched XML-RPC call.
#derive(Debug, Eq)
pub struct CallTrace {
  method_name : String
  param_count : Int32
  succeeded : Bool
  fault_code : Int32?
}

///|
/// Middleware function wrapping the next call dispatcher in an onion pipeline.
pub struct Middleware {
  name : String
  apply : (@xmlrpc.MethodCall, (@xmlrpc.MethodCall) -> @xmlrpc.MethodResponse) -> @xmlrpc.MethodResponse
}

///|
pub fn Middleware::new(
  name : String,
  apply : (@xmlrpc.MethodCall, (@xmlrpc.MethodCall) -> @xmlrpc.MethodResponse) -> @xmlrpc.MethodResponse,
) -> Middleware {
  { name, apply, }
}

///|
/// Built-in middleware that enforces a maximum parameter count per call.
pub fn max_params_middleware(max_params : Int32) -> Middleware {
  Middleware::new("max_params", fn(call, next) {
    if call.params.length() > max_params {
      @xmlrpc.MethodResponse::fault(
        FAULT_INVALID_PARAMS,
        "too many parameters: got \{call.params.length()}, max allowed is \{max_params}",
      )
    } else {
      next(call)
    }
  })
}

///|
/// Built-in middleware that restricts callable methods to an explicit allowlist.
pub fn allowlist_middleware(allowed : Array[String]) -> Middleware {
  let set : Map[String, Bool] = Map([])
  for name in allowed {
    set.set(name, true)
  }
  Middleware::new("allowlist", fn(call, next) {
    if !set.contains(call.method_name) {
      @xmlrpc.MethodResponse::fault(
        FAULT_METHOD_NOT_FOUND,
        "Method '\{call.method_name}' is not permitted by allowlist",
      )
    } else {
      next(call)
    }
  })
}

///|
/// Built-in middleware that denies specific methods (e.g. deprecated/admin endpoints).
pub fn denylist_middleware(denied : Array[String]) -> Middleware {
  let set : Map[String, Bool] = Map([])
  for name in denied {
    set.set(name, true)
  }
  Middleware::new("denylist", fn(call, next) {
    if set.contains(call.method_name) {
      @xmlrpc.MethodResponse::fault(
        FAULT_METHOD_NOT_FOUND,
        "Method '\{call.method_name}' is blocked by denylist",
      )
    } else {
      next(call)
    }
  })
}

///|
/// Built-in middleware that records per-method call metrics into a `MetricsCollector`.
pub fn metrics_middleware(collector : MetricsCollector) -> Middleware {
  Middleware::new("metrics", fn(call, next) {
    let resp = next(call)
    collector.record(call.method_name, resp)
    resp
  })
}

///|
/// Built-in middleware that appends a `CallTrace` record for every call.
pub fn trace_middleware(traces : Array[CallTrace]) -> Middleware {
  Middleware::new("trace", fn(call, next) {
    let resp = next(call)
    let (succeeded, fault_code) = match resp {
      Success(_) => (true, None)
      Fault(f) => (false, Some(f.code))
    }
    traces.push({
      method_name: call.method_name,
      param_count: call.params.length(),
      succeeded,
      fault_code,
    })
    resp
  })
}

///|
/// Composable middleware pipeline wrapping a `Dispatcher`.
pub struct MiddlewarePipeline {
  dispatcher : Dispatcher
  middlewares : Array[Middleware]
}

///|
pub fn MiddlewarePipeline::new(dispatcher : Dispatcher) -> MiddlewarePipeline {
  { dispatcher, middlewares: [], }
}

///|
/// Append a middleware layer (executed in registration order from outer to inner).
pub fn MiddlewarePipeline::use_layer(
  self : MiddlewarePipeline,
  mw : Middleware,
) -> Unit {
  self.middlewares.push(mw)
}

///|
/// Dispatch a decoded `MethodCall` through all configured middleware layers.
pub fn MiddlewarePipeline::dispatch_call(
  self : MiddlewarePipeline,
  call : @xmlrpc.MethodCall,
) -> @xmlrpc.MethodResponse {
  let mut chain : (@xmlrpc.MethodCall) -> @xmlrpc.MethodResponse = fn(c) {
    self.dispatcher.dispatch_call(c)
  }
  for i = self.middlewares.length() - 1; i >= 0; i = i - 1 {
    let mw = self.middlewares[i]
    let next = chain
    chain = fn(c) { (mw.apply)(c, next) }
  }
  chain(call)
}

///|
/// Handle a raw XML-RPC `<methodCall>` string through the full middleware pipeline.
pub fn MiddlewarePipeline::handle_xml(
  self : MiddlewarePipeline,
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
