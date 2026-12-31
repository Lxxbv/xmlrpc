///|
/// Conversion mode between XML-RPC `Value` and JSON `JsonValue`.
#derive(Debug, Eq)
pub(all) enum BridgeMode {
  /// Preserves exact XML-RPC types (`i4` vs `double`, `dateTime.iso8601`, `base64`)
  /// using `$type` wrapper objects for lossless round-tripping.
  TaggedLossless
  /// Maps values to idiomatic JSON primitives/objects/arrays for REST gateways.
  Natural
}

///|
/// Convert an XML-RPC `Value` into a `JsonValue`.
pub fn value_to_json(
  val : @xmlrpc.Value,
  mode~ : BridgeMode = TaggedLossless,
) -> JsonValue {
  match val {
    Int(i) => JNumber(i.to_double(), true)
    Bool(b) => JBool(b)
    String(s) => JString(s)
    Double(d) =>
      match mode {
        TaggedLossless =>
          JObject({ "$type": JString("double"), "value": JNumber(d, false) })
        Natural => JNumber(d, false)
      }
    DateTime(dt) =>
      match mode {
        TaggedLossless =>
          JObject({
            "$type": JString("dateTime.iso8601"),
            "value": JString(dt.to_iso8601()),
          })
        Natural => JString(dt.to_extended_iso8601())
      }
    Base64(bs) =>
      match mode {
        TaggedLossless =>
          JObject({
            "$type": JString("base64"),
            "value": JString(@xmlrpc.base64_encode(bs)),
          })
        Natural => JString(@xmlrpc.base64_encode(bs))
      }
    Array(items) => {
      let arr : Array[JsonValue] = []
      for item in items {
        arr.push(value_to_json(item, mode~))
      }
      JArray(arr)
    }
    Struct(map) => {
      let obj : Map[String, JsonValue] = Map([])
      map.each(fn(k, v) { obj.set(k, value_to_json(v, mode~)) })
      JObject(obj)
    }
  }
}

///|
/// Convert a `JsonValue` into an XML-RPC `Value`.
/// Recognizes `$type` tagged wrappers (`i4`, `double`, `dateTime.iso8601`, `base64`)
/// and rejects `null` because core XML-RPC 1.0 has no nil type.
pub fn json_to_value(j : JsonValue) -> @xmlrpc.Value raise BridgeError {
  match j {
    JNull =>
      raise ConversionError(
        "JSON null cannot be mapped to core XML-RPC 1.0 value",
      )
    JBool(b) => @xmlrpc.Value::bool(b)
    JString(s) => @xmlrpc.Value::string(s)
    JNumber(d, is_int) =>
      if is_int && d >= -2147483648.0 && d <= 2147483647.0 {
        @xmlrpc.Value::int(d.to_int())
      } else {
        @xmlrpc.Value::double(d)
      }
    JArray(items) => {
      let out : Array[@xmlrpc.Value] = []
      for item in items {
        out.push(json_to_value(item))
      }
      @xmlrpc.Value::array(out)
    }
    JObject(map) => {
      if map.length() == 2 && map.contains("$type") && map.contains("value") {
        match (map.get("$type"), map.get("value")) {
          (Some(JString("i4")), Some(JNumber(d, _))) => {
            if d < -2147483648.0 || d > 2147483647.0 {
              raise ConversionError("tagged i4 out of 32-bit range")
            }
            return @xmlrpc.Value::int(d.to_int())
          }
          (Some(JString("double")), Some(JNumber(d, _))) =>
            return @xmlrpc.Value::double(d)
          (Some(JString("dateTime.iso8601")), Some(JString(s))) => {
            let dt = @xmlrpc.DateTime::parse(s) catch {
              e => raise XmlRpcCodecError(e)
            }
            return @xmlrpc.Value::datetime(dt)
          }
          (Some(JString("base64")), Some(JString(s))) => {
            let bs = @xmlrpc.base64_decode(s) catch {
              e => raise XmlRpcCodecError(e)
            }
            return @xmlrpc.Value::base64(bs)
          }
          _ => ()
        }
      }
      let out : Map[String, @xmlrpc.Value] = Map([])
      for k, v in map {
        out.set(k, json_to_value(v))
      }
      @xmlrpc.Value::struct_(out)
    }
  }
}

///|
/// Convert an XML-RPC `MethodCall` into a JSON object `{"method": ..., "params": [...]}`.
pub fn call_to_json(
  call : @xmlrpc.MethodCall,
  mode~ : BridgeMode = TaggedLossless,
) -> JsonValue {
  let params_json : Array[JsonValue] = []
  for p in call.params {
    params_json.push(value_to_json(p, mode~))
  }
  JObject({ "method": JString(call.method_name), "params": JArray(params_json) })
}

///|
/// Convert a JSON object `{"method": "...", "params": [...]}` into an XML-RPC `MethodCall`.
pub fn json_to_call(j : JsonValue) -> @xmlrpc.MethodCall raise BridgeError {
  match j {
    JObject(map) => {
      let method_name = match map.get("method") {
        Some(JString(s)) => s
        _ =>
          raise ConversionError(
            "JSON call object must contain string field 'method'",
          )
      }
      @xmlrpc.validate_method_name(method_name) catch {
        e => raise XmlRpcCodecError(e)
      }
      let params : Array[@xmlrpc.Value] = []
      match map.get("params") {
        None => ()
        Some(JArray(arr)) =>
          for item in arr {
            params.push(json_to_value(item))
          }
        Some(_) =>
          raise ConversionError("JSON call field 'params' must be an array")
      }
      @xmlrpc.MethodCall::new(method_name, params)
    }
    _ => raise ConversionError("JSON call must be a JSON object")
  }
}

///|
/// Convert an XML-RPC `MethodResponse` into a JSON object
/// (`{"result": ...}` or `{"fault": {"code": ..., "message": ...}}`).
pub fn response_to_json(
  resp : @xmlrpc.MethodResponse,
  mode~ : BridgeMode = TaggedLossless,
) -> JsonValue {
  match resp {
    Success(v) => JObject({ "result": value_to_json(v, mode~) })
    Fault(f) =>
      JObject({
        "fault": JObject({
          "code": JNumber(f.code.to_double(), true),
          "message": JString(f.message),
        }),
      })
  }
}

///|
/// Convert a JSON response object back into an XML-RPC `MethodResponse`.
pub fn json_to_response(
  j : JsonValue,
) -> @xmlrpc.MethodResponse raise BridgeError {
  match j {
    JObject(map) =>
      if map.contains("result") && map.contains("fault") {
        raise ConversionError(
          "JSON response cannot contain both 'result' and 'fault'",
        )
      } else if map.contains("result") {
        let v = json_to_value(map.get("result").unwrap())
        @xmlrpc.MethodResponse::success(v)
      } else if map.contains("fault") {
        match map.get("fault") {
          Some(JObject(fmap)) => {
            let code = match fmap.get("code") {
              Some(JNumber(d, _)) => d.to_int()
              _ => raise ConversionError("fault.code must be an integer")
            }
            let msg = match fmap.get("message") {
              Some(JString(s)) => s
              _ => raise ConversionError("fault.message must be a string")
            }
            @xmlrpc.MethodResponse::fault(code, msg)
          }
          _ => raise ConversionError("'fault' field must be an object")
        }
      } else {
        raise ConversionError(
          "JSON response must contain either 'result' or 'fault'",
        )
      }
    _ => raise ConversionError("JSON response must be an object")
  }
}
