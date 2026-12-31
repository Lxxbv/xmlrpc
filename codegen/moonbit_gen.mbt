///|
fn sanitize_ident(name : String) -> String {
  let buf = StringBuilder()
  for c in name {
    if (c >= 'A' && c <= 'Z') ||
      (c >= 'a' && c <= 'z') ||
      (c >= '0' && c <= '9') ||
      c == '_' {
      buf.write_char(c)
    } else {
      buf.write_char('_')
    }
  }
  let res = buf.to_string()
  if res.length() == 0 {
    "fn_unnamed"
  } else {
    res
  }
}

///|
fn moonbit_type_of(spec : @schema.TypeSpec) -> String {
  match spec {
    TInt(_) => "Int"
    TBool => "Bool"
    TString(_) => "String"
    TDouble(_) => "Double"
    TDateTime => "@xmlrpc.DateTime"
    TBase64(_) => "Bytes"
    TArray(_, _) => "Array[@xmlrpc.Value]"
    TTuple(_) => "Array[@xmlrpc.Value]"
    TStruct(_, _) => "Map[String, @xmlrpc.Value]"
    TAny | TOneOf(_) => "@xmlrpc.Value"
  }
}

///|
fn moonbit_wrap_expr(var_name : String, spec : @schema.TypeSpec) -> String {
  match spec {
    TInt(_) => "@xmlrpc.Value::int(\{var_name})"
    TBool => "@xmlrpc.Value::bool(\{var_name})"
    TString(_) => "@xmlrpc.Value::string(\{var_name})"
    TDouble(_) => "@xmlrpc.Value::double(\{var_name})"
    TDateTime => "@xmlrpc.Value::datetime(\{var_name})"
    TBase64(_) => "@xmlrpc.Value::base64(\{var_name})"
    TArray(_, _) | TTuple(_) => "@xmlrpc.Value::array(\{var_name})"
    TStruct(_, _) => "@xmlrpc.Value::struct_(\{var_name})"
    TAny | TOneOf(_) => var_name
  }
}

///|
fn moonbit_unwrap_expr(var_name : String, spec : @schema.TypeSpec) -> String {
  match spec {
    TInt(_) =>
      "match \{var_name}.as_int() { Some(v) => v; None => raise @rpc.TransportError(\"expected i4 return value\") }"
    TBool =>
      "match \{var_name}.as_bool() { Some(v) => v; None => raise @rpc.TransportError(\"expected boolean return value\") }"
    TString(_) =>
      "match \{var_name}.as_string() { Some(v) => v; None => raise @rpc.TransportError(\"expected string return value\") }"
    TDouble(_) =>
      "match \{var_name}.as_double() { Some(v) => v; None => raise @rpc.TransportError(\"expected double return value\") }"
    TDateTime =>
      "match \{var_name}.as_datetime() { Some(v) => v; None => raise @rpc.TransportError(\"expected dateTime return value\") }"
    TBase64(_) =>
      "match \{var_name}.as_base64() { Some(v) => v; None => raise @rpc.TransportError(\"expected base64 return value\") }"
    TArray(_, _) | TTuple(_) =>
      "match \{var_name}.as_array() { Some(v) => v; None => raise @rpc.TransportError(\"expected array return value\") }"
    TStruct(_, _) =>
      "match \{var_name}.as_struct() { Some(v) => v; None => raise @rpc.TransportError(\"expected struct return value\") }"
    TAny | TOneOf(_) => var_name
  }
}

///|
fn moonbit_expect_helper(spec : @schema.TypeSpec) -> String {
  match spec {
    TInt(_) => "@rpc.expect_int"
    TBool => "@rpc.expect_bool"
    TString(_) => "@rpc.expect_string"
    TDouble(_) => "@rpc.expect_double"
    TDateTime => "@rpc.expect_datetime"
    TBase64(_) => "@rpc.expect_base64"
    TArray(_, _) | TTuple(_) => "@rpc.expect_array"
    TStruct(_, _) => "@rpc.expect_struct"
    TAny | TOneOf(_) => ""
  }
}

///|
/// Generate strongly-typed MoonBit client stub source code from a `ServiceSchema`.
pub fn generate_moonbit_client(schema : @schema.ServiceSchema) -> String {
  let type_name = sanitize_ident(schema.service_name) + "Client"
  let buf = StringBuilder()
  buf.write_string(
    "// Auto-generated MoonBit XML-RPC client for \{schema.service_name} v\{schema.version}\n\n",
  )
  buf.write_string(
    "///|\npub struct \{type_name} {\n  client : @rpc.Client\n}\n\n",
  )
  buf.write_string(
    "///|\npub fn \{type_name}::new(client : @rpc.Client) -> \{type_name} {\n  { client, }\n}\n\n",
  )
  for m in schema.methods {
    let fn_name = sanitize_ident(m.name)
    let ret_ty = moonbit_type_of(m.returns)
    buf.write_string("///|\n")
    if m.description.length() > 0 {
      buf.write_string("/// \{m.description}\n")
    }
    buf.write_string(
      "pub fn \{type_name}::\{fn_name}(\n  self : \{type_name},\n",
    )
    for p in m.params {
      let pn = sanitize_ident(p.name)
      let pt = moonbit_type_of(p.param_type)
      buf.write_string("  \{pn} : \{pt},\n")
    }
    buf.write_string(") -> \{ret_ty} raise @rpc.ClientError {\n")
    buf.write_string("  let raw = self.client.call(\"\{m.name}\", [\n")
    for p in m.params {
      let pn = sanitize_ident(p.name)
      buf.write_string("    \{moonbit_wrap_expr(pn, p.param_type)},\n")
    }
    buf.write_string("  ])\n")
    let unwrap_code = moonbit_unwrap_expr("raw", m.returns)
    buf.write_string("  \{unwrap_code}\n")
    buf.write_string("}\n\n")
  }
  buf.to_string()
}

///|
/// Generate a MoonBit server registration skeleton from a `ServiceSchema`.
pub fn generate_moonbit_server_stub(schema : @schema.ServiceSchema) -> String {
  let fn_prefix = sanitize_ident(schema.service_name)
  let buf = StringBuilder()
  buf.write_string(
    "// Auto-generated MoonBit XML-RPC server skeleton for \{schema.service_name} v\{schema.version}\n\n",
  )
  buf.write_string(
    "///|\npub fn register_\{fn_prefix}(dispatcher : @rpc.Dispatcher) -> Unit raise @xmlrpc.XmlRpcError {\n",
  )
  for m in schema.methods {
    buf.write_string(
      "  dispatcher.register_value(\"\{m.name}\", fn(params) {\n",
    )
    buf.write_string(
      "    match @rpc.expect_arity(params, \{m.params.length()}) {\n      Err(f) => return Err(f)\n      Ok(_) => ()\n    }\n",
    )
    for i = 0; i < m.params.length(); i = i + 1 {
      let p = m.params[i]
      let pn = sanitize_ident(p.name)
      let helper = moonbit_expect_helper(p.param_type)
      if helper.length() > 0 {
        buf.write_string(
          "    let _\{pn} = match \{helper}(params, \{i}) {\n      Ok(v) => v\n      Err(f) => return Err(f)\n    }\n",
        )
      } else {
        buf.write_string("    let _\{pn} = params[\{i}]\n")
      }
    }
    buf.write_string("    // TODO: implement business logic for \{m.name}\n")
    buf.write_string(
      "    Err(@xmlrpc.Fault::new(@rpc.FAULT_INTERNAL_ERROR, \"not implemented: \{m.name}\"))\n",
    )
    buf.write_string("  })\n")
  }
  buf.write_string("}\n")
  buf.to_string()
}
