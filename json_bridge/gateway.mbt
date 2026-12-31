///|
/// Convert a raw JSON call string directly into an XML-RPC `<methodCall>` XML string.
pub fn json_text_to_xmlrpc_call(json_text : String) -> String raise BridgeError {
  let j = parse_json(json_text)
  let call = json_to_call(j)
  @xmlrpc.encode_call(call) catch {
    e => raise XmlRpcCodecError(e)
  }
}

///|
/// Convert a raw XML-RPC `<methodResponse>` XML string directly into a JSON string.
pub fn xmlrpc_response_to_json_text(
  xml_text : String,
  mode~ : BridgeMode = TaggedLossless,
  pretty~ : Bool = false,
) -> String raise BridgeError {
  let resp = @xmlrpc.decode_response(xml_text) catch {
    e => raise XmlRpcCodecError(e)
  }
  let j = response_to_json(resp, mode~)
  if pretty {
    j.to_pretty_json()
  } else {
    j.to_json_string()
  }
}

///|
/// Protocol-translation gateway that exposes any `@rpc.Dispatcher` as a JSON endpoint.
pub struct JsonGateway {
  dispatcher : @rpc.Dispatcher
  mode : BridgeMode
  pretty : Bool
}

///|
pub fn JsonGateway::new(
  dispatcher : @rpc.Dispatcher,
  mode~ : BridgeMode = TaggedLossless,
  pretty~ : Bool = false,
) -> JsonGateway {
  { dispatcher, mode, pretty, }
}

///|
/// Accept a JSON request string, translate it to XML-RPC, dispatch it through
/// the underlying `@rpc.Dispatcher`, and return a JSON response string.
pub fn JsonGateway::handle_json(
  self : JsonGateway,
  json_request : String,
) -> String {
  let resp_json = try {
    let call_xml = json_text_to_xmlrpc_call(json_request)
    let resp_xml = self.dispatcher.handle_xml(call_xml)
    let resp = @xmlrpc.decode_response(resp_xml) catch {
      e => raise XmlRpcCodecError(e)
    }
    response_to_json(resp, mode=self.mode)
  } catch {
    e =>
      response_to_json(
        @xmlrpc.MethodResponse::fault(
          @rpc.FAULT_INVALID_REQUEST,
          Debug::to_repr(e).to_string(),
        ),
        mode=self.mode,
      )
  }
  if self.pretty {
    resp_json.to_pretty_json()
  } else {
    resp_json.to_json_string()
  }
}
