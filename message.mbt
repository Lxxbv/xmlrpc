///|
/// XML-RPC request payload (`<methodCall>`).
#derive(Debug, Eq)
pub struct MethodCall {
  method_name : String
  params : Array[Value]
}

///|
pub fn MethodCall::new(
  method_name : String,
  params : Array[Value],
) -> MethodCall {
  { method_name, params, }
}

///|
/// XML-RPC fault payload (`<fault>`).
#derive(Debug, Eq)
pub struct Fault {
  code : Int32
  message : String
}

///|
pub fn Fault::new(code : Int32, message : String) -> Fault {
  { code, message, }
}

///|
/// XML-RPC response payload (`<methodResponse>`): either a single return value or a fault.
#derive(Debug, Eq)
pub enum MethodResponse {
  Success(Value)
  Fault(Fault)
}

///|
pub fn MethodResponse::success(value : Value) -> MethodResponse {
  Success(value)
}

///|
pub fn MethodResponse::fault(code : Int32, message : String) -> MethodResponse {
  Fault(Fault::new(code, message))
}

///|
/// Encode this `MethodCall` into a compact XML-RPC `<methodCall>` document.
pub fn MethodCall::to_xml(self : MethodCall) -> String raise XmlRpcError {
  encode_call(self)
}

///|
/// Encode this `MethodCall` into an indented XML-RPC `<methodCall>` document.
pub fn MethodCall::to_pretty_xml(
  self : MethodCall,
  indent~ : Int32 = 2,
) -> String raise XmlRpcError {
  encode_call_pretty(self, indent~)
}

///|
/// Decode an XML-RPC `<methodCall>` document.
pub fn MethodCall::from_xml(input : String) -> MethodCall raise XmlRpcError {
  decode_call(input)
}

///|
/// Encode this `MethodResponse` into a compact XML-RPC `<methodResponse>` document.
pub fn MethodResponse::to_xml(
  self : MethodResponse,
) -> String raise XmlRpcError {
  encode_response(self)
}

///|
/// Encode this `MethodResponse` into an indented XML-RPC `<methodResponse>` document.
pub fn MethodResponse::to_pretty_xml(
  self : MethodResponse,
  indent~ : Int32 = 2,
) -> String raise XmlRpcError {
  encode_response_pretty(self, indent~)
}

///|
/// Decode an XML-RPC `<methodResponse>` document.
pub fn MethodResponse::from_xml(
  input : String,
) -> MethodResponse raise XmlRpcError {
  decode_response(input)
}

///|
pub fn MethodResponse::is_success(self : MethodResponse) -> Bool {
  self is Success(_)
}

///|
pub fn MethodResponse::is_fault(self : MethodResponse) -> Bool {
  self is Fault(_)
}

///|
/// Convert a `MethodResponse` into a standard `Result[Value, Fault]`.
pub fn MethodResponse::into_result(
  self : MethodResponse,
) -> Result[Value, Fault] {
  match self {
    Success(v) => Ok(v)
    Fault(f) => Err(f)
  }
}
