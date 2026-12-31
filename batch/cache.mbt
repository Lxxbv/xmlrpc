///|
/// Runtime hit/miss/eviction statistics for `ResponseCache`.
#derive(Debug, Eq)
pub struct CacheStats {
  mut hits : Int32
  mut misses : Int32
  mut evictions : Int32
  mut expirations : Int32
  mut invalidations : Int32
}

///|
pub fn CacheStats::new() -> CacheStats {
  { hits: 0, misses: 0, evictions: 0, expirations: 0, invalidations: 0, }
}

///|
pub struct CacheEntry {
  method_name : String
  value : @xmlrpc.Value
  expires_at_ms : Int64
  mut last_used_tick : Int64
}

///|
/// Deterministic LRU + TTL cache keyed by order-independent XML-RPC call fingerprints.
/// Uses an injectable logical clock (milliseconds) for 100% pure cross-backend determinism.
pub struct ResponseCache {
  max_entries : Int32
  ttl_ms : Int64
  entries : Map[String, CacheEntry]
  mut tick : Int64
  stats : CacheStats
}

///|
pub fn ResponseCache::new(
  max_entries~ : Int32 = 256,
  ttl_ms~ : Int64 = 60000L,
) -> ResponseCache {
  let cap = if max_entries < 1 { 1 } else { max_entries }
  {
    max_entries: cap,
    ttl_ms: if ttl_ms < 0L {
      0L
    } else {
      ttl_ms
    },
    entries: Map([]),
    tick: 0L,
    stats: CacheStats::new(),
  }
}

///|
pub fn ResponseCache::len(self : ResponseCache) -> Int32 {
  self.entries.length()
}

///|
pub fn ResponseCache::stats(self : ResponseCache) -> CacheStats {
  self.stats
}

///|
/// Look up a cached value for `call` at logical time `now_ms`.
pub fn ResponseCache::get(
  self : ResponseCache,
  call : @xmlrpc.MethodCall,
  now_ms : Int64,
) -> @xmlrpc.Value? {
  let key = @inspect.fingerprint_call(call)
  match self.entries.get(key) {
    None => {
      self.stats.misses += 1
      None
    }
    Some(entry) =>
      if self.ttl_ms > 0L && now_ms >= entry.expires_at_ms {
        self.entries.remove(key)
        self.stats.expirations += 1
        self.stats.misses += 1
        None
      } else {
        self.tick += 1L
        entry.last_used_tick = self.tick
        self.stats.hits += 1
        Some(entry.value)
      }
  }
}

///|
fn ResponseCache::evict_lru(self : ResponseCache) -> Unit {
  let mut oldest_key : String? = None
  let mut oldest_tick : Int64 = 9223372036854775807L
  for k, entry in self.entries {
    if entry.last_used_tick < oldest_tick {
      oldest_tick = entry.last_used_tick
      oldest_key = Some(k)
    }
  }
  match oldest_key {
    Some(k) => {
      self.entries.remove(k)
      self.stats.evictions += 1
    }
    None => ()
  }
}

///|
/// Insert or update a cached response value for `call` at logical time `now_ms`.
pub fn ResponseCache::put(
  self : ResponseCache,
  call : @xmlrpc.MethodCall,
  value : @xmlrpc.Value,
  now_ms : Int64,
) -> Unit {
  let key = @inspect.fingerprint_call(call)
  if !self.entries.contains(key) && self.entries.length() >= self.max_entries {
    self.evict_lru()
  }
  self.tick += 1L
  self.entries.set(key, {
    method_name: call.method_name,
    value,
    expires_at_ms: now_ms + self.ttl_ms,
    last_used_tick: self.tick,
  })
}

///|
/// Remove all cached entries belonging to `method_name`. Returns count removed.
pub fn ResponseCache::invalidate_method(
  self : ResponseCache,
  method_name : String,
) -> Int32 {
  let to_remove : Array[String] = []
  for k, entry in self.entries {
    if entry.method_name == method_name {
      to_remove.push(k)
    }
  }
  for k in to_remove {
    self.entries.remove(k)
    self.stats.invalidations += 1
  }
  to_remove.length()
}

///|
/// Remove all expired entries at logical time `now_ms`. Returns count pruned.
pub fn ResponseCache::prune_expired(
  self : ResponseCache,
  now_ms : Int64,
) -> Int32 {
  if self.ttl_ms <= 0L {
    return 0
  }
  let to_remove : Array[String] = []
  for k, entry in self.entries {
    if now_ms >= entry.expires_at_ms {
      to_remove.push(k)
    }
  }
  for k in to_remove {
    self.entries.remove(k)
    self.stats.expirations += 1
  }
  to_remove.length()
}

///|
/// Clear all entries from the cache.
pub fn ResponseCache::clear(self : ResponseCache) -> Unit {
  self.entries.clear()
}

///|
/// Client wrapper that transparently caches responses for allowlisted idempotent methods.
pub struct CachedClient {
  client : @rpc.Client
  cache : ResponseCache
  cacheable_methods : Map[String, Bool]
  now_fn : () -> Int64
}

///|
pub fn CachedClient::new(
  client : @rpc.Client,
  cache : ResponseCache,
  cacheable_methods : Array[String],
  now_fn : () -> Int64,
) -> CachedClient {
  let set : Map[String, Bool] = Map([])
  for m in cacheable_methods {
    set.set(m, true)
  }
  { client, cache, cacheable_methods: set, now_fn, }
}

///|
pub fn CachedClient::call(
  self : CachedClient,
  method_name : String,
  params : Array[@xmlrpc.Value],
) -> @xmlrpc.Value raise @rpc.ClientError {
  let call_obj = @xmlrpc.MethodCall::new(method_name, params)
  let can_cache = self.cacheable_methods.contains(method_name)
  let now = (self.now_fn)()
  if can_cache {
    match self.cache.get(call_obj, now) {
      Some(v) => return v
      None => ()
    }
  }
  let val = self.client.call(method_name, params)
  if can_cache {
    self.cache.put(call_obj, val, now)
  }
  val
}
