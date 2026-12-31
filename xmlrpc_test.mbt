///|
fn decode_value_fails(s : String) -> Bool {
  try {
    let _ = @xmlrpc.decode_value(s)
    false
  } catch {
    _ => true
  }
}

///|
fn decode_call_fails(s : String) -> Bool {
  try {
    let _ = @xmlrpc.decode_call(s)
    false
  } catch {
    _ => true
  }
}

///|
fn decode_response_fails(s : String) -> Bool {
  try {
    let _ = @xmlrpc.decode_response(s)
    false
  } catch {
    _ => true
  }
}

///|
fn encode_value_fails(v : @xmlrpc.Value) -> Bool {
  try {
    let _ = @xmlrpc.encode_value(v)
    false
  } catch {
    _ => true
  }
}

///|
fn encode_call_fails(c : @xmlrpc.MethodCall) -> Bool {
  try {
    let _ = @xmlrpc.encode_call(c)
    false
  } catch {
    _ => true
  }
}

///|
test "round-trip all 6 scalar types and nested composite types" {
  let dt = @xmlrpc.DateTime::new(2026, 12, 19, 17, 30, 5)
  let raw_bytes = Bytes::from_array([
    b'\x00', b'\x01', b'\x02', b'\xFE', b'\xFF', b'H', b'i',
  ])
  let inner_struct : Map[String, @xmlrpc.Value] = {
    "flag": @xmlrpc.Value::bool(true),
    "off": @xmlrpc.Value::bool(false),
    "empty_arr": @xmlrpc.Value::array([]),
    "empty_map": @xmlrpc.Value::struct_(Map([])),
  }
  let top_struct : Map[String, @xmlrpc.Value] = {
    "i_min": @xmlrpc.Value::int(-2147483648),
    "i_max": @xmlrpc.Value::int(2147483647),
    "pi": @xmlrpc.Value::double(-12.214),
    "tiny": @xmlrpc.Value::double(0.0000001),
    "text": @xmlrpc.Value::string("Hello <XML> & \"中文\" 😀\r\nline2"),
    "when": @xmlrpc.Value::datetime(dt),
    "bin": @xmlrpc.Value::base64(raw_bytes),
    "nested": @xmlrpc.Value::array([
      @xmlrpc.Value::struct_(inner_struct),
      @xmlrpc.Value::array([@xmlrpc.Value::int(1), @xmlrpc.Value::string("a")]),
    ]),
  }
  let call = @xmlrpc.MethodCall::new("examples.echo_all:v1/test", [
    @xmlrpc.Value::struct_(top_struct),
  ])
  let encoded = @xmlrpc.encode_call(call)
  // Ensure no scientific notation in encoded output
  assert_true(!encoded.contains("e-"))
  assert_true(!encoded.contains("E-"))
  let decoded = @xmlrpc.decode_call(encoded)
  assert_eq(decoded, call)
}

///|
test "round-trip success and fault methodResponse" {
  let ok = @xmlrpc.MethodResponse::success(
    @xmlrpc.Value::string("South Dakota"),
  )
  let ok_xml = @xmlrpc.encode_response(ok)
  assert_eq(@xmlrpc.decode_response(ok_xml), ok)

  let err = @xmlrpc.MethodResponse::fault(4, "Too many parameters.")
  let err_xml = @xmlrpc.encode_response(err)
  assert_eq(@xmlrpc.decode_response(err_xml), err)
}

///|
test "spec-allowed alternative encodings" {
  // 1. Untyped <value> defaults to <string> preserving whitespace
  assert_eq(
    @xmlrpc.decode_value("<value>hello</value>"),
    @xmlrpc.Value::string("hello"),
  )
  assert_eq(@xmlrpc.decode_value("<value></value>"), @xmlrpc.Value::string(""))
  assert_eq(@xmlrpc.decode_value("<value/>"), @xmlrpc.Value::string(""))
  assert_eq(
    @xmlrpc.decode_value("<value>  padded  </value>"),
    @xmlrpc.Value::string("  padded  "),
  )
  assert_eq(
    @xmlrpc.decode_value("<value><string/></value>"),
    @xmlrpc.Value::string(""),
  )

  // 2. Both <i4> and <int> with optional +/- and leading zeros
  assert_eq(
    @xmlrpc.decode_value("<value><i4>42</i4></value>"),
    @xmlrpc.Value::int(42),
  )
  assert_eq(
    @xmlrpc.decode_value("<value><int>42</int></value>"),
    @xmlrpc.Value::int(42),
  )
  assert_eq(
    @xmlrpc.decode_value("<value><int>+42</int></value>"),
    @xmlrpc.Value::int(42),
  )
  assert_eq(
    @xmlrpc.decode_value("<value><i4>007</i4></value>"),
    @xmlrpc.Value::int(7),
  )
  assert_eq(
    @xmlrpc.decode_value("<value><i4>-007</i4></value>"),
    @xmlrpc.Value::int(-7),
  )
  assert_eq(
    @xmlrpc.decode_value("<value><i4>+0</i4></value>"),
    @xmlrpc.Value::int(0),
  )
  assert_eq(
    @xmlrpc.decode_value("<value><i4>-0</i4></value>"),
    @xmlrpc.Value::int(0),
  )
  assert_eq(
    @xmlrpc.decode_value("<value><i4>-2147483648</i4></value>"),
    @xmlrpc.Value::int(-2147483648),
  )
  assert_eq(
    @xmlrpc.decode_value("<value><int>2147483647</int></value>"),
    @xmlrpc.Value::int(2147483647),
  )

  // 3. Struct member order independence & empty struct/array self-closing forms
  let s1 = @xmlrpc.decode_value(
    "<value><struct><member><name>a</name><value><i4>1</i4></value></member><member><name>b</name><value>two</value></member></struct></value>",
  )
  let s2 = @xmlrpc.decode_value(
    "<value><struct><member><value><string>two</string></value><name>b</name></member><member><name>a</name><value><int>1</int></value></member></struct></value>",
  )
  assert_eq(s1, s2)
  assert_eq(
    @xmlrpc.decode_value("<value><struct/></value>"),
    @xmlrpc.Value::struct_(Map([])),
  )
  assert_eq(
    @xmlrpc.decode_value("<value><struct>  </struct></value>"),
    @xmlrpc.Value::struct_(Map([])),
  )
  assert_eq(
    @xmlrpc.decode_value("<value><array><data/></array></value>"),
    @xmlrpc.Value::array([]),
  )
  assert_eq(
    @xmlrpc.decode_value("<value><array><data></data></array></value>"),
    @xmlrpc.Value::array([]),
  )

  // 4. Base64 with embedded whitespace/newlines and empty base64
  let b64_val = @xmlrpc.decode_value(
    "<value><base64>\n  SGVs\r\n  bG8g\tV29y\n  bGQ=\n</base64></value>",
  )
  assert_eq(b64_val, @xmlrpc.Value::base64(b"Hello World"))
  assert_eq(
    @xmlrpc.decode_value("<value><base64/></value>"),
    @xmlrpc.Value::base64(Bytes::make(0, b'\x00')),
  )

  // 5. Leap year Feb 29 is valid
  let leap = @xmlrpc.decode_value(
    "<value><dateTime.iso8601>20240229T23:59:59</dateTime.iso8601></value>",
  )
  assert_eq(
    leap,
    @xmlrpc.Value::datetime(@xmlrpc.DateTime::new(2024, 2, 29, 23, 59, 59)),
  )

  // 6. <methodCall> without <params> or with empty <params/>
  let c1 = @xmlrpc.decode_call(
    "<?xml version=\"1.0\"?><methodCall><methodName>ping</methodName></methodCall>",
  )
  assert_eq(c1, @xmlrpc.MethodCall::new("ping", []))
  let c2 = @xmlrpc.decode_call(
    "<methodCall><methodName>ping</methodName><params/></methodCall>",
  )
  assert_eq(c2, @xmlrpc.MethodCall::new("ping", []))
}

///|
test "reject forbidden integer literals" {
  // Whitespace around or inside
  assert_true(decode_value_fails("<value><i4> 42</i4></value>"))
  assert_true(decode_value_fails("<value><i4>42 </i4></value>"))
  assert_true(decode_value_fails("<value><int>1 2</int></value>"))
  // Decimal point / non-digits / empty / sign-only
  assert_true(decode_value_fails("<value><i4>1.0</i4></value>"))
  assert_true(decode_value_fails("<value><i4>12a</i4></value>"))
  assert_true(decode_value_fails("<value><i4></i4></value>"))
  assert_true(decode_value_fails("<value><i4>+</i4></value>"))
  assert_true(decode_value_fails("<value><i4>-</i4></value>"))
  // Out of 32-bit signed range
  assert_true(decode_value_fails("<value><i4>2147483648</i4></value>"))
  assert_true(decode_value_fails("<value><int>-2147483649</int></value>"))
  assert_true(
    decode_value_fails("<value><i4>99999999999999999999</i4></value>"),
  )
}

///|
test "reject forbidden double literals and non-finite encoding" {
  // Scientific notation forbidden by XML-RPC spec
  assert_true(decode_value_fails("<value><double>1e5</double></value>"))
  assert_true(decode_value_fails("<value><double>1.2E-3</double></value>"))
  assert_true(decode_value_fails("<value><double>1e0</double></value>"))
  // Inf / Infinity / NaN forbidden
  assert_true(decode_value_fails("<value><double>Inf</double></value>"))
  assert_true(decode_value_fails("<value><double>-Inf</double></value>"))
  assert_true(decode_value_fails("<value><double>Infinity</double></value>"))
  assert_true(decode_value_fails("<value><double>-Infinity</double></value>"))
  assert_true(decode_value_fails("<value><double>NaN</double></value>"))
  // Whitespace / malformed
  assert_true(decode_value_fails("<value><double> 1.5</double></value>"))
  assert_true(decode_value_fails("<value><double>1.5 </double></value>"))
  assert_true(decode_value_fails("<value><double>.</double></value>"))
  assert_true(decode_value_fails("<value><double>1.2.3</double></value>"))
  assert_true(decode_value_fails("<value><double></double></value>"))
  // Encoding NaN / Infinity must also be rejected
  assert_true(encode_value_fails(@xmlrpc.Value::double(0.0 / 0.0)))
  assert_true(encode_value_fails(@xmlrpc.Value::double(1.0 / 0.0)))
  assert_true(encode_value_fails(@xmlrpc.Value::double(-1.0 / 0.0)))
}

///|
test "reject forbidden boolean literals" {
  assert_true(decode_value_fails("<value><boolean>true</boolean></value>"))
  assert_true(decode_value_fails("<value><boolean>false</boolean></value>"))
  assert_true(decode_value_fails("<value><boolean>2</boolean></value>"))
  assert_true(decode_value_fails("<value><boolean>-1</boolean></value>"))
  assert_true(decode_value_fails("<value><boolean> 1</boolean></value>"))
  assert_true(decode_value_fails("<value><boolean>0 </boolean></value>"))
  assert_true(decode_value_fails("<value><boolean></boolean></value>"))
}

///|
test "reject forbidden methodName on decode and encode" {
  let bad_names = [
    "", "hello world", "foo-bar", "a?b", "a@b", "中文方法", " leading", "trailing ",
  ]
  for name in bad_names {
    assert_true(
      decode_call_fails(
        "<methodCall><methodName>" + name + "</methodName></methodCall>",
      ),
    )
    assert_true(encode_call_fails(@xmlrpc.MethodCall::new(name, [])))
  }
}

///|
test "reject forbidden dateTime.iso8601 literals" {
  let bad_dates = [
    "1998-07-17T14:08:55", // dashes not allowed in XML-RPC canonical format
     "19980717 14:08:55", // missing T
     "19980717T14:08:55Z", // timezone suffix
     "19980017T14:08:55", // month 00
     "19981317T14:08:55", // month 13
     "20230229T12:00:00", // non-leap year Feb 29
     "20240431T12:00:00", // April 31
     "20240100T12:00:00", // day 00
     "20240101T24:00:00", // hour 24
     "20240101T12:60:00", // minute 60
     "20240101T12:00:60", // second 60
     " 20240101T12:00:00", // leading space
     "",
  ]
  for dt in bad_dates {
    assert_true(
      decode_value_fails(
        "<value><dateTime.iso8601>" + dt + "</dateTime.iso8601></value>",
      ),
    )
  }
}

///|
test "reject forbidden base64 literals" {
  assert_true(decode_value_fails("<value><base64>ABC</base64></value>"))
  assert_true(decode_value_fails("<value><base64>AB$D</base64></value>"))
  assert_true(decode_value_fails("<value><base64>A===</base64></value>"))
  assert_true(decode_value_fails("<value><base64>AB=C</base64></value>"))
  assert_true(decode_value_fails("<value><base64>SGVs=SGVs</base64></value>"))
}

///|
test "reject forbidden methodResponse and fault structures" {
  // Empty methodResponse
  assert_true(decode_response_fails("<methodResponse/>"))
  assert_true(decode_response_fails("<methodResponse></methodResponse>"))
  // Empty <params/> (must have exactly 1 <param>)
  assert_true(
    decode_response_fails("<methodResponse><params/></methodResponse>"),
  )
  // Multiple <param> elements in response
  assert_true(
    decode_response_fails(
      "<methodResponse><params><param><value><i4>1</i4></value></param><param><value><i4>2</i4></value></param></params></methodResponse>",
    ),
  )
  // Both <params> and <fault>
  assert_true(
    decode_response_fails(
      "<methodResponse><params><param><value><i4>1</i4></value></param></params><fault><value><struct><member><name>faultCode</name><value><i4>1</i4></value></member><member><name>faultString</name><value><string>x</string></value></member></struct></value></fault></methodResponse>",
    ),
  )
  // Fault value is not a struct
  assert_true(
    decode_response_fails(
      "<methodResponse><fault><value><string>boom</string></value></fault></methodResponse>",
    ),
  )
  // Fault missing faultString
  assert_true(
    decode_response_fails(
      "<methodResponse><fault><value><struct><member><name>faultCode</name><value><i4>1</i4></value></member></struct></value></fault></methodResponse>",
    ),
  )
  // Fault missing faultCode
  assert_true(
    decode_response_fails(
      "<methodResponse><fault><value><struct><member><name>faultString</name><value><string>err</string></value></member></struct></value></fault></methodResponse>",
    ),
  )
  // Fault has extra third member
  assert_true(
    decode_response_fails(
      "<methodResponse><fault><value><struct><member><name>faultCode</name><value><i4>1</i4></value></member><member><name>faultString</name><value><string>err</string></value></member><member><name>extra</name><value><i4>2</i4></value></member></struct></value></fault></methodResponse>",
    ),
  )
  // Fault wrong types (faultCode as string, faultString as int)
  assert_true(
    decode_response_fails(
      "<methodResponse><fault><value><struct><member><name>faultCode</name><value><string>1</string></value></member><member><name>faultString</name><value><string>err</string></value></member></struct></value></fault></methodResponse>",
    ),
  )
  assert_true(
    decode_response_fails(
      "<methodResponse><fault><value><struct><member><name>faultCode</name><value><i4>1</i4></value></member><member><name>faultString</name><value><i4>2</i4></value></member></struct></value></fault></methodResponse>",
    ),
  )
}

///|
test "reject malformed structures and non-standard extensions" {
  // Non-standard <nil/> rejected
  assert_true(decode_value_fails("<value><nil/></value>"))
  // Missing <name> or <value> in <member>
  assert_true(
    decode_value_fails(
      "<value><struct><member><name>a</name></member></struct></value>",
    ),
  )
  assert_true(
    decode_value_fails(
      "<value><struct><member><value><i4>1</i4></value></member></struct></value>",
    ),
  )
  // Duplicate struct member
  assert_true(
    decode_value_fails(
      "<value><struct><member><name>a</name><value><i4>1</i4></value></member><member><name>a</name><value><i4>2</i4></value></member></struct></value>",
    ),
  )
  // Array missing <data>
  assert_true(decode_value_fails("<value><array></array></value>"))
  // Multiple type tags inside <value>
  assert_true(decode_value_fails("<value><i4>1</i4><string>a</string></value>"))
  // Malformed XML
  assert_true(decode_call_fails("<methodCall><methodName>a</methodCall>"))
  assert_true(decode_call_fails("<methodCall></methodCall>"))
}

///|
test "double edge literals, comments, char refs, and fault alternative encodings" {
  // Signed / leading-dot / trailing-dot doubles
  assert_eq(
    @xmlrpc.decode_value("<value><double>+3.14</double></value>"),
    @xmlrpc.Value::double(3.14),
  )
  assert_eq(
    @xmlrpc.decode_value("<value><double>.5</double></value>"),
    @xmlrpc.Value::double(0.5),
  )
  assert_eq(
    @xmlrpc.decode_value("<value><double>-.5</double></value>"),
    @xmlrpc.Value::double(-0.5),
  )
  assert_eq(
    @xmlrpc.decode_value("<value><double>5.</double></value>"),
    @xmlrpc.Value::double(5.0),
  )
  assert_eq(
    @xmlrpc.decode_value("<value><double>0</double></value>"),
    @xmlrpc.Value::double(0.0),
  )
  // Tiny double encodes without scientific notation and round-trips cleanly
  let tiny = @xmlrpc.Value::double(0.000000000001)
  let tiny_lit = @xmlrpc.format_double(0.000000000001)
  assert_true(!tiny_lit.contains("e"))
  assert_true(!tiny_lit.contains("E"))
  let tiny_xml = @xmlrpc.encode_value(tiny)
  assert_eq(@xmlrpc.decode_value(tiny_xml), tiny)

  // Comments inside <value>
  assert_eq(
    @xmlrpc.decode_value("<value>hello<!-- comment -->world</value>"),
    @xmlrpc.Value::string("helloworld"),
  )
  assert_eq(
    @xmlrpc.decode_value("<value><!-- c --><i4>42</i4><!-- c --></value>"),
    @xmlrpc.Value::int(42),
  )
  assert_true(decode_value_fails("<value>hello<i4>42</i4></value>"))
  assert_true(decode_value_fails("<value><string>hi</string>extra</value>"))

  // Character references inside scalar and struct member name
  assert_eq(
    @xmlrpc.decode_value("<value><i4>&#52;&#50;</i4></value>"),
    @xmlrpc.Value::int(42),
  )
  assert_eq(
    @xmlrpc.decode_value(
      "<value><struct><member><name>a&amp;b</name><value>x&lt;y</value></member></struct></value>",
    ),
    @xmlrpc.Value::struct_({ "a&b": @xmlrpc.Value::string("x<y") }),
  )

  // Fault with <int>, untyped <value> for faultString, and reversed member order
  let alt_fault = @xmlrpc.decode_response(
    "<methodResponse><fault><value><struct><member><name>faultString</name><value>Too many parameters.</value></member><member><name>faultCode</name><value><int>4</int></value></member></struct></value></fault></methodResponse>",
  )
  assert_eq(alt_fault, @xmlrpc.MethodResponse::fault(4, "Too many parameters."))

  // Reject XML 1.0 illegal control chars on encode and decode
  assert_true(encode_value_fails(@xmlrpc.Value::string("bad\u{0000}nul")))
  assert_true(
    decode_value_fails("<value><string>bad\u{0000}nul</string></value>"),
  )

  // Reject mismatched root elements
  assert_true(
    decode_call_fails(
      "<methodResponse><params><param><value><i4>1</i4></value></param></params></methodResponse>",
    ),
  )
  assert_true(
    decode_response_fails(
      "<methodCall><methodName>ping</methodName></methodCall>",
    ),
  )
}

///|
test "Value query accessors and DateTime ordering" {
  let obj = @xmlrpc.Value::struct_({
    "items": @xmlrpc.Value::array([
      @xmlrpc.Value::int(10),
      @xmlrpc.Value::string("hi"),
    ]),
    "bin": @xmlrpc.Value::base64(b"abc"),
  })
  assert_true(obj.is_struct())
  assert_eq(obj.len(), Some(2))
  assert_eq(
    obj.get("items").bind(fn(v) { v.at(0) }),
    Some(@xmlrpc.Value::int(10)),
  )
  assert_eq(
    obj.get("items").bind(fn(v) { v.at(1) }),
    Some(@xmlrpc.Value::string("hi")),
  )
  assert_eq(obj.get("items").bind(fn(v) { v.at(2) }), None)
  assert_eq(obj.get("items").bind(fn(v) { v.at(-1) }), None)
  assert_eq(obj.get("missing"), None)
  assert_eq(obj.get("bin").bind(fn(v) { v.len() }), Some(3))
  assert_eq(@xmlrpc.Value::int(1).len(), None)

  let d1 = @xmlrpc.DateTime::new(2026, 12, 19, 10, 0, 0)
  let d2 = @xmlrpc.DateTime::new(2026, 12, 19, 10, 0, 1)
  let d3 = @xmlrpc.DateTime::new(2027, 1, 1, 0, 0, 0)
  assert_true(d1 < d2)
  assert_true(d2 < d3)
  assert_eq(Compare::compare(d1, d1), 0)
}

///|
test "pretty encode_call and encode_response round-trip" {
  let call = @xmlrpc.MethodCall::new("examples.inspect", [
    @xmlrpc.Value::struct_({
      "code": @xmlrpc.Value::int(7),
      "note": @xmlrpc.Value::string("  keep spaces  "),
    }),
  ])
  let pretty_call = @xmlrpc.encode_call_pretty(call)
  assert_true(
    pretty_call.contains("\n  <methodName>examples.inspect</methodName>\n"),
  )
  assert_eq(@xmlrpc.decode_call(pretty_call), call)

  let ok = @xmlrpc.MethodResponse::success(
    @xmlrpc.Value::array([
      @xmlrpc.Value::bool(true),
      @xmlrpc.Value::double(-2.5),
    ]),
  )
  let pretty_ok = @xmlrpc.encode_response_pretty(ok)
  assert_true(pretty_ok.contains("\n  <params>\n"))
  assert_eq(@xmlrpc.decode_response(pretty_ok), ok)

  let fault = @xmlrpc.MethodResponse::fault(404, "Not found")
  let pretty_fault = @xmlrpc.encode_response_pretty(fault)
  assert_true(pretty_fault.contains("\n  <fault>\n"))
  assert_eq(@xmlrpc.decode_response(pretty_fault), fault)
}

///|
test "deep nesting, full 256-byte base64, multilingual utf-8, and century leap years" {
  // 1. 40-level deep alternating array/struct round-trip
  let mut deep = @xmlrpc.Value::string("leaf & <core>")
  for i = 0; i < 20; i = i + 1 {
    deep = @xmlrpc.Value::struct_({ "n": deep })
    deep = @xmlrpc.Value::array([deep])
  }
  let deep_xml = @xmlrpc.encode_value(deep)
  assert_eq(@xmlrpc.decode_value(deep_xml), deep)

  // 2. Full 0x00..=0xFF byte range Base64 round-trip
  let all_bytes_arr : Array[Byte] = []
  for b = 0; b < 256; b = b + 1 {
    all_bytes_arr.push(b.to_byte())
  }
  let all_bytes = Bytes::from_array(all_bytes_arr)
  let b64_val = @xmlrpc.Value::base64(all_bytes)
  assert_eq(@xmlrpc.decode_value(@xmlrpc.encode_value(b64_val)), b64_val)

  // 3. Multilingual UTF-8 + ASCII punctuation + CR/LF round-trip
  let text = "ASCII !\"#$%&'()*+,-./:;<=>?@[\\]^_`{|}~ 中文 日本語 한국어 🚀\r\n\tline2"
  let str_val = @xmlrpc.Value::string(text)
  assert_eq(@xmlrpc.decode_value(@xmlrpc.encode_value(str_val)), str_val)

  // 4. Century leap-year rules: 2000 is leap, 1900 & 2100 are not
  assert_eq(
    @xmlrpc.decode_value(
      "<value><dateTime.iso8601>20000229T12:00:00</dateTime.iso8601></value>",
    ),
    @xmlrpc.Value::datetime(@xmlrpc.DateTime::new(2000, 2, 29, 12, 0, 0)),
  )
  assert_true(
    decode_value_fails(
      "<value><dateTime.iso8601>19000229T12:00:00</dateTime.iso8601></value>",
    ),
  )
  assert_true(
    decode_value_fails(
      "<value><dateTime.iso8601>21000229T12:00:00</dateTime.iso8601></value>",
    ),
  )
}

///|
test "MethodCall and MethodResponse OOP convenience methods" {
  let call = @xmlrpc.MethodCall::new("demo.echo", [@xmlrpc.Value::int(99)])
  let call_xml = call.to_xml()
  assert_eq(@xmlrpc.MethodCall::from_xml(call_xml), call)
  assert_eq(@xmlrpc.MethodCall::from_xml(call.to_pretty_xml()), call)

  let ok = @xmlrpc.MethodResponse::success(@xmlrpc.Value::string("ok"))
  assert_true(ok.is_success())
  assert_true(!ok.is_fault())
  assert_eq(ok.into_result(), Ok(@xmlrpc.Value::string("ok")))
  assert_eq(@xmlrpc.MethodResponse::from_xml(ok.to_xml()), ok)
  assert_eq(@xmlrpc.MethodResponse::from_xml(ok.to_pretty_xml()), ok)

  let err = @xmlrpc.MethodResponse::fault(500, "boom")
  assert_true(err.is_fault())
  assert_true(!err.is_success())
  assert_eq(err.into_result(), Err(@xmlrpc.Fault::new(500, "boom")))
  assert_eq(@xmlrpc.MethodResponse::from_xml(err.to_xml()), err)
}

///|
test "XML-RPC messages with XML 1.0 processing instructions and DOCTYPE entities" {
  let call_xml =
    #|<?xml version="1.0" encoding="UTF-8"?>
    #|<?xml-stylesheet type="text/xsl" href="rpc.xsl"?>
    #|<!DOCTYPE methodCall [<!ENTITY greeting "Hello &amp; XML-RPC">]>
    #|<methodCall>
    #|  <?pi before-name?>
    #|  <methodName>demo.echo</methodName>
    #|  <params>
    #|    <?pi inside-params?>
    #|    <param>
    #|      <value><?pi before-type?><string>&greeting;<?pi mid?>!</string><?pi after-type?></value>
    #|    </param>
    #|    <param>
    #|      <value><i4>4<?pi split?>2</i4></value>
    #|    </param>
    #|  </params>
    #|</methodCall>
    #|<?pi epilog?>
  let call = @xmlrpc.decode_call(call_xml)
  assert_eq(
    call,
    @xmlrpc.MethodCall::new("demo.echo", [
      @xmlrpc.Value::string("Hello & XML-RPC!"),
      @xmlrpc.Value::int(42),
    ]),
  )

  let resp_xml =
    #|<?xml version="1.0"?>
    #|<methodResponse>
    #|  <?pi resp-pi?>
    #|  <params><param><value>ok<?pi inline?>!</value></param></params>
    #|</methodResponse>
  let resp = @xmlrpc.decode_response(resp_xml)
  assert_eq(resp, @xmlrpc.MethodResponse::success(@xmlrpc.Value::string("ok!")))
}

///|
test "DateTime calendar arithmetic, unix seconds, weekday, and extended ISO 8601" {
  let epoch = @xmlrpc.DateTime::new(1970, 1, 1, 0, 0, 0)
  assert_eq(epoch.to_unix_seconds(), 0L)
  assert_eq(epoch.weekday(), @xmlrpc.Thursday)
  assert_eq(epoch.weekday().to_iso_number(), 4)
  assert_eq(epoch.weekday().short_name(), "Thu")
  assert_eq(epoch.day_of_year(), 1)
  assert_eq(@xmlrpc.DateTime::from_unix_seconds(0L), epoch)

  // Negative Unix timestamp (before 1970)
  let before = epoch.add_seconds(-1L)
  assert_eq(before, @xmlrpc.DateTime::new(1969, 12, 31, 23, 59, 59))
  assert_eq(before.weekday(), @xmlrpc.Wednesday)
  assert_eq(before.day_of_year(), 365)

  // Leap year arithmetic: 2024-02-28 + 1 day = 2024-02-29
  let feb28 = @xmlrpc.DateTime::new(2024, 2, 28, 12, 30, 45)
  let feb29 = feb28.add_days(1)
  assert_eq(feb29, @xmlrpc.DateTime::new(2024, 2, 29, 12, 30, 45))
  assert_true(feb29.is_leap_year())
  assert_eq(feb29.days_in_current_month(), 29)
  assert_eq(feb29.diff_seconds(feb28), 86400L)
  assert_eq(feb29.to_extended_iso8601(), "2024-02-29T12:30:45")
  assert_eq(@xmlrpc.DateTime::parse_extended("2024-02-29T12:30:45"), feb29)
  assert_eq(feb29.date_string(), "2024-02-29")
  assert_eq(feb29.time_string(), "12:30:45")
  assert_true(feb29.is_same_date(feb29.start_of_day()))
  assert_true(feb29.is_between(feb29.start_of_day(), feb29.end_of_day()))
}
