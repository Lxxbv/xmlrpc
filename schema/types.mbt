///|
/// Numeric range constraint for `<i4>`/`<int>` values.
#derive(Debug, Eq)
pub struct IntConstraint {
  min : Int32?
  max : Int32?
}

///|
pub fn IntConstraint::any() -> IntConstraint {
  { min: None, max: None, }
}

///|
pub fn IntConstraint::range(min : Int32, max : Int32) -> IntConstraint {
  { min: Some(min), max: Some(max), }
}

///|
/// Floating-point range constraint for `<double>` values.
#derive(Debug, Eq)
pub struct DoubleConstraint {
  min : Double?
  max : Double?
}

///|
pub fn DoubleConstraint::any() -> DoubleConstraint {
  { min: None, max: None, }
}

///|
pub fn DoubleConstraint::range(min : Double, max : Double) -> DoubleConstraint {
  { min: Some(min), max: Some(max), }
}

///|
/// Length and character constraints for `<string>` values.
#derive(Debug, Eq)
pub struct StringConstraint {
  min_len : Int32?
  max_len : Int32?
  non_empty : Bool
  allowed_values : Array[String]?
}

///|
pub fn StringConstraint::any() -> StringConstraint {
  { min_len: None, max_len: None, non_empty: false, allowed_values: None, }
}

///|
pub fn StringConstraint::non_empty_str() -> StringConstraint {
  { min_len: None, max_len: None, non_empty: true, allowed_values: None, }
}

///|
pub fn StringConstraint::enum_of(values : Array[String]) -> StringConstraint {
  {
    min_len: None,
    max_len: None,
    non_empty: false,
    allowed_values: Some(values),
  }
}

///|
/// Length constraints for `<base64>` binary payloads.
#derive(Debug, Eq)
pub struct BytesConstraint {
  min_bytes : Int32?
  max_bytes : Int32?
}

///|
pub fn BytesConstraint::any() -> BytesConstraint {
  { min_bytes: None, max_bytes: None, }
}

///|
/// Length constraints for `<array>` containers.
#derive(Debug, Eq)
pub struct ArrayConstraint {
  min_items : Int32?
  max_items : Int32?
}

///|
pub fn ArrayConstraint::any() -> ArrayConstraint {
  { min_items: None, max_items: None, }
}

///|
/// Field specification for an XML-RPC `<struct>` member.
#derive(Debug, Eq)
pub struct FieldSpec {
  name : String
  field_type : TypeSpec
  required : Bool
  description : String
}

///|
pub fn FieldSpec::required(
  name : String,
  field_type : TypeSpec,
  description~ : String = "",
) -> FieldSpec {
  { name, field_type, required: true, description, }
}

///|
pub fn FieldSpec::optional(
  name : String,
  field_type : TypeSpec,
  description~ : String = "",
) -> FieldSpec {
  { name, field_type, required: false, description, }
}

///|
/// Expressive type specification for XML-RPC values.
#derive(Debug, Eq)
pub(all) enum TypeSpec {
  TAny
  TInt(IntConstraint)
  TBool
  TString(StringConstraint)
  TDouble(DoubleConstraint)
  TDateTime
  TBase64(BytesConstraint)
  TArray(TypeSpec, ArrayConstraint)
  TTuple(Array[TypeSpec])
  TStruct(Array[FieldSpec], Bool) // fields, allow_additional_fields
  TOneOf(Array[TypeSpec])
}

///|
pub fn TypeSpec::int() -> TypeSpec {
  TInt(IntConstraint::any())
}

///|
pub fn TypeSpec::int_range(min : Int32, max : Int32) -> TypeSpec {
  TInt(IntConstraint::range(min, max))
}

///|
pub fn TypeSpec::bool() -> TypeSpec {
  TBool
}

///|
pub fn TypeSpec::string() -> TypeSpec {
  TString(StringConstraint::any())
}

///|
pub fn TypeSpec::non_empty_string() -> TypeSpec {
  TString(StringConstraint::non_empty_str())
}

///|
pub fn TypeSpec::string_enum(values : Array[String]) -> TypeSpec {
  TString(StringConstraint::enum_of(values))
}

///|
pub fn TypeSpec::double() -> TypeSpec {
  TDouble(DoubleConstraint::any())
}

///|
pub fn TypeSpec::double_range(min : Double, max : Double) -> TypeSpec {
  TDouble(DoubleConstraint::range(min, max))
}

///|
pub fn TypeSpec::datetime() -> TypeSpec {
  TDateTime
}

///|
pub fn TypeSpec::base64() -> TypeSpec {
  TBase64(BytesConstraint::any())
}

///|
pub fn TypeSpec::array_of(
  elem : TypeSpec,
  min_items~ : Int32? = None,
  max_items~ : Int32? = None,
) -> TypeSpec {
  TArray(elem, { min_items, max_items, })
}

///|
pub fn TypeSpec::struct_of(
  fields : Array[FieldSpec],
  allow_additional~ : Bool = false,
) -> TypeSpec {
  TStruct(fields, allow_additional)
}

///|
/// Render a compact, human-readable signature string for a `TypeSpec`.
pub fn TypeSpec::describe(self : TypeSpec) -> String {
  match self {
    TAny => "any"
    TInt(c) =>
      match (c.min, c.max) {
        (Some(lo), Some(hi)) => "i4[\{lo}..\{hi}]"
        (Some(lo), None) => "i4[>=\{lo}]"
        (None, Some(hi)) => "i4[<=\{hi}]"
        (None, None) => "i4"
      }
    TBool => "boolean"
    TString(c) =>
      match c.allowed_values {
        Some(vals) => {
          let buf = StringBuilder()
          buf.write_string("enum(")
          for i = 0; i < vals.length(); i = i + 1 {
            if i > 0 {
              buf.write_string("|")
            }
            buf.write_string(vals[i])
          }
          buf.write_string(")")
          buf.to_string()
        }
        None => if c.non_empty { "string(non-empty)" } else { "string" }
      }
    TDouble(c) =>
      match (c.min, c.max) {
        (Some(lo), Some(hi)) => "double[\{lo}..\{hi}]"
        (Some(lo), None) => "double[>=\{lo}]"
        (None, Some(hi)) => "double[<=\{hi}]"
        (None, None) => "double"
      }
    TDateTime => "dateTime.iso8601"
    TBase64(_) => "base64"
    TArray(elem, _) => "array<\{elem.describe()}>"
    TTuple(items) => {
      let buf = StringBuilder()
      buf.write_char('(')
      for i = 0; i < items.length(); i = i + 1 {
        if i > 0 {
          buf.write_string(", ")
        }
        buf.write_string(items[i].describe())
      }
      buf.write_char(')')
      buf.to_string()
    }
    TStruct(fields, extra) => {
      let buf = StringBuilder()
      buf.write_string("struct{")
      for i = 0; i < fields.length(); i = i + 1 {
        if i > 0 {
          buf.write_string(", ")
        }
        buf.write_string(fields[i].name)
        if !fields[i].required {
          buf.write_char('?')
        }
        buf.write_string(": ")
        buf.write_string(fields[i].field_type.describe())
      }
      if extra {
        if fields.length() > 0 {
          buf.write_string(", ")
        }
        buf.write_string("...")
      }
      buf.write_char('}')
      buf.to_string()
    }
    TOneOf(options) => {
      let buf = StringBuilder()
      for i = 0; i < options.length(); i = i + 1 {
        if i > 0 {
          buf.write_string(" | ")
        }
        buf.write_string(options[i].describe())
      }
      buf.to_string()
    }
  }
}

///|
/// Parameter descriptor for an XML-RPC method signature.
#derive(Debug, Eq)
pub struct ParamSpec {
  name : String
  param_type : TypeSpec
  description : String
}

///|
pub fn ParamSpec::new(
  name : String,
  param_type : TypeSpec,
  description~ : String = "",
) -> ParamSpec {
  { name, param_type, description, }
}

///|
/// Complete contract for one XML-RPC method.
#derive(Debug, Eq)
pub struct MethodSignature {
  name : String
  params : Array[ParamSpec]
  returns : TypeSpec
  description : String
  fault_codes : Array[(Int32, String)]
}

///|
pub fn MethodSignature::new(
  name : String,
  params : Array[ParamSpec],
  returns : TypeSpec,
  description~ : String = "",
  fault_codes~ : Array[(Int32, String)] = [],
) -> MethodSignature {
  { name, params, returns, description, fault_codes, }
}

///|
/// A collection of XML-RPC method contracts forming a versioned service schema.
#derive(Debug, Eq)
pub struct ServiceSchema {
  service_name : String
  version : String
  description : String
  methods : Array[MethodSignature]
}

///|
pub fn ServiceSchema::new(
  service_name : String,
  version : String,
  description~ : String = "",
) -> ServiceSchema {
  { service_name, version, description, methods: [], }
}

///|
pub fn ServiceSchema::add_method(
  self : ServiceSchema,
  sig : MethodSignature,
) -> Unit raise @xmlrpc.XmlRpcError {
  @xmlrpc.validate_method_name(sig.name)
  self.methods.push(sig)
}

///|
pub fn ServiceSchema::find_method(
  self : ServiceSchema,
  name : String,
) -> MethodSignature? {
  for m in self.methods {
    if m.name == name {
      return Some(m)
    }
  }
  None
}

///|
/// Synthesize a minimal valid example `Value` conforming to a `TypeSpec`.
/// Useful for documentation generation and automated contract testing.
pub fn TypeSpec::sample_value(self : TypeSpec) -> @xmlrpc.Value {
  match self {
    TAny => @xmlrpc.Value::string("example")
    TInt(c) => @xmlrpc.Value::int(c.min.unwrap_or(42))
    TBool => @xmlrpc.Value::bool(true)
    TString(c) =>
      match c.allowed_values {
        Some(vals) if vals.length() > 0 => @xmlrpc.Value::string(vals[0])
        _ => @xmlrpc.Value::string("example")
      }
    TDouble(c) => @xmlrpc.Value::double(c.min.unwrap_or(3.14))
    TDateTime => {
      let dt = @xmlrpc.DateTime::new(2026, 12, 31, 12, 0, 0) catch {
        _ => abort("unreachable")
      }
      @xmlrpc.Value::datetime(dt)
    }
    TBase64(_) => @xmlrpc.Value::base64(b"demo")
    TArray(elem, c) => {
      let count = match c.min_items {
        Some(n) if n > 0 => n
        _ => 1
      }
      let items : Array[@xmlrpc.Value] = []
      for i = 0; i < count; i = i + 1 {
        items.push(elem.sample_value())
      }
      @xmlrpc.Value::array(items)
    }
    TTuple(specs) => {
      let items : Array[@xmlrpc.Value] = []
      for s in specs {
        items.push(s.sample_value())
      }
      @xmlrpc.Value::array(items)
    }
    TStruct(fields, _) => {
      let map : Map[String, @xmlrpc.Value] = Map([])
      for f in fields {
        map.set(f.name, f.field_type.sample_value())
      }
      @xmlrpc.Value::struct_(map)
    }
    TOneOf(opts) =>
      if opts.length() > 0 {
        opts[0].sample_value()
      } else {
        @xmlrpc.Value::string("")
      }
  }
}
