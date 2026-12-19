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
