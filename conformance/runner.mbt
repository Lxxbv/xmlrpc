///|
/// Result of executing a single `ConformanceVector`.
#derive(Debug, Eq)
pub struct VectorResult {
  id : String
  category : VectorCategory
  passed : Bool
  detail : String
}

///|
/// Per-category pass/fail breakdown inside a `ConformanceReport`.
#derive(Debug, Eq)
pub struct CategoryScore {
  category : String
  passed : Int32
  total : Int32
}

///|
/// Full conformance evaluation report across all executed vectors.
#derive(Debug, Eq)
pub struct ConformanceReport {
  results : Array[VectorResult]
  passed : Int32
  failed : Int32
  by_category : Array[CategoryScore]
}

///|
pub fn ConformanceReport::total(self : ConformanceReport) -> Int32 {
  self.passed + self.failed
}

///|
pub fn ConformanceReport::is_perfect(self : ConformanceReport) -> Bool {
  self.failed == 0 && self.passed > 0
}

///|
pub fn ConformanceReport::pass_rate_percent(self : ConformanceReport) -> Double {
  let t = self.total()
  if t == 0 {
    0.0
  } else {
    self.passed.to_double() * 100.0 / t.to_double()
  }
}

///|
pub fn ConformanceReport::format_summary(self : ConformanceReport) -> String {
  let buf = StringBuilder()
  buf.write_string(
    "=== XML-RPC Conformance Report: \{self.passed}/\{self.total()} PASSED ===\n",
  )
  for cs in self.by_category {
    buf.write_string("  - \{cs.category}: \{cs.passed}/\{cs.total}\n")
  }
  if self.failed > 0 {
    buf.write_string("Failures:\n")
    for r in self.results {
      if !r.passed {
        buf.write_string("  [FAIL] \{r.id}: \{r.detail}\n")
      }
    }
  }
  buf.to_string()
}

///|
/// Execute a single `ConformanceVector` against `Lxxbv/xmlrpc` and `Lxxbv/xmlrpc/http`.
pub fn run_vector(vec : ConformanceVector) -> VectorResult {
  let accepted = match vec.target {
    DecodeValue =>
      try {
        let _ = @xmlrpc.decode_value(vec.payload)
        true
      } catch {
        _ => false
      }
    DecodeCall =>
      try {
        let _ = @xmlrpc.decode_call(vec.payload)
        true
      } catch {
        _ => false
      }
    DecodeResponse =>
      try {
        let _ = @xmlrpc.decode_response(vec.payload)
        true
      } catch {
        _ => false
      }
    DecodeHttpRequest =>
      try {
        let _ = @http.decode_http_request(@utf8.encode(vec.payload))
        true
      } catch {
        _ => false
      }
    DecodeHttpResponse =>
      try {
        let _ = @http.decode_http_response(@utf8.encode(vec.payload))
        true
      } catch {
        _ => false
      }
  }
  let passed = match vec.expected {
    ExpectAccept => accepted
    ExpectReject => !accepted
  }
  let detail = if passed {
    "OK (\{vec.description})"
  } else {
    match vec.expected {
      ExpectAccept => "expected ACCEPT but was REJECTED: \{vec.description}"
      ExpectReject => "expected REJECT but was ACCEPTED: \{vec.description}"
    }
  }
  { id: vec.id, category: vec.category, passed, detail, }
}

///|
/// Run a list of conformance vectors and aggregate per-category scores.
pub fn run_suite(vectors : Array[ConformanceVector]) -> ConformanceReport {
  let results : Array[VectorResult] = []
  let mut passed = 0
  let mut failed = 0
  let cat_pass : Map[String, Int32] = Map([])
  let cat_total : Map[String, Int32] = Map([])
  for vec in vectors {
    let r = run_vector(vec)
    let cname = vec.category.label()
    cat_total.set(cname, cat_total.get(cname).unwrap_or(0) + 1)
    if r.passed {
      passed += 1
      cat_pass.set(cname, cat_pass.get(cname).unwrap_or(0) + 1)
    } else {
      failed += 1
    }
    results.push(r)
  }
  let keys : Array[String] = []
  for k, _ in cat_total {
    keys.push(k)
  }
  keys.sort()
  let by_category : Array[CategoryScore] = []
  for k in keys {
    by_category.push({
      category: k,
      passed: cat_pass.get(k).unwrap_or(0),
      total: cat_total.get(k).unwrap_or(0),
    })
  }
  { results, passed, failed, by_category, }
}

///|
/// Run the full built-in XML-RPC 1999 / XML 1.0 / HTTP conformance suite.
pub fn run_full_conformance() -> ConformanceReport {
  run_suite(all_vectors())
}
