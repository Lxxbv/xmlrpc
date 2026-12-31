///|
test "codegen produces MoonBit client/server stubs, Python scripts, and curl commands" {
  let svc = @schema.ServiceSchema::new("Calc", "1.0.0")
  svc.add_method(
    @schema.MethodSignature::new(
      "math.add",
      [
        @schema.ParamSpec::new("a", @schema.TypeSpec::int()),
        @schema.ParamSpec::new("b", @schema.TypeSpec::int()),
      ],
      @schema.TypeSpec::int(),
      description="Add two 32-bit integers",
    ),
  )

  let mbt_client = @codegen.generate_moonbit_client(svc)
  assert_true(mbt_client.contains("pub struct CalcClient"))
  assert_true(mbt_client.contains("pub fn CalcClient::math_add"))
  assert_true(mbt_client.contains("@xmlrpc.Value::int(a)"))

  let mbt_server = @codegen.generate_moonbit_server_stub(svc)
  assert_true(mbt_server.contains("pub fn register_Calc"))
  assert_true(mbt_server.contains("@rpc.expect_int(params, 0)"))

  let py_client = @codegen.generate_python_client_script(svc)
  assert_true(py_client.contains("xmlrpc.client.ServerProxy"))
  assert_true(py_client.contains("math.add"))

  let py_srv = @codegen.generate_python_mock_server(svc)
  assert_true(py_srv.contains("SimpleXMLRPCServer"))
  assert_true(py_srv.contains("register_function"))

  let curl = @codegen.generate_schema_curl_cheatsheet(svc)
  assert_true(curl.contains("curl -i -X POST"))
  assert_true(curl.contains("Content-Type: text/xml"))
}
