///|
/// Fluent builder for constructing XML-RPC `<struct>` values.
pub struct StructBuilder {
  fields : Map[String, @xmlrpc.Value]
}

///|
pub fn StructBuilder::new() -> StructBuilder {
  { fields: Map([]), }
}

///|
pub fn StructBuilder::int(
  self : StructBuilder,
  key : String,
  v : Int32,
) -> StructBuilder {
  self.fields.set(key, @xmlrpc.Value::int(v))
  self
}

///|
pub fn StructBuilder::bool(
  self : StructBuilder,
  key : String,
  v : Bool,
) -> StructBuilder {
  self.fields.set(key, @xmlrpc.Value::bool(v))
  self
}

///|
pub fn StructBuilder::string(
  self : StructBuilder,
  key : String,
  v : String,
) -> StructBuilder {
  self.fields.set(key, @xmlrpc.Value::string(v))
  self
}

///|
pub fn StructBuilder::double(
  self : StructBuilder,
  key : String,
  v : Double,
) -> StructBuilder {
  self.fields.set(key, @xmlrpc.Value::double(v))
  self
}

///|
pub fn StructBuilder::datetime(
  self : StructBuilder,
  key : String,
  v : @xmlrpc.DateTime,
) -> StructBuilder {
  self.fields.set(key, @xmlrpc.Value::datetime(v))
  self
}

///|
pub fn StructBuilder::base64(
  self : StructBuilder,
  key : String,
  v : Bytes,
) -> StructBuilder {
  self.fields.set(key, @xmlrpc.Value::base64(v))
  self
}

///|
pub fn StructBuilder::value(
  self : StructBuilder,
  key : String,
  v : @xmlrpc.Value,
) -> StructBuilder {
  self.fields.set(key, v)
  self
}

///|
pub fn StructBuilder::build(self : StructBuilder) -> @xmlrpc.Value {
  @xmlrpc.Value::struct_(self.fields)
}

///|
/// Fluent builder for constructing XML-RPC `<array>` values.
pub struct ArrayBuilder {
  items : Array[@xmlrpc.Value]
}

///|
pub fn ArrayBuilder::new() -> ArrayBuilder {
  { items: [], }
}

///|
pub fn ArrayBuilder::int(self : ArrayBuilder, v : Int32) -> ArrayBuilder {
  self.items.push(@xmlrpc.Value::int(v))
  self
}

///|
pub fn ArrayBuilder::bool(self : ArrayBuilder, v : Bool) -> ArrayBuilder {
  self.items.push(@xmlrpc.Value::bool(v))
  self
}

///|
pub fn ArrayBuilder::string(self : ArrayBuilder, v : String) -> ArrayBuilder {
  self.items.push(@xmlrpc.Value::string(v))
  self
}

///|
pub fn ArrayBuilder::double(self : ArrayBuilder, v : Double) -> ArrayBuilder {
  self.items.push(@xmlrpc.Value::double(v))
  self
}

///|
pub fn ArrayBuilder::value(
  self : ArrayBuilder,
  v : @xmlrpc.Value,
) -> ArrayBuilder {
  self.items.push(v)
  self
}

///|
pub fn ArrayBuilder::build(self : ArrayBuilder) -> @xmlrpc.Value {
  @xmlrpc.Value::array(self.items)
}

///|
/// Fluent builder for constructing an XML-RPC `MethodCall`.
pub struct CallBuilder {
  method_name : String
  params : Array[@xmlrpc.Value]
}

///|
pub fn CallBuilder::new(method_name : String) -> CallBuilder {
  { method_name, params: [], }
}

///|
pub fn CallBuilder::int(self : CallBuilder, v : Int32) -> CallBuilder {
  self.params.push(@xmlrpc.Value::int(v))
  self
}

///|
pub fn CallBuilder::bool(self : CallBuilder, v : Bool) -> CallBuilder {
  self.params.push(@xmlrpc.Value::bool(v))
  self
}

///|
pub fn CallBuilder::string(self : CallBuilder, v : String) -> CallBuilder {
  self.params.push(@xmlrpc.Value::string(v))
  self
}

///|
pub fn CallBuilder::double(self : CallBuilder, v : Double) -> CallBuilder {
  self.params.push(@xmlrpc.Value::double(v))
  self
}

///|
pub fn CallBuilder::value(self : CallBuilder, v : @xmlrpc.Value) -> CallBuilder {
  self.params.push(v)
  self
}

///|
pub fn CallBuilder::build(self : CallBuilder) -> @xmlrpc.MethodCall {
  @xmlrpc.MethodCall::new(self.method_name, self.params)
}

///|
/// Strongly-typed reader over an XML-RPC `<struct>` map, producing standardized
/// `FAULT_INVALID_PARAMS (-32602)` faults with exact field names on mismatch.
pub struct StructReader {
  map : Map[String, @xmlrpc.Value]
}

///|
pub fn StructReader::from_value(
  v : @xmlrpc.Value,
) -> Result[StructReader, @xmlrpc.Fault] {
  match v.as_struct() {
    Some(map) => Ok({ map, })
    None =>
      Err(@xmlrpc.Fault::new(FAULT_INVALID_PARAMS, "expected a <struct> value"))
  }
}

///|
pub fn StructReader::req_int(
  self : StructReader,
  key : String,
) -> Result[Int32, @xmlrpc.Fault] {
  match self.map.get(key) {
    Some(v) =>
      match v.as_int() {
        Some(n) => Ok(n)
        None =>
          Err(
            @xmlrpc.Fault::new(
              FAULT_INVALID_PARAMS,
              "struct field '\{key}' must be an integer",
            ),
          )
      }
    None =>
      Err(
        @xmlrpc.Fault::new(
          FAULT_INVALID_PARAMS,
          "missing required struct field '\{key}'",
        ),
      )
  }
}

///|
pub fn StructReader::opt_int(
  self : StructReader,
  key : String,
) -> Result[Int32?, @xmlrpc.Fault] {
  match self.map.get(key) {
    None => Ok(None)
    Some(v) =>
      match v.as_int() {
        Some(n) => Ok(Some(n))
        None =>
          Err(
            @xmlrpc.Fault::new(
              FAULT_INVALID_PARAMS,
              "struct field '\{key}' must be an integer",
            ),
          )
      }
  }
}

///|
pub fn StructReader::req_string(
  self : StructReader,
  key : String,
) -> Result[String, @xmlrpc.Fault] {
  match self.map.get(key) {
    Some(v) =>
      match v.as_string() {
        Some(s) => Ok(s)
        None =>
          Err(
            @xmlrpc.Fault::new(
              FAULT_INVALID_PARAMS,
              "struct field '\{key}' must be a string",
            ),
          )
      }
    None =>
      Err(
        @xmlrpc.Fault::new(
          FAULT_INVALID_PARAMS,
          "missing required struct field '\{key}'",
        ),
      )
  }
}

///|
pub fn StructReader::opt_string(
  self : StructReader,
  key : String,
) -> Result[String?, @xmlrpc.Fault] {
  match self.map.get(key) {
    None => Ok(None)
    Some(v) =>
      match v.as_string() {
        Some(s) => Ok(Some(s))
        None =>
          Err(
            @xmlrpc.Fault::new(
              FAULT_INVALID_PARAMS,
              "struct field '\{key}' must be a string",
            ),
          )
      }
  }
}

///|
pub fn StructReader::req_bool(
  self : StructReader,
  key : String,
) -> Result[Bool, @xmlrpc.Fault] {
  match self.map.get(key) {
    Some(v) =>
      match v.as_bool() {
        Some(b) => Ok(b)
        None =>
          Err(
            @xmlrpc.Fault::new(
              FAULT_INVALID_PARAMS,
              "struct field '\{key}' must be a boolean",
            ),
          )
      }
    None =>
      Err(
        @xmlrpc.Fault::new(
          FAULT_INVALID_PARAMS,
          "missing required struct field '\{key}'",
        ),
      )
  }
}

///|
pub fn StructReader::req_double(
  self : StructReader,
  key : String,
) -> Result[Double, @xmlrpc.Fault] {
  match self.map.get(key) {
    Some(v) =>
      match v.as_double() {
        Some(d) => Ok(d)
        None =>
          Err(
            @xmlrpc.Fault::new(
              FAULT_INVALID_PARAMS,
              "struct field '\{key}' must be a double",
            ),
          )
      }
    None =>
      Err(
        @xmlrpc.Fault::new(
          FAULT_INVALID_PARAMS,
          "missing required struct field '\{key}'",
        ),
      )
  }
}
