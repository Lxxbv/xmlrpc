///|
test "schema validation catches nested type, range, enum, and missing field errors" {
  let user_spec = @schema.TypeSpec::struct_of([
    @schema.FieldSpec::required("name", @schema.TypeSpec::non_empty_string()),
    @schema.FieldSpec::required("age", @schema.TypeSpec::int_range(0, 150)),
    @schema.FieldSpec::required(
      "role",
      @schema.TypeSpec::string_enum(["admin", "member"]),
    ),
    @schema.FieldSpec::optional(
      "tags",
      @schema.TypeSpec::array_of(@schema.TypeSpec::non_empty_string()),
    ),
  ])
  let svc = @schema.ServiceSchema::new("UsersAPI", "1.0.0")
  svc.add_method(
    @schema.MethodSignature::new(
      "users.create",
      [@schema.ParamSpec::new("user", user_spec)],
      @schema.TypeSpec::int(),
      description="Create a user record",
    ),
  )

  // Valid call
  let ok_call = @xmlrpc.MethodCall::new("users.create", [
    @xmlrpc.Value::struct_({
      "name": @xmlrpc.Value::string("Alice"),
      "age": @xmlrpc.Value::int(30),
      "role": @xmlrpc.Value::string("admin"),
      "tags": @xmlrpc.Value::array([@xmlrpc.Value::string("core")]),
    }),
  ])
  assert_true(@schema.validate_call(ok_call, svc).is_valid())

  // Invalid call: age out of range, bad enum, extra field
  let bad_call = @xmlrpc.MethodCall::new("users.create", [
    @xmlrpc.Value::struct_({
      "name": @xmlrpc.Value::string(""),
      "age": @xmlrpc.Value::int(200),
      "role": @xmlrpc.Value::string("guest"),
      "extra": @xmlrpc.Value::bool(true),
    }),
  ])
  let rep = @schema.validate_call(bad_call, svc)
  assert_true(!rep.is_valid())
  assert_eq(rep.issues.length(), 4)
}

///|
test "schema docgen and breaking change diff" {
  let v1 = @schema.ServiceSchema::new("Orders", "1.0.0")
  v1.add_method(
    @schema.MethodSignature::new(
      "orders.get",
      [@schema.ParamSpec::new("id", @schema.TypeSpec::int())],
      @schema.TypeSpec::struct_of([
        @schema.FieldSpec::required("id", @schema.TypeSpec::int()),
        @schema.FieldSpec::required("status", @schema.TypeSpec::string()),
      ]),
    ),
  )
  let md = @schema.generate_markdown_doc(v1)
  assert_true(md.contains("# Orders (v1.0.0)"))
  assert_true(md.contains("orders.get"))
  assert_true(md.contains("<methodCall>"))
  let idl = @schema.generate_idl_summary(v1)
  assert_true(idl.contains("method orders.get(id: i4)"))

  // v2 adds an optional response field and a new method => backward compatible
  let v2 = @schema.ServiceSchema::new("Orders", "1.1.0")
  v2.add_method(
    @schema.MethodSignature::new(
      "orders.get",
      [@schema.ParamSpec::new("id", @schema.TypeSpec::int())],
      @schema.TypeSpec::struct_of([
        @schema.FieldSpec::required("id", @schema.TypeSpec::int()),
        @schema.FieldSpec::required("status", @schema.TypeSpec::string()),
        @schema.FieldSpec::optional("note", @schema.TypeSpec::string()),
      ]),
    ),
  )
  v2.add_method(
    @schema.MethodSignature::new("orders.ping", [], @schema.TypeSpec::bool()),
  )
  let d12 = @schema.diff_schemas(v1, v2)
  assert_true(d12.is_backward_compatible())

  // v3 removes orders.get => breaking
  let v3 = @schema.ServiceSchema::new("Orders", "2.0.0")
  let d23 = @schema.diff_schemas(v2, v3)
  assert_true(!d23.is_backward_compatible())
  assert_eq(d23.breaking_count(), 2)
}

///|
test "parse_idl round-trips with generate_idl_summary and validates calls" {
  let idl =
    #|// Sample XML-RPC Service IDL
    #|service Inventory version "2.1.0" {
    #|  /* Query item details */
    #|  method items.get(id: i4, tags: array<string>) -> struct{ name: string, price: double, note?: string };
    #|  method items.ping() -> boolean | i4;
    #|}
  let parsed = @schema.parse_idl(idl)
  assert_eq(parsed.service_name, "Inventory")
  assert_eq(parsed.version, "2.1.0")
  assert_eq(parsed.methods.length(), 2)

  let call = @xmlrpc.MethodCall::new("items.get", [
    @xmlrpc.Value::int(7),
    @xmlrpc.Value::array([@xmlrpc.Value::string("new")]),
  ])
  assert_true(@schema.validate_call(call, parsed).is_valid())
  let summary = @schema.generate_idl_summary(parsed)
  assert_true(summary.contains("service Inventory version \"2.1.0\""))
}
