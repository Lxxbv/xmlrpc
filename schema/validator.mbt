///|
/// A single schema validation failure located at a structured path.
#derive(Debug, Eq)
pub struct ValidationIssue {
  path : String
  expected : String
  actual : String
  message : String
}

///|
pub fn ValidationIssue::new(
  path : String,
  expected : String,
  actual : String,
  message : String,
) -> ValidationIssue {
  { path, expected, actual, message, }
}

///|
/// Aggregated validation result containing all discovered issues.
#derive(Debug, Eq)
pub struct ValidationReport {
  issues : Array[ValidationIssue]
}

///|
pub fn ValidationReport::is_valid(self : ValidationReport) -> Bool {
  self.issues.length() == 0
}

///|
pub fn ValidationReport::format_summary(self : ValidationReport) -> String {
  if self.is_valid() {
    return "OK (0 validation issues)"
  }
  let buf = StringBuilder()
  buf.write_string("INVALID (\{self.issues.length()} issue(s)):\n")
  for issue in self.issues {
    buf.write_string(
      "  - [\{issue.path}] expected \{issue.expected}, got \{issue.actual}: \{issue.message}\n",
    )
  }
  buf.to_string()
}

///|
fn value_kind_name(v : @xmlrpc.Value) -> String {
  match v {
    Int(_) => "i4"
    Bool(_) => "boolean"
    String(_) => "string"
    Double(_) => "double"
    DateTime(_) => "dateTime.iso8601"
    Base64(_) => "base64"
    Array(_) => "array"
    Struct(_) => "struct"
  }
}

///|
fn validate_value_at(
  value : @xmlrpc.Value,
  spec : TypeSpec,
  path : String,
  issues : Array[ValidationIssue],
) -> Unit {
  match spec {
    TAny => ()
    TInt(c) =>
      match value {
        Int(n) => {
          match c.min {
            Some(lo) if n < lo =>
              issues.push(
                ValidationIssue::new(
                  path,
                  "i4 >= \{lo}",
                  n.to_string(),
                  "integer below minimum",
                ),
              )
            _ => ()
          }
          match c.max {
            Some(hi) if n > hi =>
              issues.push(
                ValidationIssue::new(
                  path,
                  "i4 <= \{hi}",
                  n.to_string(),
                  "integer above maximum",
                ),
              )
            _ => ()
          }
        }
        _ =>
          issues.push(
            ValidationIssue::new(
              path,
              spec.describe(),
              value_kind_name(value),
              "type mismatch",
            ),
          )
      }
    TBool =>
      match value {
        Bool(_) => ()
        _ =>
          issues.push(
            ValidationIssue::new(
              path,
              "boolean",
              value_kind_name(value),
              "type mismatch",
            ),
          )
      }
    TString(c) =>
      match value {
        String(s) => {
          let char_len = s.to_array().length()
          if c.non_empty && char_len == 0 {
            issues.push(
              ValidationIssue::new(
                path, "non-empty string", "\"\"", "string must not be empty",
              ),
            )
          }
          match c.min_len {
            Some(lo) if char_len < lo =>
              issues.push(
                ValidationIssue::new(
                  path,
                  "string(len >= \{lo})",
                  "len=\{char_len}",
                  "string shorter than minimum length",
                ),
              )
            _ => ()
          }
          match c.max_len {
            Some(hi) if char_len > hi =>
              issues.push(
                ValidationIssue::new(
                  path,
                  "string(len <= \{hi})",
                  "len=\{char_len}",
                  "string exceeds maximum length",
                ),
              )
            _ => ()
          }
          match c.allowed_values {
            Some(allowed) => {
              let mut found = false
              for a in allowed {
                if a == s {
                  found = true
                  break
                }
              }
              if !found {
                issues.push(
                  ValidationIssue::new(
                    path,
                    spec.describe(),
                    s,
                    "string not in allowed enum values",
                  ),
                )
              }
            }
            None => ()
          }
        }
        _ =>
          issues.push(
            ValidationIssue::new(
              path,
              spec.describe(),
              value_kind_name(value),
              "type mismatch",
            ),
          )
      }
    TDouble(c) =>
      match value {
        Double(d) => {
          if d.is_nan() || d.is_inf() {
            issues.push(
              ValidationIssue::new(
                path,
                "finite double",
                d.to_string(),
                "non-finite double forbidden in XML-RPC",
              ),
            )
          }
          match c.min {
            Some(lo) if d < lo =>
              issues.push(
                ValidationIssue::new(
                  path,
                  "double >= \{lo}",
                  d.to_string(),
                  "double below minimum",
                ),
              )
            _ => ()
          }
          match c.max {
            Some(hi) if d > hi =>
              issues.push(
                ValidationIssue::new(
                  path,
                  "double <= \{hi}",
                  d.to_string(),
                  "double above maximum",
                ),
              )
            _ => ()
          }
        }
        _ =>
          issues.push(
            ValidationIssue::new(
              path,
              spec.describe(),
              value_kind_name(value),
              "type mismatch",
            ),
          )
      }
    TDateTime =>
      match value {
        DateTime(_) => ()
        _ =>
          issues.push(
            ValidationIssue::new(
              path,
              "dateTime.iso8601",
              value_kind_name(value),
              "type mismatch",
            ),
          )
      }
    TBase64(c) =>
      match value {
        Base64(bs) => {
          let n = bs.length()
          match c.min_bytes {
            Some(lo) if n < lo =>
              issues.push(
                ValidationIssue::new(
                  path,
                  "base64(bytes >= \{lo})",
                  "bytes=\{n}",
                  "binary payload shorter than minimum",
                ),
              )
            _ => ()
          }
          match c.max_bytes {
            Some(hi) if n > hi =>
              issues.push(
                ValidationIssue::new(
                  path,
                  "base64(bytes <= \{hi})",
                  "bytes=\{n}",
                  "binary payload exceeds maximum",
                ),
              )
            _ => ()
          }
        }
        _ =>
          issues.push(
            ValidationIssue::new(
              path,
              "base64",
              value_kind_name(value),
              "type mismatch",
            ),
          )
      }
    TArray(elem_spec, c) =>
      match value {
        Array(items) => {
          let n = items.length()
          match c.min_items {
            Some(lo) if n < lo =>
              issues.push(
                ValidationIssue::new(
                  path,
                  "array(len >= \{lo})",
                  "len=\{n}",
                  "array has too few elements",
                ),
              )
            _ => ()
          }
          match c.max_items {
            Some(hi) if n > hi =>
              issues.push(
                ValidationIssue::new(
                  path,
                  "array(len <= \{hi})",
                  "len=\{n}",
                  "array has too many elements",
                ),
              )
            _ => ()
          }
          for i = 0; i < n; i = i + 1 {
            validate_value_at(items[i], elem_spec, "\{path}[\{i}]", issues)
          }
        }
        _ =>
          issues.push(
            ValidationIssue::new(
              path,
              spec.describe(),
              value_kind_name(value),
              "type mismatch",
            ),
          )
      }
    TTuple(elem_specs) =>
      match value {
        Array(items) => {
          if items.length() != elem_specs.length() {
            issues.push(
              ValidationIssue::new(
                path,
                "tuple(len=\{elem_specs.length()})",
                "len=\{items.length()}",
                "tuple arity mismatch",
              ),
            )
          }
          let limit = if items.length() < elem_specs.length() {
            items.length()
          } else {
            elem_specs.length()
          }
          for i = 0; i < limit; i = i + 1 {
            validate_value_at(items[i], elem_specs[i], "\{path}[\{i}]", issues)
          }
        }
        _ =>
          issues.push(
            ValidationIssue::new(
              path,
              spec.describe(),
              value_kind_name(value),
              "type mismatch",
            ),
          )
      }
    TStruct(fields, allow_additional) =>
      match value {
        Struct(map) => {
          let known : Map[String, Bool] = Map([])
          for f in fields {
            known.set(f.name, true)
            let field_path = "\{path}.\{f.name}"
            match map.get(f.name) {
              Some(v) => validate_value_at(v, f.field_type, field_path, issues)
              None =>
                if f.required {
                  issues.push(
                    ValidationIssue::new(
                      field_path,
                      f.field_type.describe(),
                      "<missing>",
                      "required struct member is missing",
                    ),
                  )
                }
            }
          }
          if !allow_additional {
            let extra_keys : Array[String] = []
            map.each(fn(k, _) { if !known.contains(k) { extra_keys.push(k) } })
            extra_keys.sort()
            for k in extra_keys {
              issues.push(
                ValidationIssue::new(
                  "\{path}.\{k}",
                  "<absent>",
                  value_kind_name(map.get(k).unwrap()),
                  "unexpected additional struct member",
                ),
              )
            }
          }
        }
        _ =>
          issues.push(
            ValidationIssue::new(
              path,
              spec.describe(),
              value_kind_name(value),
              "type mismatch",
            ),
          )
      }
    TOneOf(options) => {
      for opt in options {
        let probe : Array[ValidationIssue] = []
        validate_value_at(value, opt, path, probe)
        if probe.length() == 0 {
          return
        }
      }
      issues.push(
        ValidationIssue::new(
          path,
          spec.describe(),
          value_kind_name(value),
          "value did not match any branch of TOneOf",
        ),
      )
    }
  }
}

///|
/// Validate an XML-RPC `Value` against a `TypeSpec`.
pub fn validate_value(
  value : @xmlrpc.Value,
  spec : TypeSpec,
) -> ValidationReport {
  let issues : Array[ValidationIssue] = []
  validate_value_at(value, spec, "$", issues)
  { issues, }
}

///|
/// Validate a `MethodCall` against a `ServiceSchema`.
pub fn validate_call(
  call : @xmlrpc.MethodCall,
  schema : ServiceSchema,
) -> ValidationReport {
  let issues : Array[ValidationIssue] = []
  match schema.find_method(call.method_name) {
    None =>
      issues.push(
        ValidationIssue::new(
          "$.methodName",
          "registered method in \{schema.service_name}",
          call.method_name,
          "unknown method name",
        ),
      )
    Some(sig) => {
      if call.params.length() != sig.params.length() {
        issues.push(
          ValidationIssue::new(
            "$.params",
            "\{sig.params.length()} parameter(s)",
            "\{call.params.length()} parameter(s)",
            "parameter arity mismatch",
          ),
        )
      }
      let limit = if call.params.length() < sig.params.length() {
        call.params.length()
      } else {
        sig.params.length()
      }
      for i = 0; i < limit; i = i + 1 {
        let p_spec = sig.params[i]
        validate_value_at(
          call.params[i],
          p_spec.param_type,
          "$.params[\{i}](\{p_spec.name})",
          issues,
        )
      }
    }
  }
  { issues, }
}

///|
/// Validate a `MethodResponse` against the expected `MethodSignature`.
pub fn validate_response(
  resp : @xmlrpc.MethodResponse,
  sig : MethodSignature,
) -> ValidationReport {
  let issues : Array[ValidationIssue] = []
  match resp {
    Success(v) => validate_value_at(v, sig.returns, "$.result", issues)
    Fault(_) => ()
  }
  { issues, }
}
