///|
test "RetryingClient exponential backoff and fault retry behavior" {
  let mut calls = 0
  let flaky = @rpc.Client::new(fn(_) {
    calls += 1
    if calls < 3 {
      Err("transient network timeout")
    } else {
      Ok(
        @xmlrpc.encode_response(
          @xmlrpc.MethodResponse::success(@xmlrpc.Value::int(99)),
        ) catch {
          _ => ""
        },
      )
    }
  })
  let slept : Array[Int32] = []
  let policy : @batch.RetryPolicy = {
    max_attempts: 4,
    initial_delay_ms: 50,
    max_delay_ms: 1000,
    backoff_factor: 2,
    retry_on_transport_error: true,
    retryable_fault_codes: [503],
  }
  let rc = @batch.RetryingClient::new(flaky, policy~, on_sleep=fn(ms) {
    slept.push(ms)
  })
  let outcome = rc.call_with_report("svc.ping", [])
  assert_eq(outcome.result, Ok(@xmlrpc.Value::int(99)))
  assert_eq(outcome.attempt_count(), 3)
  assert_eq(slept, [50, 100])
  assert_eq(outcome.total_delay_ms, 150)
}

///|
test "ResponseCache LRU eviction, TTL expiration, and CachedClient" {
  let mut backend_hits = 0
  let d = @rpc.Dispatcher::new()
  d.register_value("kv.get", fn(params) {
    backend_hits += 1
    match @rpc.expect_string(params, 0) {
      Ok(k) => Ok(@xmlrpc.Value::string("val:" + k))
      Err(f) => Err(f)
    }
  })
  let base_client = @rpc.Client::new(fn(req) { Ok(d.handle_xml(req)) })
  let mut clock : Int64 = 1000L
  let cache = @batch.ResponseCache::new(max_entries=2, ttl_ms=500L)
  let cached = @batch.CachedClient::new(base_client, cache, ["kv.get"], fn() {
    clock
  })

  // First call misses cache; second call hits cache
  assert_eq(
    cached.call("kv.get", [@xmlrpc.Value::string("a")]),
    @xmlrpc.Value::string("val:a"),
  )
  assert_eq(
    cached.call("kv.get", [@xmlrpc.Value::string("a")]),
    @xmlrpc.Value::string("val:a"),
  )
  assert_eq(backend_hits, 1)
  assert_eq(cache.stats().hits, 1)

  // Advance clock past TTL -> expires and re-fetches
  clock = 2000L
  assert_eq(
    cached.call("kv.get", [@xmlrpc.Value::string("a")]),
    @xmlrpc.Value::string("val:a"),
  )
  assert_eq(backend_hits, 2)
  assert_eq(cache.stats().expirations, 1)

  // Fill beyond max_entries=2 -> LRU eviction
  let _ = cached.call("kv.get", [@xmlrpc.Value::string("b")])
  let _ = cached.call("kv.get", [@xmlrpc.Value::string("c")])
  assert_eq(cache.len(), 2)
  assert_eq(cache.stats().evictions, 1)
}

///|
test "execute_batch ContinueOnError and FailFast strategies" {
  let d = @rpc.Dispatcher::new()
  d.register_value("ok.one", fn(_) { Ok(@xmlrpc.Value::int(1)) })
  d.register_value("bad.one", fn(_) { Err(@xmlrpc.Fault::new(500, "err")) })
  let client = @rpc.Client::new(fn(req) { Ok(d.handle_xml(req)) })

  let b = @batch.CallBatch::new()
    .add("ok.one", [])
    .add("bad.one", [])
    .add("ok.one", [])

  let r_cont = @batch.execute_batch(client, b, strategy=@batch.ContinueOnError)
  assert_eq(r_cont.succeeded, 2)
  assert_eq(r_cont.failed, 1)
  assert_eq(r_cont.skipped, 0)

  let r_fast = @batch.execute_batch(client, b, strategy=@batch.FailFast)
  assert_eq(r_fast.succeeded, 1)
  assert_eq(r_fast.failed, 1)
  assert_eq(r_fast.skipped, 1)
}
