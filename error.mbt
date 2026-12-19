///|
/// Unified error type for XML-RPC encoding, decoding, and validation.
#derive(Debug, Eq)
pub suberror XmlRpcError {
  XmlParseError(String)
  InvalidMethodName(String)
  InvalidInt(String)
  InvalidDouble(String)
  InvalidBool(String)
  InvalidDateTime(String)
  InvalidBase64(String)
  InvalidStructure(String)
  InvalidFault(String)
  UnsupportedType(String)
  DuplicateMember(String)
}
