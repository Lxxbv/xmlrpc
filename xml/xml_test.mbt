///|
fn parse_fails(doc : String) -> Bool {
  try {
    let _ = @xml.parse_document(doc)
    false
  } catch {
    _ => true
  }
}

///|
test "parse simple xml document with declaration and comments" {
  let doc =
    #|<?xml version="1.0" encoding="UTF-8"?>
    #|<!-- leading comment -->
    #|<root>
    #|  <!-- inner comment -->
    #|  <item>hello &amp; &lt;world&gt; &quot;quoted&quot; &apos;single&apos;</item>
    #|  <empty/>
    #|</root>
    #|<!-- trailing comment -->
  let root = @xml.parse_document(doc)
  assert_eq(root.name, "root")
  let elems = root.child_elements_strict().unwrap()
  assert_eq(elems.length(), 2)
  assert_eq(elems[0].name, "item")
  assert_eq(elems[0].text_only(), Some("hello & <world> \"quoted\" 'single'"))
  assert_eq(elems[1].name, "empty")
  assert_eq(elems[1].text_only(), Some(""))
}

///|
test "parse decimal and hexadecimal character references" {
  let doc = "<msg>&#65;&#x42;&#x4E2D;&#25991;&#x1F600;&#13;&#10;</msg>"
  let root = @xml.parse_document(doc)
  assert_eq(root.text_only(), Some("AB中文😀\r\n"))
}

///|
test "escape_text and round-trip with CR and special chars" {
  let raw = "a < b & c > d\r\nline2"
  let escaped = @xml.escape_text(raw)
  assert_eq(escaped, "a &lt; b &amp; c &gt; d&#13;\nline2")
  let parsed = @xml.parse_document("<v>" + escaped + "</v>")
  assert_eq(parsed.text_only(), Some("a < b & c > d\r\nline2"))
}

///|
test "reject malformed xml inputs" {
  // Unclosed tag
  assert_true(parse_fails("<root><child></root>"))
  // Mismatched tag
  assert_true(parse_fails("<a></b>"))
  // Missing closing tag
  assert_true(parse_fails("<a>hello"))
  // Unknown entity
  assert_true(parse_fails("<a>&unknown;</a>"))
  // Unterminated entity
  assert_true(parse_fails("<a>&amp</a>"))
  // Bare ampersand
  assert_true(parse_fails("<a>a & b</a>"))
  // Invalid char refs: NUL, surrogate, out of range, empty, uppercase X
  assert_true(parse_fails("<a>&#0;</a>"))
  assert_true(parse_fails("<a>&#xD800;</a>"))
  assert_true(parse_fails("<a>&#x110000;</a>"))
  assert_true(parse_fails("<a>&#;</a>"))
  assert_true(parse_fails("<a>&#x;</a>"))
  assert_true(parse_fails("<a>&#X41;</a>"))
  // Trailing content / multiple roots
  assert_true(parse_fails("<a/><b/>"))
  assert_true(parse_fails("<a/>extra"))
  // Empty document
  assert_true(parse_fails("   "))
  // Illegal -- in comment
  assert_true(parse_fails("<!-- a -- b --><a/>"))
  // Unterminated comment
  assert_true(parse_fails("<!-- nope<a/>"))
  // Bad declaration
  assert_true(parse_fails("<?xml encoding=\"UTF-8\"?><a/>"))
}

///|
test "XML 1.0 processing instructions in prolog, elements, and epilog" {
  let doc =
    #|<?xml version="1.0" encoding="UTF-8"?>
    #|<?xml-stylesheet type="text/xsl" href="style.xsl"?>
    #|<?prolog-pi key="val"?>
    #|<root>
    #|  <?inner-pi?>
    #|  <item>hello<?mid-pi some data?>world</item>
    #|</root>
    #|<?epilog-pi done?>
  let root = @xml.parse_document(doc)
  assert_eq(root.name, "root")
  let elems = root.child_elements_strict().unwrap()
  assert_eq(elems.length(), 1)
  assert_eq(elems[0].text_only(), Some("helloworld"))

  // Leading <?xml-stylesheet ...?> without XMLDecl is a valid PI
  let styled = @xml.parse_document("<?xml-stylesheet href=\"a\"?><root/>")
  assert_eq(styled.name, "root")

  // Reject reserved xml PI targets and malformed PIs
  assert_true(parse_fails("<?XML version=\"1.0\"?><root/>"))
  assert_true(parse_fails("<root><?xml version=\"1.0\"?></root>"))
  assert_true(parse_fails("<root><?pi-unclosed</root>"))
  assert_true(parse_fails("<root><?pi\u{0000}?></root>"))
}

///|
test "XML 1.0 DOCTYPE, internal entities, and XXE/cycle/duplicate-attr protection" {
  // Valid DOCTYPE with internal general entity
  let doc = "<!DOCTYPE root [<!ENTITY greet \"hello &amp; world\">]><root>&greet;</root>"
  let root = @xml.parse_document(doc)
  assert_eq(root.text_only(), Some("hello & world"))

  // Valid DOCTYPE without internal subset
  let simple_dt = @xml.parse_document("<!DOCTYPE root><root>ok</root>")
  assert_eq(simple_dt.text_only(), Some("ok"))

  // External SYSTEM entity cannot be expanded (XXE safe)
  assert_true(
    parse_fails(
      "<!DOCTYPE foo [<!ENTITY xxe SYSTEM \"file:///etc/passwd\">]><root>&xxe;</root>",
    ),
  )
  // Recursive entity cycle rejected
  assert_true(
    parse_fails(
      "<!DOCTYPE foo [<!ENTITY a \"&b;\"><!ENTITY b \"&a;\">]><root>&a;</root>",
    ),
  )
  // Duplicate attribute rejected per XML 1.0 WFC
  assert_true(parse_fails("<root a=\"1\" a=\"2\"/>"))
  // Invalid standalone / raw NUL rejected
  assert_true(
    parse_fails("<?xml version=\"1.0\" standalone=\"maybe\"?><root/>"),
  )
  assert_true(parse_fails("<root>\u{0000}</root>"))
}

///|
test "xml compact and pretty serializer round-trip" {
  let doc = @xml.XmlElement::new("methodCall", [
    @xml.XmlNode::Element(
      @xml.XmlElement::new("methodName", [@xml.XmlNode::Text("demo.echo")]),
    ),
    @xml.XmlNode::Element(
      @xml.XmlElement::new("params", [
        @xml.XmlNode::Element(
          @xml.XmlElement::new("param", [
            @xml.XmlNode::Element(
              @xml.XmlElement::new("value", [
                @xml.XmlNode::Element(
                  @xml.XmlElement::new("string", [
                    @xml.XmlNode::Text("a < b & c"),
                  ]),
                ),
              ]),
            ),
          ]),
        ),
      ]),
    ),
  ])
  let compact = doc.to_xml_string()
  assert_eq(
    compact, "<methodCall><methodName>demo.echo</methodName><params><param><value><string>a &lt; b &amp; c</string></value></param></params></methodCall>",
  )
  let reparsed_compact = @xml.parse_document(compact)
  assert_eq(reparsed_compact, doc)

  let pretty = doc.to_pretty_xml(indent=2)
  assert_true(pretty.contains("\n  <methodName>demo.echo</methodName>\n"))
  let reparsed_pretty = @xml.parse_document(pretty)
  assert_eq(reparsed_pretty.name, "methodCall")
}

///|
test "reject XML nesting deeper than limit without panicking" {
  let buf = StringBuilder()
  for i = 0; i < 270; i = i + 1 {
    buf.write_string("<a>")
  }
  for i = 0; i < 270; i = i + 1 {
    buf.write_string("</a>")
  }
  assert_true(parse_fails(buf.to_string()))
}

///|
test "XML 1.0 EncName, XMLDecl placement/order, CDATA preservation, and closing tag whitespace" {
  // Valid EncName values and closing tag trailing whitespace
  let ok1 = @xml.parse_document(
    "<?xml version=\"1.0\" encoding=\"ISO-8859-1\" standalone=\"yes\"?><root>ok</root   >",
  )
  assert_eq(ok1.text_only(), Some("ok"))

  // CDATA preserves markup and entity-like text literally
  let cdata = @xml.parse_document("<root><![CDATA[<tag> &amp; &#65;]]></root>")
  assert_eq(cdata.text_only(), Some("<tag> &amp; &#65;"))

  // Reject invalid EncName per XML 1.0 Production [81]
  assert_true(parse_fails("<?xml version=\"1.0\" encoding=\"123\"?><root/>"))
  assert_true(parse_fails("<?xml version=\"1.0\" encoding=\"UTF 8\"?><root/>"))
  // Reject whitespace before XMLDecl per XML 1.0 Production [22]
  assert_true(parse_fails(" <?xml version=\"1.0\"?><root/>"))
  // Reject standalone before encoding per XML 1.0 Production [23]
  assert_true(
    parse_fails(
      "<?xml version=\"1.0\" standalone=\"yes\" encoding=\"UTF-8\"?><root/>",
    ),
  )
}

///|
test "XML lexer spans, C14N canonicalization, and DOM path queries" {
  let doc =
    #|<?xml version="1.0" encoding="UTF-8"?>
    #|<!-- note -->
    #|<methodCall>
    #|  <?pi hint?>
    #|  <methodName>math.add</methodName>
    #|  <params>
    #|    <param><value><i4>10</i4></value></param>
    #|    <param><value><i4>20</i4></value></param>
    #|  </params>
    #|</methodCall>
  let tokens = @xml.tokenize(doc)
  let summary = @xml.summarize_tokens(tokens)
  assert_eq(summary.comments, 1)
  assert_eq(summary.processing_instructions, 1)
  assert_true(summary.start_tags >= 7)
  assert_eq(summary.start_tags, summary.end_tags)

  // C14N equivalence ignoring comments, PIs, and formatting
  let compact = "<methodCall><methodName>math.add</methodName><params><param><value><i4>10</i4></value></param><param><value><i4>20</i4></value></param></params></methodCall>"
  assert_true(@xml.xml_equivalent(doc, compact))
  assert_eq(@xml.canonicalize_document("<empty/>"), "<empty></empty>")

  // DOM path query and stats
  let root = @xml.parse_document(doc)
  let ints = root.select_path("params/param/value/i4")
  assert_eq(ints.length(), 2)
  assert_eq(ints[0].text_only(), Some("10"))
  assert_eq(ints[1].text_only(), Some("20"))
  assert_eq(
    root.select_first("methodName").bind(fn(e) { e.text_only() }),
    Some("math.add"),
  )
  let st = root.stats()
  assert_eq(st.element_count, 9)
  assert_eq(st.max_depth, 5)
}
