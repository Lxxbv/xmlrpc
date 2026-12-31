///|
/// One recorded XML-RPC request/response wire interaction.
#derive(Debug, Eq)
pub struct RecordedExchange {
  method_name : String
  request_xml : String
  response_xml : String
}

///|
/// A portable sequence of recorded XML-RPC wire exchanges for offline replay testing.
#derive(Debug, Eq)
pub struct Cassette {
  name : String
  exchanges : Array[RecordedExchange]
}

///|
pub fn Cassette::new(name : String) -> Cassette {
  { name, exchanges: [], }
}

///|
pub fn Cassette::len(self : Cassette) -> Int32 {
  self.exchanges.length()
}

///|
pub fn Cassette::add_exchange(
  self : Cassette,
  method_name : String,
  request_xml : String,
  response_xml : String,
) -> Unit {
  self.exchanges.push({ method_name, request_xml, response_xml, })
}

///|
/// Wrap any underlying transport function to record all XML-RPC exchanges into a `Cassette`.
pub fn make_recording_client(
  cassette : Cassette,
  inner_transport : (String) -> Result[String, String],
) -> Client {
  Client::new(fn(req_xml) {
    let method_name = @xmlrpc.decode_call(req_xml).method_name catch {
        _ => "<invalid>"
      }
    match inner_transport(req_xml) {
      Ok(resp_xml) => {
        cassette.add_exchange(method_name, req_xml, resp_xml)
        Ok(resp_xml)
      }
      Err(msg) => Err(msg)
    }
  })
}

///|
/// Deterministic offline replay driver backed by a `Cassette`.
pub struct ReplaySession {
  cassette : Cassette
  mut cursor : Int32
  strict_request_match : Bool
}

///|
pub fn ReplaySession::new(
  cassette : Cassette,
  strict_request_match~ : Bool = false,
) -> ReplaySession {
  { cassette, cursor: 0, strict_request_match, }
}

///|
pub fn ReplaySession::remaining(self : ReplaySession) -> Int32 {
  self.cassette.exchanges.length() - self.cursor
}

///|
pub fn ReplaySession::is_exhausted(self : ReplaySession) -> Bool {
  self.cursor >= self.cassette.exchanges.length()
}

///|
/// Build a `Client` that replays responses from this `ReplaySession` in sequence.
pub fn ReplaySession::to_client(self : ReplaySession) -> Client {
  Client::new(fn(req_xml) {
    if self.cursor >= self.cassette.exchanges.length() {
      return Err(
        "replay cassette '\{self.cassette.name}' exhausted at index \{self.cursor}",
      )
    }
    let expected = self.cassette.exchanges[self.cursor]
    if self.strict_request_match && req_xml != expected.request_xml {
      return Err(
        "replay request mismatch at index \{self.cursor} for method '\{expected.method_name}'",
      )
    }
    let actual_method = @xmlrpc.decode_call(req_xml).method_name catch {
        _ => "<invalid>"
      }
    if actual_method != expected.method_name {
      return Err(
        "replay method mismatch at index \{self.cursor}: expected '\{expected.method_name}', got '\{actual_method}'",
      )
    }
    self.cursor += 1
    Ok(expected.response_xml)
  })
}
