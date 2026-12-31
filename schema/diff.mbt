///|
/// Severity classification for a schema evolution change.
#derive(Debug, Eq)
pub(all) enum ChangeSeverity {
  Breaking
  NonBreaking
}

///|
/// A single detected difference between two `ServiceSchema` versions.
#derive(Debug, Eq)
pub struct SchemaChange {
  severity : ChangeSeverity
  location : String
  description : String
}

///|
/// Aggregated compatibility report between an older and newer `ServiceSchema`.
#derive(Debug, Eq)
pub struct SchemaDiff {
  changes : Array[SchemaChange]
}

///|
pub fn SchemaDiff::is_backward_compatible(self : SchemaDiff) -> Bool {
  for c in self.changes {
    if c.severity == Breaking {
      return false
    }
  }
  true
}

///|
pub fn SchemaDiff::breaking_count(self : SchemaDiff) -> Int32 {
  let mut count = 0
  for c in self.changes {
    if c.severity == Breaking {
      count += 1
    }
  }
  count
}

///|
pub fn SchemaDiff::format_report(self : SchemaDiff) -> String {
  if self.changes.length() == 0 {
    return "No schema changes detected (backward compatible)."
  }
  let buf = StringBuilder()
  let compat = if self.is_backward_compatible() {
    "COMPATIBLE"
  } else {
    "BREAKING (\{self.breaking_count()} breaking change(s))"
  }
  buf.write_string("Schema Diff: \{compat}\n")
  for c in self.changes {
    let tag = match c.severity {
      Breaking => "BREAKING"
      NonBreaking => "NON-BREAKING"
    }
    buf.write_string("  [\{tag}] \{c.location}: \{c.description}\n")
  }
  buf.to_string()
}

///|
fn diff_type_in_request(
  old_t : TypeSpec,
  new_t : TypeSpec,
  loc : String,
  out : Array[SchemaChange],
) -> Unit {
  if old_t == new_t {
    return
  }
  match (old_t, new_t) {
    (_, TAny) =>
      out.push({
        severity: NonBreaking,
        location: loc,
        description: "widened parameter type from \{old_t.describe()} to any",
      })
    (TStruct(old_fields, old_extra), TStruct(new_fields, new_extra)) => {
      let old_map : Map[String, FieldSpec] = Map([])
      for f in old_fields {
        old_map.set(f.name, f)
      }
      let new_map : Map[String, FieldSpec] = Map([])
      for f in new_fields {
        new_map.set(f.name, f)
      }
      for nf in new_fields {
        match old_map.get(nf.name) {
          None =>
            if nf.required {
              out.push({
                severity: Breaking,
                location: "\{loc}.\{nf.name}",
                description: "added required request field '\{nf.name}'",
              })
            } else {
              out.push({
                severity: NonBreaking,
                location: "\{loc}.\{nf.name}",
                description: "added optional request field '\{nf.name}'",
              })
            }
          Some(of) => {
            if !of.required && nf.required {
              out.push({
                severity: Breaking,
                location: "\{loc}.\{nf.name}",
                description: "field '\{nf.name}' changed from optional to required",
              })
            } else if of.required && !nf.required {
              out.push({
                severity: NonBreaking,
                location: "\{loc}.\{nf.name}",
                description: "field '\{nf.name}' changed from required to optional",
              })
            }
            diff_type_in_request(
              of.field_type,
              nf.field_type,
              "\{loc}.\{nf.name}",
              out,
            )
          }
        }
      }
      for of in old_fields {
        if !new_map.contains(of.name) && !new_extra {
          out.push({
            severity: Breaking,
            location: "\{loc}.\{of.name}",
            description: "removed request field '\{of.name}'",
          })
        }
      }
      if old_extra && !new_extra {
        out.push({
          severity: Breaking,
          location: loc,
          description: "disallowed additional fields in request struct",
        })
      }
    }
    (TArray(oe, _), TArray(ne, _)) =>
      diff_type_in_request(oe, ne, "\{loc}[]", out)
    _ =>
      out.push({
        severity: Breaking,
        location: loc,
        description: "changed parameter type from \{old_t.describe()} to \{new_t.describe()}",
      })
  }
}

///|
fn diff_type_in_response(
  old_t : TypeSpec,
  new_t : TypeSpec,
  loc : String,
  out : Array[SchemaChange],
) -> Unit {
  if old_t == new_t {
    return
  }
  match (old_t, new_t) {
    (TStruct(old_fields, _), TStruct(new_fields, _)) => {
      let old_map : Map[String, FieldSpec] = Map([])
      for f in old_fields {
        old_map.set(f.name, f)
      }
      let new_map : Map[String, FieldSpec] = Map([])
      for f in new_fields {
        new_map.set(f.name, f)
      }
      for of in old_fields {
        match new_map.get(of.name) {
          None =>
            out.push({
              severity: Breaking,
              location: "\{loc}.\{of.name}",
              description: "removed response field '\{of.name}'",
            })
          Some(nf) => {
            if of.required && !nf.required {
              out.push({
                severity: Breaking,
                location: "\{loc}.\{of.name}",
                description: "response field '\{of.name}' became optional",
              })
            }
            diff_type_in_response(
              of.field_type,
              nf.field_type,
              "\{loc}.\{of.name}",
              out,
            )
          }
        }
      }
      for nf in new_fields {
        if !old_map.contains(nf.name) {
          out.push({
            severity: NonBreaking,
            location: "\{loc}.\{nf.name}",
            description: "added response field '\{nf.name}'",
          })
        }
      }
    }
    (TArray(oe, _), TArray(ne, _)) =>
      diff_type_in_response(oe, ne, "\{loc}[]", out)
    _ =>
      out.push({
        severity: Breaking,
        location: loc,
        description: "changed return type from \{old_t.describe()} to \{new_t.describe()}",
      })
  }
}

///|
/// Compare two `ServiceSchema` versions and classify breaking vs. non-breaking changes.
pub fn diff_schemas(
  old_schema : ServiceSchema,
  new_schema : ServiceSchema,
) -> SchemaDiff {
  let changes : Array[SchemaChange] = []
  for om in old_schema.methods {
    match new_schema.find_method(om.name) {
      None =>
        changes.push({
          severity: Breaking,
          location: "method \{om.name}",
          description: "method removed",
        })
      Some(nm) => {
        if om.params.length() != nm.params.length() {
          changes.push({
            severity: Breaking,
            location: "method \{om.name}.params",
            description: "arity changed from \{om.params.length()} to \{nm.params.length()}",
          })
        } else {
          for i = 0; i < om.params.length(); i = i + 1 {
            diff_type_in_request(
              om.params[i].param_type,
              nm.params[i].param_type,
              "method \{om.name}.params[\{i}](\{om.params[i].name})",
              changes,
            )
          }
        }
        diff_type_in_response(
          om.returns,
          nm.returns,
          "method \{om.name}.returns",
          changes,
        )
      }
    }
  }
  for nm in new_schema.methods {
    if old_schema.find_method(nm.name) is None {
      changes.push({
        severity: NonBreaking,
        location: "method \{nm.name}",
        description: "new method added",
      })
    }
  }
  { changes, }
}
