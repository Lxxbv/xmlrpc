///|
test "semantic diff across values, calls, and responses" {
  let a = @xmlrpc.Value::struct_({
    "x": @xmlrpc.Value::int(1),
    "y": @xmlrpc.Value::string("old"),
    "z": @xmlrpc.Value::bool(true),
  })
  let b = @xmlrpc.Value::struct_({
    "x": @xmlrpc.Value::int(1),
    "y": @xmlrpc.Value::string("new"),
    "w": @xmlrpc.Value::double(2.5),
  })
  let rep = @inspect.diff_values(a, b)
  assert_true(!rep.is_equal())
  assert_eq(rep.entries.length(), 3)
  assert_true(rep.format().contains("$.y"))

  let c1 = @xmlrpc.MethodCall::new("a.b", [a])
  let c2 = @xmlrpc.MethodCall::new("a.b", [a])
  assert_true(@inspect.diff_calls(c1, c2).is_equal())
}

///|
test "audit_xml_message and order-independent semantic fingerprints" {
  let xml1 =
    #|<?xml version="1.0"?>
    #|<!-- audit test -->
    #|<methodCall>
    #|  <?pi hint?>
    #|  <methodName>demo.check</methodName>
    #|  <params><param><value><struct>
    #|    <member><name>a</name><value><int>1</int></value></member>
    #|    <member><name>b</name><value>two</value></member>
    #|  </struct></value></param></params>
    #|</methodCall>
  let xml2 =
    #|<methodCall><methodName>demo.check</methodName><params><param><value><struct><member><name>b</name><value><string>two</string></value></member><member><name>a</name><value><i4>1</i4></value></member></struct></value></param></params></methodCall>

  let audit = @inspect.audit_xml_message(xml1)
  assert_true(audit.valid_xmlrpc)
  assert_eq(audit.root_kind, "methodCall")
  assert_true(audit.notes.length() >= 4)

  let c1 = @xmlrpc.decode_call(xml1)
  let c2 = @xmlrpc.decode_call(xml2)
  assert_eq(@inspect.fingerprint_call(c1), @inspect.fingerprint_call(c2))
  assert_eq(@inspect.canonicalize_call(xml1), @inspect.canonicalize_call(xml2))
}

///|
test "format_wire_report and compare_call_wire" {
  let xml1 = "<methodCall><methodName>ping</methodName><params><param><value><int>7</int></value></param></params></methodCall>"
  let xml2 = "<methodCall><methodName>ping</methodName><params><param><value><i4>7</i4></value></param></params></methodCall>"
  let rep = @inspect.format_wire_report(xml1)
  assert_true(rep.contains("Valid XML-RPC: YES"))
  assert_true(rep.contains("Method Name  : ping"))
  let cmp = @inspect.compare_call_wire(xml1, xml2)
  assert_true(cmp.contains("IDENTICAL"))
}
