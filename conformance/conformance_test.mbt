///|
test "built-in XML-RPC 1999 + XML 1.0 + HTTP conformance suite passes 100%" {
  let report = @conformance.run_full_conformance()
  assert_true(report.is_perfect())
  assert_eq(report.total(), 50)
  assert_eq(report.passed, 50)
  assert_eq(report.failed, 0)
  assert_true(report.format_summary().contains("50/50 PASSED"))
}
