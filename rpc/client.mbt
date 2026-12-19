///|
/// Errors returned by the XML-RPC client wrapper.
#derive(Debug, Eq)
pub(all) suberror ClientError {
  CodecError(@xmlrpc.XmlRpcError)
  RemoteFault(@xmlrpc.Fault)
  TransportError(String)
}

///|
/// Minimal XML-RPC client with pluggable transport callback.
pub struct Client {
  transport : (String) -> Result[String, String]
}

///|
/// Create a new client using the supplied transport function `(request_xml) -> Result[response_xml, err_msg]`.
pub fn Client::new(transport : (String) -> Result[String, String]) -> Client {
  { transport, }
}

///|
/// Encode a `<methodCall>` request XML string.
pub fn Client::build_request(
  method_name : String,
  params : Array[@xmlrpc.Value],
) -> String raise ClientError {
  @xmlrpc.encode_call(@xmlrpc.MethodCall::new(method_name, params)) catch {
    e => raise CodecError(e)
  }
}

///|
/// Parse a `<methodResponse>` XML string, returning the success value or raising `RemoteFault`.
pub fn Client::parse_response(
  response_xml : String,
) -> @xmlrpc.Value raise ClientError {
  let resp = @xmlrpc.decode_response(response_xml) catch {
    e => raise CodecError(e)
  }
  match resp {
    Success(v) => v
    Fault(f) => raise RemoteFault(f)
  }
}

///|
/// Perform a full XML-RPC call through the configured transport.
pub fn Client::call(
  self : Client,
  method_name : String,
  params : Array[@xmlrpc.Value],
) -> @xmlrpc.Value raise ClientError {
  let req_xml = Client::build_request(method_name, params)
  let resp_xml = match (self.transport)(req_xml) {
    Ok(s) => s
    Err(msg) => raise TransportError(msg)
  }
  Client::parse_response(resp_xml)
}
