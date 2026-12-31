///|
const FNV_OFFSET_BASIS_64 : UInt64 = 14695981039346656037UL

///|
const FNV_PRIME_64 : UInt64 = 1099511628211UL

///|
priv struct Hasher64 {
  mut state : UInt64
}

///|
fn Hasher64::new() -> Hasher64 {
  { state: FNV_OFFSET_BASIS_64, }
}

///|
fn Hasher64::write_byte(self : Hasher64, b : Byte) -> Unit {
  self.state = (self.state ^ b.to_int().to_uint64()) * FNV_PRIME_64
}

///|
fn Hasher64::write_string(self : Hasher64, s : String) -> Unit {
  for c in s {
    let cp = c.to_int()
    self.write_byte((cp & 0xFF).to_byte())
    self.write_byte(((cp >> 8) & 0xFF).to_byte())
    self.write_byte(((cp >> 16) & 0xFF).to_byte())
  }
  self.write_byte(b'\x00')
}

///|
fn Hasher64::write_bytes(self : Hasher64, bs : Bytes) -> Unit {
  self.write_string(bs.length().to_string())
  for b in bs {
    self.write_byte(b)
  }
}

///|
fn hash_value(h : Hasher64, v : @xmlrpc.Value) -> Unit {
  match v {
    Int(i) => {
      h.write_string("I")
      h.write_string(i.to_string())
    }
    Bool(b) => {
      h.write_string("B")
      h.write_byte(if b { b'\x01' } else { b'\x00' })
    }
    String(s) => {
      h.write_string("S")
      h.write_string(s)
    }
    Double(d) => {
      h.write_string("D")
      h.write_string(d.to_string())
    }
    DateTime(dt) => {
      h.write_string("T")
      h.write_string(dt.to_iso8601())
    }
    Base64(bs) => {
      h.write_string("X")
      h.write_bytes(bs)
    }
    Array(items) => {
      h.write_string("A")
      h.write_string(items.length().to_string())
      for item in items {
        hash_value(h, item)
      }
    }
    Struct(map) => {
      h.write_string("M")
      let keys : Array[String] = []
      map.each(fn(k, _) { keys.push(k) })
      keys.sort()
      h.write_string(keys.length().to_string())
      for k in keys {
        h.write_string(k)
        hash_value(h, map.get(k).unwrap())
      }
    }
  }
}

///|
fn uint64_to_hex16(v : UInt64) -> String {
  let digits = [
    '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'a', 'b', 'c', 'd', 'e', 'f',
  ]
  let buf = StringBuilder()
  for shift = 60; shift >= 0; shift = shift - 4 {
    let nib = ((v >> shift) & 0xFUL).to_int()
    buf.write_char(digits[nib])
  }
  buf.to_string()
}

///|
/// Compute an order-independent 64-bit FNV-1a semantic fingerprint (16 hex chars)
/// for an XML-RPC `Value`. Struct member ordering does not affect the fingerprint.
pub fn fingerprint_value(v : @xmlrpc.Value) -> String {
  let h = Hasher64::new()
  hash_value(h, v)
  uint64_to_hex16(h.state)
}

///|
/// Compute a deterministic semantic fingerprint for a `MethodCall`.
pub fn fingerprint_call(call : @xmlrpc.MethodCall) -> String {
  let h = Hasher64::new()
  h.write_string("CALL")
  h.write_string(call.method_name)
  hash_value(h, @xmlrpc.Value::array(call.params))
  uint64_to_hex16(h.state)
}

///|
/// Compute a deterministic semantic fingerprint for a `MethodResponse`.
pub fn fingerprint_response(resp : @xmlrpc.MethodResponse) -> String {
  let h = Hasher64::new()
  match resp {
    Success(v) => {
      h.write_string("OK")
      hash_value(h, v)
    }
    Fault(f) => {
      h.write_string("FAULT")
      h.write_string(f.code.to_string())
      h.write_string(f.message)
    }
  }
  uint64_to_hex16(h.state)
}

///|
/// Decode and re-encode an XML-RPC `<methodCall>` into canonical form
/// (sorted struct keys, `<i4>`, explicit `<string>`, no comments/PIs).
pub fn canonicalize_call(input : String) -> String raise @xmlrpc.XmlRpcError {
  let call = @xmlrpc.decode_call(input)
  @xmlrpc.encode_call(call)
}

///|
/// Decode and re-encode an XML-RPC `<methodResponse>` into canonical form.
pub fn canonicalize_response(
  input : String,
) -> String raise @xmlrpc.XmlRpcError {
  let resp = @xmlrpc.decode_response(input)
  @xmlrpc.encode_response(resp)
}
