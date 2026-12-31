///|
/// Exponential backoff and retry policy for XML-RPC clients.
#derive(Debug, Eq)
pub(all) struct RetryPolicy {
  max_attempts : Int32
  initial_delay_ms : Int32
  max_delay_ms : Int32
  backoff_factor : Int32
  retry_on_transport_error : Bool
  retryable_fault_codes : Array[Int32]
}

///|
pub fn RetryPolicy::default() -> RetryPolicy {
  {
    max_attempts: 3,
    initial_delay_ms: 100,
    max_delay_ms: 5000,
    backoff_factor: 2,
    retry_on_transport_error: true,
    retryable_fault_codes: [-32603, 503, 504],
  }
}

///|
pub fn RetryPolicy::no_retry() -> RetryPolicy {
  {
    max_attempts: 1,
    initial_delay_ms: 0,
    max_delay_ms: 0,
    backoff_factor: 1,
    retry_on_transport_error: false,
    retryable_fault_codes: [],
  }
}

///|
/// Compute the deterministic backoff delay (in milliseconds) before retry `attempt`
/// (1-based: attempt 1 -> initial_delay_ms, attempt 2 -> initial * factor, ...).
pub fn RetryPolicy::compute_delay_ms(
  self : RetryPolicy,
  attempt : Int32,
) -> Int32 {
  if attempt <= 0 || self.initial_delay_ms <= 0 {
    return 0
  }
  let mut delay : Int64 = self.initial_delay_ms.to_int64()
  let factor = (if self.backoff_factor < 1 { 1 } else { self.backoff_factor }).to_int64()
  let cap = (if self.max_delay_ms < self.initial_delay_ms {
    self.initial_delay_ms
  } else {
    self.max_delay_ms
  }).to_int64()
  for i = 1; i < attempt; i = i + 1 {
    delay = delay * factor
    if delay >= cap {
      return cap.to_int()
    }
  }
  if delay > cap {
    cap.to_int()
  } else {
    delay.to_int()
  }
}

///|
/// Check whether a `ClientError` is eligible for retry under this policy.
pub fn RetryPolicy::should_retry(
  self : RetryPolicy,
  err : @rpc.ClientError,
) -> Bool {
  match err {
    @rpc.TransportError(_) => self.retry_on_transport_error
    @rpc.RemoteFault(f) => {
      for code in self.retryable_fault_codes {
        if code == f.code {
          return true
        }
      }
      false
    }
    @rpc.CodecError(_) => false
  }
}

///|
/// Outcome record of a single execution attempt inside `RetryingClient`.
#derive(Debug, Eq)
pub struct AttemptRecord {
  attempt : Int32
  succeeded : Bool
  delay_before_ms : Int32
  error_summary : String?
}

///|
/// Detailed execution report returned by `RetryingClient::call_with_report`.
#derive(Debug, Eq)
pub struct RetryOutcome {
  result : Result[@xmlrpc.Value, @rpc.ClientError]
  attempts : Array[AttemptRecord]
  total_delay_ms : Int32
}

///|
pub fn RetryOutcome::attempt_count(self : RetryOutcome) -> Int32 {
  self.attempts.length()
}

///|
/// XML-RPC client wrapper with deterministic retry, backoff scheduling, and attempt auditing.
pub struct RetryingClient {
  client : @rpc.Client
  policy : RetryPolicy
  on_sleep : (Int32) -> Unit
}

///|
pub fn RetryingClient::new(
  client : @rpc.Client,
  policy~ : RetryPolicy = RetryPolicy::default(),
  on_sleep~ : (Int32) -> Unit = fn(_) { () },
) -> RetryingClient {
  { client, policy, on_sleep, }
}

///|
/// Invoke an XML-RPC method with automatic retries and return a full `RetryOutcome`.
pub fn RetryingClient::call_with_report(
  self : RetryingClient,
  method_name : String,
  params : Array[@xmlrpc.Value],
) -> RetryOutcome {
  let max_tries = if self.policy.max_attempts < 1 {
    1
  } else {
    self.policy.max_attempts
  }
  let attempts : Array[AttemptRecord] = []
  let mut total_delay = 0
  let mut last_err : @rpc.ClientError = @rpc.TransportError(
    "no attempts executed",
  )
  for i = 1; i <= max_tries; i = i + 1 {
    let delay = if i == 1 { 0 } else { self.policy.compute_delay_ms(i - 1) }
    if delay > 0 {
      (self.on_sleep)(delay)
      total_delay += delay
    }
    try {
      let val = self.client.call(method_name, params)
      attempts.push({
        attempt: i,
        succeeded: true,
        delay_before_ms: delay,
        error_summary: None,
      })
      return { result: Ok(val), attempts, total_delay_ms: total_delay, }
    } catch {
      e => {
        last_err = e
        attempts.push({
          attempt: i,
          succeeded: false,
          delay_before_ms: delay,
          error_summary: Some(Debug::to_repr(e).to_string()),
        })
        if i == max_tries || !self.policy.should_retry(e) {
          return { result: Err(e), attempts, total_delay_ms: total_delay, }
        }
      }
    }
  }
  { result: Err(last_err), attempts, total_delay_ms: total_delay, }
}

///|
/// Invoke an XML-RPC method with retries, raising the final `ClientError` on failure.
pub fn RetryingClient::call(
  self : RetryingClient,
  method_name : String,
  params : Array[@xmlrpc.Value],
) -> @xmlrpc.Value raise @rpc.ClientError {
  let outcome = self.call_with_report(method_name, params)
  match outcome.result {
    Ok(v) => v
    Err(e) => raise e
  }
}
