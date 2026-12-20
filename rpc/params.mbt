///|
/// Verify that an incoming XML-RPC parameter list has exactly `expected` arguments.
/// Returns a standard `FAULT_INVALID_PARAMS` fault on mismatch.
pub fn expect_arity(
  params : Array[@xmlrpc.Value],
  expected : Int32,
) -> Result[Unit, @xmlrpc.Fault] {
  if params.length() != expected {
    Err(
      @xmlrpc.Fault::new(
        FAULT_INVALID_PARAMS,
        "expected \{expected} parameter(s), got \{params.length()}",
      ),
    )
  } else {
    Ok(())
  }
}

///|
fn param_at(
  params : Array[@xmlrpc.Value],
  index : Int32,
) -> Result[@xmlrpc.Value, @xmlrpc.Fault] {
  if index < 0 || index >= params.length() {
    Err(
      @xmlrpc.Fault::new(
        FAULT_INVALID_PARAMS,
        "missing parameter at index \{index}",
      ),
    )
  } else {
    Ok(params[index])
  }
}

///|
pub fn expect_int(
  params : Array[@xmlrpc.Value],
  index : Int32,
) -> Result[Int32, @xmlrpc.Fault] {
  match param_at(params, index) {
    Ok(v) =>
      match v.as_int() {
        Some(n) => Ok(n)
        None =>
          Err(
            @xmlrpc.Fault::new(
              FAULT_INVALID_PARAMS,
              "parameter \{index} must be an integer",
            ),
          )
      }
    Err(f) => Err(f)
  }
}

///|
pub fn expect_bool(
  params : Array[@xmlrpc.Value],
  index : Int32,
) -> Result[Bool, @xmlrpc.Fault] {
  match param_at(params, index) {
    Ok(v) =>
      match v.as_bool() {
        Some(b) => Ok(b)
        None =>
          Err(
            @xmlrpc.Fault::new(
              FAULT_INVALID_PARAMS,
              "parameter \{index} must be a boolean",
            ),
          )
      }
    Err(f) => Err(f)
  }
}

///|
pub fn expect_string(
  params : Array[@xmlrpc.Value],
  index : Int32,
) -> Result[String, @xmlrpc.Fault] {
  match param_at(params, index) {
    Ok(v) =>
      match v.as_string() {
        Some(s) => Ok(s)
        None =>
          Err(
            @xmlrpc.Fault::new(
              FAULT_INVALID_PARAMS,
              "parameter \{index} must be a string",
            ),
          )
      }
    Err(f) => Err(f)
  }
}

///|
pub fn expect_double(
  params : Array[@xmlrpc.Value],
  index : Int32,
) -> Result[Double, @xmlrpc.Fault] {
  match param_at(params, index) {
    Ok(v) =>
      match v.as_double() {
        Some(d) => Ok(d)
        None =>
          Err(
            @xmlrpc.Fault::new(
              FAULT_INVALID_PARAMS,
              "parameter \{index} must be a double",
            ),
          )
      }
    Err(f) => Err(f)
  }
}

///|
pub fn expect_datetime(
  params : Array[@xmlrpc.Value],
  index : Int32,
) -> Result[@xmlrpc.DateTime, @xmlrpc.Fault] {
  match param_at(params, index) {
    Ok(v) =>
      match v.as_datetime() {
        Some(dt) => Ok(dt)
        None =>
          Err(
            @xmlrpc.Fault::new(
              FAULT_INVALID_PARAMS,
              "parameter \{index} must be a dateTime.iso8601",
            ),
          )
      }
    Err(f) => Err(f)
  }
}

///|
pub fn expect_base64(
  params : Array[@xmlrpc.Value],
  index : Int32,
) -> Result[Bytes, @xmlrpc.Fault] {
  match param_at(params, index) {
    Ok(v) =>
      match v.as_base64() {
        Some(bs) => Ok(bs)
        None =>
          Err(
            @xmlrpc.Fault::new(
              FAULT_INVALID_PARAMS,
              "parameter \{index} must be base64",
            ),
          )
      }
    Err(f) => Err(f)
  }
}

///|
pub fn expect_array(
  params : Array[@xmlrpc.Value],
  index : Int32,
) -> Result[Array[@xmlrpc.Value], @xmlrpc.Fault] {
  match param_at(params, index) {
    Ok(v) =>
      match v.as_array() {
        Some(arr) => Ok(arr)
        None =>
          Err(
            @xmlrpc.Fault::new(
              FAULT_INVALID_PARAMS,
              "parameter \{index} must be an array",
            ),
          )
      }
    Err(f) => Err(f)
  }
}

///|
pub fn expect_struct(
  params : Array[@xmlrpc.Value],
  index : Int32,
) -> Result[Map[String, @xmlrpc.Value], @xmlrpc.Fault] {
  match param_at(params, index) {
    Ok(v) =>
      match v.as_struct() {
        Some(m) => Ok(m)
        None =>
          Err(
            @xmlrpc.Fault::new(
              FAULT_INVALID_PARAMS,
              "parameter \{index} must be a struct",
            ),
          )
      }
    Err(f) => Err(f)
  }
}
