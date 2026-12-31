///|
/// Encode HTTP Basic Authentication header value (`Basic <base64(user:pass)>`).
pub fn encode_basic_auth(username : String, password : String) -> String {
  let raw = @utf8.encode("\{username}:\{password}")
  "Basic " + @xmlrpc.base64_encode(raw)
}

///|
/// Decode an HTTP `Authorization: Basic ...` header into `(username, password)`.
pub fn decode_basic_auth(
  header_value : String,
) -> (String, String) raise HttpError {
  let trimmed = trim_ascii_ws(header_value)
  if !trimmed.has_prefix("Basic ") && !trimmed.has_prefix("basic ") {
    raise InvalidHeader("Authorization header must use Basic scheme")
  }
  let chars = trimmed.to_array()
  let b64_part = trim_ascii_ws(slice_chars(chars, 6, chars.length()))
  let decoded = @xmlrpc.base64_decode(b64_part) catch {
    _ => raise InvalidHeader("invalid Base64 in Basic Authorization header")
  }
  let creds = decode_utf8_bytes(decoded)
  let c_chars = creds.to_array()
  let colon = find_char(c_chars, ':', 0)
  if colon < 0 {
    raise InvalidHeader("Basic credentials missing ':' separator")
  }
  (
    slice_chars(c_chars, 0, colon),
    slice_chars(c_chars, colon + 1, c_chars.length()),
  )
}

///|
/// Policy options for `HttpRouter`.
#derive(Debug, Eq)
pub(all) struct RouterConfig {
  max_body_bytes : Int32
  server_name : String
  require_basic_auth : (String, String)?
}

///|
pub fn RouterConfig::default() -> RouterConfig {
  {
    max_body_bytes: 1048576,
    server_name: "Lxxbv-xmlrpc/0.2.0",
    require_basic_auth: None,
  }
}

///|
/// Runtime request counters tracked by `HttpRouter`.
#derive(Debug, Eq)
pub struct RouterStats {
  mut total_requests : Int32
  mut status_200 : Int32
  mut status_400 : Int32
  mut status_401 : Int32
  mut status_404 : Int32
  mut status_405 : Int32
  mut status_413 : Int32
}

///|
pub fn RouterStats::new() -> RouterStats {
  {
    total_requests: 0,
    status_200: 0,
    status_400: 0,
    status_401: 0,
    status_404: 0,
    status_405: 0,
    status_413: 0,
  }
}

///|
/// Multi-endpoint XML-RPC HTTP/1.1 router supporting multiple paths,
/// Basic Auth enforcement, payload size limits, and request metrics.
pub struct HttpRouter {
  endpoints : Map[String, @rpc.Dispatcher]
  config : RouterConfig
  stats : RouterStats
}

///|
pub fn HttpRouter::new(
  config~ : RouterConfig = RouterConfig::default(),
) -> HttpRouter {
  { endpoints: Map([]), config, stats: RouterStats::new(), }
}

///|
/// Mount a `@rpc.Dispatcher` at an HTTP path (e.g. `"/RPC2"` or `"/api/v1"`).
pub fn HttpRouter::mount(
  self : HttpRouter,
  path : String,
  dispatcher : @rpc.Dispatcher,
) -> Unit {
  self.endpoints.set(path, dispatcher)
}

///|
pub fn HttpRouter::stats(self : HttpRouter) -> RouterStats {
  self.stats
}

///|
fn extract_raw_header(raw : Bytes, header_name : String) -> String? {
  match find_header_body_split(raw) {
    None => None
    Some((head_end, _)) =>
      try {
        let head_str = decode_utf8_bytes(slice_bytes(raw, 0, head_end))
        let lines = split_lines(head_str)
        let headers = parse_headers(lines)
        headers.get(ascii_lower(header_name))
      } catch {
        _ => None
      }
  }
}

///|
/// Route a raw HTTP/1.1 request frame to the mounted XML-RPC endpoint.
pub fn HttpRouter::handle(self : HttpRouter, raw : Bytes) -> Bytes {
  self.stats.total_requests += 1
  // Enforce Basic Auth if configured
  match self.config.require_basic_auth {
    Some((expected_user, expected_pass)) => {
      let authorized = match extract_raw_header(raw, "authorization") {
        Some(auth_hdr) =>
          try {
            let (u, p) = decode_basic_auth(auth_hdr)
            u == expected_user && p == expected_pass
          } catch {
            _ => false
          }
        None => false
      }
      if !authorized {
        self.stats.status_401 += 1
        return encode_http_response({
          status_code: 401,
          reason: "Unauthorized",
          server: self.config.server_name,
          body: "Unauthorized",
        })
      }
    }
    None => ()
  }
  // Parse and validate request frame
  let req = decode_http_request(raw) catch {
    MethodNotAllowed(msg) => {
      self.stats.status_405 += 1
      return encode_http_response({
        status_code: 405,
        reason: "Method Not Allowed",
        server: self.config.server_name,
        body: msg,
      })
    }
    e => {
      self.stats.status_400 += 1
      return encode_http_response({
        status_code: 400,
        reason: "Bad Request",
        server: self.config.server_name,
        body: Debug::to_repr(e).to_string(),
      })
    }
  }
  // Enforce max body size limit
  if @utf8.encode(req.body).length() > self.config.max_body_bytes {
    self.stats.status_413 += 1
    return encode_http_response({
      status_code: 413,
      reason: "Payload Too Large",
      server: self.config.server_name,
      body: "Payload exceeds max_body_bytes limit",
    })
  }
  // Strip optional query string before matching mounted endpoint path
  let p_chars = req.path.to_array()
  let q_idx = find_char(p_chars, '?', 0)
  let clean_path = if q_idx >= 0 {
    slice_chars(p_chars, 0, q_idx)
  } else {
    req.path
  }
  match self.endpoints.get(clean_path) {
    None => {
      self.stats.status_404 += 1
      encode_http_response({
        status_code: 404,
        reason: "Not Found",
        server: self.config.server_name,
        body: "Endpoint not found: \{clean_path}",
      })
    }
    Some(dispatcher) => {
      self.stats.status_200 += 1
      let resp_xml = dispatcher.handle_xml(req.body)
      encode_http_response({
        status_code: 200,
        reason: "OK",
        server: self.config.server_name,
        body: resp_xml,
      })
    }
  }
}
