///|
/// Failure handling strategy for client-side sequential batch execution.
#derive(Debug, Eq)
pub(all) enum BatchStrategy {
  /// Stop executing remaining calls after the first failure.
  FailFast
  /// Execute all calls regardless of individual failures and collect all outcomes.
  ContinueOnError
}

///|
/// Result of a single call inside a `BatchReport`.
#derive(Debug, Eq)
pub struct BatchItemResult {
  index : Int32
  method_name : String
  outcome : Result[@xmlrpc.Value, @rpc.ClientError]
}

///|
/// Aggregated report for a batch of independent standard XML-RPC calls.
#derive(Debug, Eq)
pub struct BatchReport {
  results : Array[BatchItemResult]
  succeeded : Int32
  failed : Int32
  skipped : Int32
}

///|
pub fn BatchReport::all_succeeded(self : BatchReport) -> Bool {
  self.failed == 0 && self.skipped == 0
}

///|
pub fn BatchReport::format_summary(self : BatchReport) -> String {
  let buf = StringBuilder()
  buf.write_string(
    "BatchReport: total=\{self.results.length() + self.skipped}, succeeded=\{self.succeeded}, failed=\{self.failed}, skipped=\{self.skipped}\n",
  )
  for item in self.results {
    match item.outcome {
      Ok(_) => buf.write_string("  [\{item.index}] \{item.method_name}: OK\n")
      Err(e) =>
        buf.write_string(
          "  [\{item.index}] \{item.method_name}: ERR(\{Debug::to_repr(e).to_string()})\n",
        )
    }
  }
  buf.to_string()
}

///|
/// Fluent builder for queuing independent standard XML-RPC `<methodCall>` requests.
pub struct CallBatch {
  calls : Array[@xmlrpc.MethodCall]
}

///|
pub fn CallBatch::new() -> CallBatch {
  { calls: [], }
}

///|
pub fn CallBatch::add(
  self : CallBatch,
  method_name : String,
  params : Array[@xmlrpc.Value],
) -> CallBatch {
  self.calls.push(@xmlrpc.MethodCall::new(method_name, params))
  self
}

///|
pub fn CallBatch::add_call(
  self : CallBatch,
  call : @xmlrpc.MethodCall,
) -> CallBatch {
  self.calls.push(call)
  self
}

///|
pub fn CallBatch::len(self : CallBatch) -> Int32 {
  self.calls.length()
}

///|
/// Execute all queued calls as independent standard XML-RPC calls through `client`.
pub fn execute_batch(
  client : @rpc.Client,
  batch : CallBatch,
  strategy~ : BatchStrategy = ContinueOnError,
) -> BatchReport {
  let results : Array[BatchItemResult] = []
  let mut succeeded = 0
  let mut failed = 0
  let mut skipped = 0
  for i = 0; i < batch.calls.length(); i = i + 1 {
    let c = batch.calls[i]
    let outcome : Result[@xmlrpc.Value, @rpc.ClientError] = Ok(
      client.call(c.method_name, c.params),
    ) catch {
      e => Err(e)
    }
    match outcome {
      Ok(_) => succeeded += 1
      Err(_) => failed += 1
    }
    results.push({ index: i, method_name: c.method_name, outcome, })
    if outcome is Err(_) && strategy == FailFast {
      skipped = batch.calls.length() - i - 1
      break
    }
  }
  { results, succeeded, failed, skipped, }
}
