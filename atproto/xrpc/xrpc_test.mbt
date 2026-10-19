// Provenance: the wire rules come from packages/xrpc/src/util.ts and
// packages/lex/lex-client/src/{xrpc,errors}.ts in bluesky-social/atproto.

///|
fn nsid(text : String) -> @syntax.Nsid raise Error {
  @syntax.Nsid::parse(text)
}

///|
/// A query is a GET and a procedure is a POST, and nothing else decides it.
test "the path is /xrpc/<nsid>, and the verb follows the def type" {
  let get = @xrpc.build_request(
    "https://bsky.social",
    nsid("app.bsky.feed.getTimeline"),
    Query,
  )
  assert_eq(get.url, "https://bsky.social/xrpc/app.bsky.feed.getTimeline")
  assert_eq(get.http_method, "GET")
  let post = @xrpc.build_request(
    "https://bsky.social",
    nsid("com.atproto.repo.createRecord"),
    Procedure,
  )
  assert_eq(post.url, "https://bsky.social/xrpc/com.atproto.repo.createRecord")
  assert_eq(post.http_method, "POST")
}

///|
/// Callers paste service URLs out of configuration, and one arriving with a
/// trailing slash should not produce `//xrpc/`.
test "a trailing slash on the service is tolerated" {
  let request = @xrpc.build_request(
    "https://bsky.social/",
    nsid("com.atproto.server.describeServer"),
    Query,
  )
  assert_eq(
    request.url,
    "https://bsky.social/xrpc/com.atproto.server.describeServer",
  )
}

///|
/// Arrays are REPEATED KEYS. Not comma-joined, not `key[]` -- both of which are
/// plausible and neither of which a PDS understands.
test "arrays serialize as repeated keys" {
  let params = @xrpc.Params::new()
  params.put_strings("uris", Some(["at://a", "at://b"]))
  assert_eq(params.encode(), "uris=at%3A%2F%2Fa&uris=at%3A%2F%2Fb")
}

///|
/// Booleans are `true`/`false`. Slack accepts `1`/`0` too and this protocol
/// does not, so there is no style to choose.
test "booleans and integers take their obvious spellings" {
  let params = @xrpc.Params::new()
  params.put_bool("reverse", Some(true))
  params.put_bool("includePins", Some(false))
  params.put_int("limit", Some(50L))
  assert_eq(params.encode(), "reverse=true&includePins=false&limit=50")
}

///|
/// The point of `Params` over a map: an absent optional argument vanishes
/// rather than becoming an empty value. Every generated call is a column of
/// these, and `?cursor=` would mean a cursor that is the empty string.
test "absent arguments are dropped, not stringified" {
  let params = @xrpc.Params::new()
  params.put_string("actor", Some("alice.bsky.social"))
  params.put_string("cursor", None)
  params.put_int("limit", None)
  params.put_bool("reverse", None)
  params.put_strings("tags", None)
  assert_eq(params.encode(), "actor=alice.bsky.social")
  // An empty array also contributes nothing, for the same reason.
  params.put_strings("tags", Some([]))
  assert_eq(params.encode(), "actor=alice.bsky.social")
}

///|
/// Percent-encoding goes through UTF-8, not UTF-16 code units. Getting this
/// wrong is invisible until somebody searches for a word with an accent in it.
test "percent-encoding is over UTF-8 bytes" {
  assert_eq(@xrpc.percent_encode("café"), "caf%C3%A9")
  assert_eq(@xrpc.percent_encode("日本語"), "%E6%97%A5%E6%9C%AC%E8%AA%9E")
  // Outside the Basic Multilingual Plane, where a UTF-16 string holds a
  // surrogate PAIR and a naive encoder emits two broken sequences.
  assert_eq(@xrpc.percent_encode("🦋"), "%F0%9F%A6%8B")
  // The unreserved set is left alone, `~` included.
  assert_eq(@xrpc.percent_encode("aZ09-._~"), "aZ09-._~")
  assert_eq(@xrpc.percent_encode("a b&c=d"), "a%20b%26c%3Dd")
}

///|
/// A procedure's `parameters` still go in the URL even though its input is a
/// body -- which surprises people writing an XRPC client for the first time.
test "a procedure carries both a query string and a body" {
  let params = @xrpc.Params::new()
  params.put_string("repo", Some("did:plc:abc"))
  let request = @xrpc.build_request(
    "https://bsky.social",
    nsid("com.atproto.repo.createRecord"),
    Procedure,
    params~,
    body=Json(Obj({ "text": Str("hi") })),
  )
  assert_eq(
    request.url,
    "https://bsky.social/xrpc/com.atproto.repo.createRecord?repo=did%3Aplc%3Aabc",
  )
  assert_eq(request.body_text(), "{\"text\":\"hi\"}")
  assert_eq(request.headers.get("content-type"), Some("application/json"))
}

///|
/// `Content-Length` is the UTF-8 byte count, not the string length. A body with
/// one accented character disagrees with itself otherwise.
test "content-length counts bytes, not characters" {
  let request = @xrpc.build_request(
    "https://bsky.social",
    nsid("com.atproto.repo.createRecord"),
    Procedure,
    body=Json(Obj({ "text": Str("café") })),
  )
  assert_eq(request.body_text(), "{\"text\":\"café\"}")
  assert_eq(request.content_length(), 16)
  assert_eq(request.headers.get("content-length"), Some("16"))
}

///|
/// A blob upload sends raw bytes with the caller's media type -- never guessed
/// from the content, and never JSON-wrapped.
test "a blob body is bytes with a declared type" {
  let request = @xrpc.build_request(
    "https://bsky.social",
    nsid("com.atproto.repo.uploadBlob"),
    Procedure,
    body=Blob(bytes=b"\x89PNG\r\n", mime_type="image/png"),
  )
  assert_eq(request.headers.get("content-type"), Some("image/png"))
  assert_eq(request.body, b"\x89PNG\r\n")
  assert_eq(request.content_length(), 6)
}

///|
test "a bearer credential becomes an Authorization header" {
  let request = @xrpc.build_request(
    "https://bsky.social",
    nsid("com.atproto.server.getSession"),
    Query,
    credential=Bearer("jwt-goes-here"),
  )
  assert_eq(request.headers.get("authorization"), Some("Bearer jwt-goes-here"))
  // ... and the token is nowhere else.
  assert_false(request.url.contains("jwt-goes-here"))
  assert_eq(request.body_text(), "")
  // Anonymous is the default, and sends no header at all.
  let open_ = @xrpc.build_request(
    "https://public.api.bsky.app",
    nsid("app.bsky.feed.getPosts"),
    Query,
  )
  assert_true(open_.headers.get("authorization") is None)
}

///|
/// A 2xx body decodes into the data model. That is the whole happy path.
test "a 2xx decodes" {
  let response = response_of(
    200, "{\"did\":\"did:plc:abc\",\"handle\":\"a.test\"}",
  )
  let value = @xrpc.interpret(response)
  assert_eq(value.get("handle").unwrap().as_string(), Some("a.test"))
}

///|
/// A 2xx with no body is a call that returns nothing -- `deleteSession`,
/// `updateHandle`. Null is the honest value, not a decode error.
test "an empty 2xx body is null, not an error" {
  assert_true(@xrpc.interpret(response_of(200, "")) is Null)
}

///|
/// The error envelope is `{error, message}`; `error` is what to branch on.
test "a non-2xx becomes a Status carrying the declared error name" {
  try
    @xrpc.interpret(
      response_of(
        400, "{\"error\":\"InvalidSwap\",\"message\":\"swapCommit did not match\"}",
      ),
    )
    |> ignore
  catch {
    e => {
      assert_eq(e.error_name(), "InvalidSwap")
      assert_eq(e.status(), Some(400))
      assert_eq(e.message(), Some("swapCommit did not match"))
      assert_eq(e.describe_error(), "400 InvalidSwap: swapCommit did not match")
      assert_false(e.should_retry())
    }
  } noraise {
    _ => fail("expected a raise")
  }
}

///|
/// A failing server is often failing through a proxy, so the body may be HTML.
/// Turning that into a JSON parse error would hide the status, which is the
/// only useful thing in it.
test "a non-JSON error body does not hide the status" {
  try
    @xrpc.interpret(response_of(502, "<html>502 Bad Gateway</html>")) |> ignore
  catch {
    e => {
      assert_eq(e.status(), Some(502))
      // No `error` field, so the name comes from the status table.
      assert_eq(e.error_name(), "UpstreamFailure")
      assert_true(e.should_retry())
    }
  } noraise {
    _ => fail("expected a raise")
  }
  // ... and an empty body likewise.
  try @xrpc.interpret(response_of(503, "")) |> ignore catch {
    e => assert_eq(e.error_name(), "NotEnoughResources")
  } noraise {
    _ => fail("expected a raise")
  }
}

///|
/// A 429 is its own variant, because it is the one status a caller handles by
/// waiting rather than by giving up.
test "a 429 is a rate limit, with the wait if the server said" {
  let response : @xrpc.HttpResponse = {
    status: 429,
    headers: { "retry-after": "30" },
    body: @utf8.encode("{\"error\":\"RateLimitExceeded\"}"),
  }
  try @xrpc.interpret(response) |> ignore catch {
    e => {
      assert_true(e is RateLimited(..))
      assert_eq(e.retry_after_millis(), Some(30000L))
      assert_true(e.should_retry())
      assert_eq(e.status(), Some(429))
    }
  } noraise {
    _ => fail("expected a raise")
  }
  // Without the header there is no wait to report, and the caller uses its own
  // backoff rather than a guess from this library.
  try @xrpc.interpret(response_of(429, "")) |> ignore catch {
    e => {
      assert_true(e.retry_after_millis() is None)
      assert_eq(e.error_name(), "RateLimitExceeded")
    }
  } noraise {
    _ => fail("expected a raise")
  }
}

///|
/// The HTTP-date form of `Retry-After` needs a clock to turn into a duration,
/// and this package does not have one -- so it degrades to "no advice" rather
/// than to a wrong number.
test "an HTTP-date Retry-After is declined, not misread" {
  let response : @xrpc.HttpResponse = {
    status: 429,
    headers: { "retry-after": "Wed, 21 Oct 2015 07:28:00 GMT" },
    body: b"",
  }
  try @xrpc.interpret(response) |> ignore catch {
    e => assert_true(e.retry_after_millis() is None)
  } noraise {
    _ => fail("expected a raise")
  }
}

///|
/// The refresh trigger. Not just 401: a PDS may answer 400 with `ExpiredToken`,
/// and a client checking only the status would log the user out instead of
/// refreshing.
test "an expired token is a 401 OR a 400 that says so" {
  fn expired(status : Int32, body : String) -> Bool {
    try {
      @xrpc.interpret(response_of(status, body)) |> ignore
      false
    } catch {
      e => e.is_expired_token()
    }
  }

  assert_true(expired(401, "{\"error\":\"ExpiredToken\"}"))
  assert_true(expired(401, "{\"error\":\"AuthenticationRequired\"}"))
  assert_true(expired(400, "{\"error\":\"ExpiredToken\"}"))
  // A 400 about anything else is not an expired token.
  assert_false(expired(400, "{\"error\":\"InvalidRequest\"}"))
  assert_false(expired(403, "{\"error\":\"Forbidden\"}"))
}

///|
/// The retryable set is upstream's `RETRYABLE_HTTP_STATUS_CODES`.
test "only some failures are worth sending again" {
  fn retryable(status : Int32) -> Bool {
    try {
      @xrpc.interpret(response_of(status, "")) |> ignore
      false
    } catch {
      e => e.should_retry()
    }
  }

  for status in [408, 425, 429, 500, 502, 503, 504, 522, 524] {
    assert_true(retryable(status), msg=status.to_string())
  }
  for status in [400, 401, 403, 404, 409, 413, 422, 501] {
    assert_false(retryable(status), msg=status.to_string())
  }
  // A transport failure may never have reached the server.
  assert_true(
    @xrpc.XrpcError::RequestFailed("connection refused").should_retry(),
  )
  // A body that did not match the schema will not match it next time either.
  assert_false(@xrpc.XrpcError::Encode("bad argument").should_retry())
}

///|
/// A 2xx whose body is not JSON is bytes, and the same status handling applies
/// to it -- `getBlob` can be rate limited too.
test "a non-JSON 2xx comes back as bytes" {
  let response : @xrpc.HttpResponse = {
    status: 200,
    headers: { "content-type": "image/png" },
    body: b"\x89PNG",
  }
  assert_eq(@xrpc.interpret_bytes(response), b"\x89PNG")
  try
    @xrpc.interpret_bytes(response_of(404, "{\"error\":\"BlobNotFound\"}"))
    |> ignore
  catch {
    e => assert_eq(e.error_name(), "BlobNotFound")
  } noraise {
    _ => fail("expected a raise")
  }
}

///|
/// The media type is read without its parameters, since servers vary on
/// whether they send a charset.
test "the content type drops its parameters" {
  let with_charset : @xrpc.HttpResponse = {
    status: 200,
    headers: { "content-type": "application/json; charset=utf-8" },
    body: b"",
  }
  assert_eq(with_charset.content_type(), Some("application/json"))
  let bare : @xrpc.HttpResponse = {
    status: 200,
    headers: { "content-type": "APPLICATION/JSON" },
    body: b"",
  }
  assert_eq(bare.content_type(), Some("application/json"))
  assert_true(response_of(200, "").content_type() is None)
}

///|
fn response_of(status : Int32, body : String) -> @xrpc.HttpResponse {
  { status, headers: Map([]), body: @utf8.encode(body), }
}
