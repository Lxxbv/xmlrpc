///|
/// Category of an XML-RPC 1999 / XML 1.0 conformance test vector.
#derive(Debug, Eq)
pub(all) enum VectorCategory {
  ScalarValue
  AlternativeEncoding
  CompositeStructure
  MessageEnvelope
  Xml10Compliance
  ForbiddenLiteral
  ForbiddenStructure
  HttpFraming
}

///|
pub fn VectorCategory::label(self : VectorCategory) -> String {
  match self {
    ScalarValue => "ScalarValue"
    AlternativeEncoding => "AlternativeEncoding"
    CompositeStructure => "CompositeStructure"
    MessageEnvelope => "MessageEnvelope"
    Xml10Compliance => "Xml10Compliance"
    ForbiddenLiteral => "ForbiddenLiteral"
    ForbiddenStructure => "ForbiddenStructure"
    HttpFraming => "HttpFraming"
  }
}

///|
/// Expected outcome for a conformance test vector.
#derive(Debug, Eq)
pub(all) enum ExpectedOutcome {
  ExpectAccept
  ExpectReject
}

///|
/// Target parser entrypoint for a conformance vector.
#derive(Debug, Eq)
pub(all) enum VectorTarget {
  DecodeValue
  DecodeCall
  DecodeResponse
  DecodeHttpRequest
  DecodeHttpResponse
}

///|
/// A self-contained XML-RPC / XML 1.0 / HTTP conformance test vector.
#derive(Debug, Eq)
pub struct ConformanceVector {
  id : String
  category : VectorCategory
  target : VectorTarget
  expected : ExpectedOutcome
  description : String
  payload : String
}

///|
pub fn ConformanceVector::new(
  id : String,
  category : VectorCategory,
  target : VectorTarget,
  expected : ExpectedOutcome,
  description : String,
  payload : String,
) -> ConformanceVector {
  { id, category, target, expected, description, payload, }
}

///|
/// Built-in suite of valid scalar, alternative-encoding, composite, and XML 1.0 vectors.
pub fn positive_vectors() -> Array[ConformanceVector] {
  [
    ConformanceVector::new(
      "VAL-001",
      ScalarValue,
      DecodeValue,
      ExpectAccept,
      "32-bit signed i4 minimum boundary",
      "<value><i4>-2147483648</i4></value>",
    ),
    ConformanceVector::new(
      "VAL-002",
      ScalarValue,
      DecodeValue,
      ExpectAccept,
      "32-bit signed i4 maximum boundary",
      "<value><i4>2147483647</i4></value>",
    ),
    ConformanceVector::new(
      "VAL-003",
      ScalarValue,
      DecodeValue,
      ExpectAccept,
      "boolean true (1) and false (0)",
      "<value><boolean>1</boolean></value>",
    ),
    ConformanceVector::new(
      "VAL-004",
      ScalarValue,
      DecodeValue,
      ExpectAccept,
      "double negative decimal literal",
      "<value><double>-12.214</double></value>",
    ),
    ConformanceVector::new(
      "VAL-005",
      ScalarValue,
      DecodeValue,
      ExpectAccept,
      "canonical dateTime.iso8601 literal",
      "<value><dateTime.iso8601>19980717T14:08:55</dateTime.iso8601></value>",
    ),
    ConformanceVector::new(
      "VAL-006",
      ScalarValue,
      DecodeValue,
      ExpectAccept,
      "leap year Feb 29 dateTime",
      "<value><dateTime.iso8601>20240229T23:59:59</dateTime.iso8601></value>",
    ),
    ConformanceVector::new(
      "VAL-007",
      ScalarValue,
      DecodeValue,
      ExpectAccept,
      "century leap year 2000-02-29 dateTime",
      "<value><dateTime.iso8601>20000229T00:00:00</dateTime.iso8601></value>",
    ),
    ConformanceVector::new(
      "VAL-008",
      ScalarValue,
      DecodeValue,
      ExpectAccept,
      "standard RFC 4648 base64 payload",
      "<value><base64>eW91IGNhbid0IHJlYWQgdGhpcyE=</base64></value>",
    ),
    ConformanceVector::new(
      "ALT-001",
      AlternativeEncoding,
      DecodeValue,
      ExpectAccept,
      "untyped <value> defaults to string preserving whitespace",
      "<value>  hello world  </value>",
    ),
    ConformanceVector::new(
      "ALT-002",
      AlternativeEncoding,
      DecodeValue,
      ExpectAccept,
      "self-closing <value/> defaults to empty string",
      "<value/>",
    ),
    ConformanceVector::new(
      "ALT-003",
      AlternativeEncoding,
      DecodeValue,
      ExpectAccept,
      "<int> alias with leading plus and zeros",
      "<value><int>+0042</int></value>",
    ),
    ConformanceVector::new(
      "ALT-004",
      AlternativeEncoding,
      DecodeValue,
      ExpectAccept,
      "multiline whitespace inside <base64>",
      "<value><base64>\n  SGVs\r\n  bG8=\n</base64></value>",
    ),
    ConformanceVector::new(
      "ALT-005",
      AlternativeEncoding,
      DecodeValue,
      ExpectAccept,
      "empty self-closing struct",
      "<value><struct/></value>",
    ),
    ConformanceVector::new(
      "ALT-006",
      AlternativeEncoding,
      DecodeValue,
      ExpectAccept,
      "empty self-closing array data",
      "<value><array><data/></array></value>",
    ),
    ConformanceVector::new(
      "ALT-007",
      AlternativeEncoding,
      DecodeCall,
      ExpectAccept,
      "methodCall omitting optional <params>",
      "<methodCall><methodName>examples.ping</methodName></methodCall>",
    ),
    ConformanceVector::new(
      "ALT-008",
      AlternativeEncoding,
      DecodeResponse,
      ExpectAccept,
      "fault using <int>, untyped faultString, and reversed member order",
      "<methodResponse><fault><value><struct><member><name>faultString</name><value>Too many parameters.</value></member><member><name>faultCode</name><value><int>4</int></value></member></struct></value></fault></methodResponse>",
    ),
    ConformanceVector::new(
      "CMP-001",
      CompositeStructure,
      DecodeValue,
      ExpectAccept,
      "nested struct inside array",
      "<value><array><data><value><struct><member><name>k</name><value><i4>1</i4></value></member></struct></value></data></array></value>",
    ),
    ConformanceVector::new(
      "MSG-001",
      MessageEnvelope,
      DecodeCall,
      ExpectAccept,
      "methodCall with all identifier characters A-Za-z0-9_.:/",
      "<?xml version=\"1.0\" encoding=\"UTF-8\"?><methodCall><methodName>ns.v1_api:echo/test9</methodName><params><param><value><i4>1</i4></value></param></params></methodCall>",
    ),
    ConformanceVector::new(
      "MSG-002",
      MessageEnvelope,
      DecodeResponse,
      ExpectAccept,
      "canonical success methodResponse",
      "<?xml version=\"1.0\"?><methodResponse><params><param><value><string>South Dakota</string></value></param></params></methodResponse>",
    ),
    ConformanceVector::new(
      "XML-001",
      Xml10Compliance,
      DecodeCall,
      ExpectAccept,
      "XML 1.0 processing instructions in prolog, elements, and epilog",
      "<?xml version=\"1.0\"?><?pi-top?><methodCall><?pi-in?><methodName>ping</methodName></methodCall><?pi-end?>",
    ),
    ConformanceVector::new(
      "XML-002",
      Xml10Compliance,
      DecodeCall,
      ExpectAccept,
      "XML 1.0 DOCTYPE with internal general entity",
      "<!DOCTYPE methodCall [<!ENTITY hi \"hello &amp; world\">]><methodCall><methodName>echo</methodName><params><param><value><string>&hi;</string></value></param></params></methodCall>",
    ),
    ConformanceVector::new(
      "XML-003",
      Xml10Compliance,
      DecodeValue,
      ExpectAccept,
      "CDATA section preserving literal angle brackets and ampersands",
      "<value><string><![CDATA[a < b & c > d]]></string></value>",
    ),
    ConformanceVector::new(
      "XML-004",
      Xml10Compliance,
      DecodeValue,
      ExpectAccept,
      "decimal and hex Unicode character references",
      "<value><string>&#65;&#x42;&#x4E2D;&#25991;</string></value>",
    ),
    ConformanceVector::new(
      "HTTP-001",
      HttpFraming,
      DecodeHttpRequest,
      ExpectAccept,
      "valid HTTP/1.1 POST request with Host, User-Agent, text/xml, Content-Length",
      "POST /RPC2 HTTP/1.1\r\nHost: 127.0.0.1:8000\r\nUser-Agent: xmlrpc-test/1.0\r\nContent-Type: text/xml; charset=utf-8\r\nContent-Length: 4\r\n\r\n<a/>",
    ),
    ConformanceVector::new(
      "HTTP-002",
      HttpFraming,
      DecodeHttpResponse,
      ExpectAccept,
      "valid HTTP/1.1 200 OK response with text/xml and exact Content-Length",
      "HTTP/1.1 200 OK\r\nServer: test\r\nContent-Type: text/xml\r\nContent-Length: 4\r\n\r\n<a/>",
    ),
  ]
}

///|
/// Built-in suite of forbidden literals, structures, XML errors, and HTTP violations.
pub fn negative_vectors() -> Array[ConformanceVector] {
  [
    ConformanceVector::new(
      "FORB-INT-001",
      ForbiddenLiteral,
      DecodeValue,
      ExpectReject,
      "integer with leading whitespace",
      "<value><i4> 42</i4></value>",
    ),
    ConformanceVector::new(
      "FORB-INT-002",
      ForbiddenLiteral,
      DecodeValue,
      ExpectReject,
      "integer exceeding 32-bit max",
      "<value><i4>2147483648</i4></value>",
    ),
    ConformanceVector::new(
      "FORB-INT-003",
      ForbiddenLiteral,
      DecodeValue,
      ExpectReject,
      "integer below 32-bit min",
      "<value><int>-2147483649</int></value>",
    ),
    ConformanceVector::new(
      "FORB-DBL-001",
      ForbiddenLiteral,
      DecodeValue,
      ExpectReject,
      "double using forbidden scientific notation",
      "<value><double>1.5e3</double></value>",
    ),
    ConformanceVector::new(
      "FORB-DBL-002",
      ForbiddenLiteral,
      DecodeValue,
      ExpectReject,
      "double Infinity forbidden",
      "<value><double>Infinity</double></value>",
    ),
    ConformanceVector::new(
      "FORB-DBL-003",
      ForbiddenLiteral,
      DecodeValue,
      ExpectReject,
      "double NaN forbidden",
      "<value><double>NaN</double></value>",
    ),
    ConformanceVector::new(
      "FORB-BOOL-001",
      ForbiddenLiteral,
      DecodeValue,
      ExpectReject,
      "boolean 'true' forbidden (must be 0 or 1)",
      "<value><boolean>true</boolean></value>",
    ),
    ConformanceVector::new(
      "FORB-BOOL-002",
      ForbiddenLiteral,
      DecodeValue,
      ExpectReject,
      "boolean '2' forbidden",
      "<value><boolean>2</boolean></value>",
    ),
    ConformanceVector::new(
      "FORB-DT-001",
      ForbiddenLiteral,
      DecodeValue,
      ExpectReject,
      "non-leap year 2023-02-29 rejected",
      "<value><dateTime.iso8601>20230229T12:00:00</dateTime.iso8601></value>",
    ),
    ConformanceVector::new(
      "FORB-DT-002",
      ForbiddenLiteral,
      DecodeValue,
      ExpectReject,
      "non-leap century 1900-02-29 rejected",
      "<value><dateTime.iso8601>19000229T12:00:00</dateTime.iso8601></value>",
    ),
    ConformanceVector::new(
      "FORB-DT-003",
      ForbiddenLiteral,
      DecodeValue,
      ExpectReject,
      "dashed ISO 8601 dateTime rejected in XML-RPC wire format",
      "<value><dateTime.iso8601>2026-12-31T12:00:00</dateTime.iso8601></value>",
    ),
    ConformanceVector::new(
      "FORB-B64-001",
      ForbiddenLiteral,
      DecodeValue,
      ExpectReject,
      "base64 invalid length not multiple of 4",
      "<value><base64>ABC</base64></value>",
    ),
    ConformanceVector::new(
      "FORB-B64-002",
      ForbiddenLiteral,
      DecodeValue,
      ExpectReject,
      "base64 illegal character",
      "<value><base64>AB$D</base64></value>",
    ),
    ConformanceVector::new(
      "FORB-METH-001",
      ForbiddenLiteral,
      DecodeCall,
      ExpectReject,
      "empty methodName rejected",
      "<methodCall><methodName></methodName></methodCall>",
    ),
    ConformanceVector::new(
      "FORB-METH-002",
      ForbiddenLiteral,
      DecodeCall,
      ExpectReject,
      "methodName with forbidden hyphen rejected",
      "<methodCall><methodName>foo-bar</methodName></methodCall>",
    ),
    ConformanceVector::new(
      "FORB-STR-001",
      ForbiddenStructure,
      DecodeResponse,
      ExpectReject,
      "empty methodResponse rejected",
      "<methodResponse/>",
    ),
    ConformanceVector::new(
      "FORB-STR-002",
      ForbiddenStructure,
      DecodeResponse,
      ExpectReject,
      "methodResponse with 2 params rejected",
      "<methodResponse><params><param><value><i4>1</i4></value></param><param><value><i4>2</i4></value></param></params></methodResponse>",
    ),
    ConformanceVector::new(
      "FORB-STR-003",
      ForbiddenStructure,
      DecodeResponse,
      ExpectReject,
      "methodResponse with both params and fault rejected",
      "<methodResponse><params><param><value><i4>1</i4></value></param></params><fault><value><struct><member><name>faultCode</name><value><i4>1</i4></value></member><member><name>faultString</name><value><string>x</string></value></member></struct></value></fault></methodResponse>",
    ),
    ConformanceVector::new(
      "FORB-STR-004",
      ForbiddenStructure,
      DecodeResponse,
      ExpectReject,
      "fault struct with extra third member rejected",
      "<methodResponse><fault><value><struct><member><name>faultCode</name><value><i4>1</i4></value></member><member><name>faultString</name><value><string>x</string></value></member><member><name>extra</name><value><i4>2</i4></value></member></struct></value></fault></methodResponse>",
    ),
    ConformanceVector::new(
      "FORB-STR-005",
      ForbiddenStructure,
      DecodeValue,
      ExpectReject,
      "non-standard <nil/> rejected",
      "<value><nil/></value>",
    ),
    ConformanceVector::new(
      "FORB-XML-001",
      Xml10Compliance,
      DecodeValue,
      ExpectReject,
      "reserved XML PI target inside element rejected",
      "<value><?xml version=\"1.0\"?><i4>1</i4></value>",
    ),
    ConformanceVector::new(
      "FORB-XML-002",
      Xml10Compliance,
      DecodeValue,
      ExpectReject,
      "duplicate attribute rejected per XML 1.0 WFC",
      "<value a=\"1\" a=\"2\"><i4>1</i4></value>",
    ),
    ConformanceVector::new(
      "FORB-HTTP-001",
      HttpFraming,
      DecodeHttpRequest,
      ExpectReject,
      "HTTP GET request rejected (must be POST)",
      "GET /RPC2 HTTP/1.1\r\nHost: localhost\r\nUser-Agent: t/1\r\nContent-Type: text/xml\r\nContent-Length: 0\r\n\r\n",
    ),
    ConformanceVector::new(
      "FORB-HTTP-002",
      HttpFraming,
      DecodeHttpRequest,
      ExpectReject,
      "HTTP request missing User-Agent rejected",
      "POST /RPC2 HTTP/1.1\r\nHost: localhost\r\nContent-Type: text/xml\r\nContent-Length: 4\r\n\r\n<a/>",
    ),
    ConformanceVector::new(
      "FORB-HTTP-003",
      HttpFraming,
      DecodeHttpResponse,
      ExpectReject,
      "HTTP response missing Content-Length rejected",
      "HTTP/1.1 200 OK\r\nContent-Type: text/xml\r\n\r\n<a/>",
    ),
  ]
}

///|
/// Return the complete built-in conformance suite (positive + negative vectors).
pub fn all_vectors() -> Array[ConformanceVector] {
  let out : Array[ConformanceVector] = []
  for v in positive_vectors() {
    out.push(v)
  }
  for v in negative_vectors() {
    out.push(v)
  }
  out
}
