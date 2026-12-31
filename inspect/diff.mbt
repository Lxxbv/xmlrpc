///|
/// Category of semantic difference between two XML-RPC values or messages.
#derive(Debug, Eq)
pub(all) enum DiffKind {
  Added
  Removed
  TypeChanged
  ValueChanged
}

///|
/// A single semantic diff entry with exact path and before/after descriptions.
#derive(Debug, Eq)
pub struct DiffEntry {
  path : String
  kind : DiffKind
  left : String
  right : String
}

///|
/// Semantic diff report comparing two XML-RPC values, calls, or responses.
#derive(Debug, Eq)
pub struct DiffReport {
  entries : Array[DiffEntry]
}

///|
pub fn DiffReport::is_equal(self : DiffReport) -> Bool {
  self.entries.length() == 0
}

///|
pub fn DiffReport::format(self : DiffReport) -> String {
  if self.is_equal() {
    return "IDENTICAL (0 differences)"
  }
  let buf = StringBuilder()
  buf.write_string("DIFF (\{self.entries.length()} difference(s)):\n")
  for e in self.entries {
    let tag = match e.kind {
      Added => "+"
      Removed => "-"
      TypeChanged => "!T"
      ValueChanged => "~"
    }
    buf.write_string("  [\{tag}] \{e.path}: \{e.left} -> \{e.right}\n")
  }
  buf.to_string()
}

///|
fn describe_val_short(v : @xmlrpc.Value) -> String {
  match v {
    Int(i) => "i4(\{i})"
    Bool(b) => "bool(\{b})"
    String(s) => "string(\"\{s}\")"
    Double(d) => "double(\{d})"
    DateTime(dt) => "dateTime(\{dt.to_iso8601()})"
    Base64(bs) => "base64(\{bs.length()}B)"
    Array(arr) => "array(len=\{arr.length()})"
    Struct(m) => "struct(keys=\{m.length()})"
  }
}

///|
fn diff_values_at(
  a : @xmlrpc.Value,
  b : @xmlrpc.Value,
  path : String,
  out : Array[DiffEntry],
) -> Unit {
  if a == b {
    return
  }
  match (a, b) {
    (Int(_), Int(_))
    | (Bool(_), Bool(_))
    | (String(_), String(_))
    | (Double(_), Double(_))
    | (DateTime(_), DateTime(_))
    | (Base64(_), Base64(_)) =>
      out.push({
        path,
        kind: ValueChanged,
        left: describe_val_short(a),
        right: describe_val_short(b),
      })
    (Array(la), Array(lb)) => {
      let min_len = if la.length() < lb.length() {
        la.length()
      } else {
        lb.length()
      }
      for i = 0; i < min_len; i = i + 1 {
        diff_values_at(la[i], lb[i], "\{path}[\{i}]", out)
      }
      for i = min_len; i < la.length(); i = i + 1 {
        out.push({
          path: "\{path}[\{i}]",
          kind: Removed,
          left: describe_val_short(la[i]),
          right: "<absent>",
        })
      }
      for i = min_len; i < lb.length(); i = i + 1 {
        out.push({
          path: "\{path}[\{i}]",
          kind: Added,
          left: "<absent>",
          right: describe_val_short(lb[i]),
        })
      }
    }
    (Struct(ma), Struct(mb)) => {
      let all_keys : Map[String, Bool] = Map([])
      ma.each(fn(k, _) { all_keys.set(k, true) })
      mb.each(fn(k, _) { all_keys.set(k, true) })
      let keys : Array[String] = []
      all_keys.each(fn(k, _) { keys.push(k) })
      keys.sort()
      for k in keys {
        let sub_path = "\{path}.\{k}"
        match (ma.get(k), mb.get(k)) {
          (Some(va), Some(vb)) => diff_values_at(va, vb, sub_path, out)
          (Some(va), None) =>
            out.push({
              path: sub_path,
              kind: Removed,
              left: describe_val_short(va),
              right: "<absent>",
            })
          (None, Some(vb)) =>
            out.push({
              path: sub_path,
              kind: Added,
              left: "<absent>",
              right: describe_val_short(vb),
            })
          (None, None) => ()
        }
      }
    }
    _ =>
      out.push({
        path,
        kind: TypeChanged,
        left: describe_val_short(a),
        right: describe_val_short(b),
      })
  }
}

///|
/// Compute a deep semantic diff between two XML-RPC `Value` trees.
pub fn diff_values(a : @xmlrpc.Value, b : @xmlrpc.Value) -> DiffReport {
  let entries : Array[DiffEntry] = []
  diff_values_at(a, b, "$", entries)
  { entries, }
}

///|
/// Compute a deep semantic diff between two XML-RPC `MethodCall` payloads.
pub fn diff_calls(a : @xmlrpc.MethodCall, b : @xmlrpc.MethodCall) -> DiffReport {
  let entries : Array[DiffEntry] = []
  if a.method_name != b.method_name {
    entries.push({
      path: "$.methodName",
      kind: ValueChanged,
      left: a.method_name,
      right: b.method_name,
    })
  }
  diff_values_at(
    @xmlrpc.Value::array(a.params),
    @xmlrpc.Value::array(b.params),
    "$.params",
    entries,
  )
  { entries, }
}

///|
/// Compute a deep semantic diff between two XML-RPC `MethodResponse` payloads.
pub fn diff_responses(
  a : @xmlrpc.MethodResponse,
  b : @xmlrpc.MethodResponse,
) -> DiffReport {
  let entries : Array[DiffEntry] = []
  match (a, b) {
    (Success(va), Success(vb)) => diff_values_at(va, vb, "$.result", entries)
    (Fault(fa), Fault(fb)) => {
      if fa.code != fb.code {
        entries.push({
          path: "$.fault.faultCode",
          kind: ValueChanged,
          left: fa.code.to_string(),
          right: fb.code.to_string(),
        })
      }
      if fa.message != fb.message {
        entries.push({
          path: "$.fault.faultString",
          kind: ValueChanged,
          left: fa.message,
          right: fb.message,
        })
      }
    }
    (Success(v), Fault(f)) =>
      entries.push({
        path: "$",
        kind: TypeChanged,
        left: "Success(\{describe_val_short(v)})",
        right: "Fault(\{f.code}: \{f.message})",
      })
    (Fault(f), Success(v)) =>
      entries.push({
        path: "$",
        kind: TypeChanged,
        left: "Fault(\{f.code}: \{f.message})",
        right: "Success(\{describe_val_short(v)})",
      })
  }
  { entries, }
}
