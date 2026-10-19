// The transport seam, exercised through an actual `async` call.
//
// Everything about building a request and reading a response is already tested
// in `@xrpc`, on four backends, with no runtime. What is left -- and what can
// only be checked here -- is that the trait actually composes: that a value
// implementing `@xrpc.Transport` can be held as `&@xrpc.Transport`, awaited,
// and driven through a sequence.

///|
/// A caller does not hold a `FakeTransport`; it holds a `&@xrpc.Transport` and
/// does not know what is behind it. If the trait object did not work, nothing
/// else in the library could be written.
async fn send_through(
  transport : &@xrpc.Transport,
  request : @xrpc.HttpRequest,
) -> @xrpc.HttpResponse {
  transport.send(request)
}

///|
fn request_for(nsid : String) -> @xrpc.HttpRequest {
  @xrpc.build_request(
    "https://bsky.social",
    @syntax.Nsid::unchecked(nsid),
    Query,
  )
}

///|
async test "a scripted transport answers in order, behind a trait object" {
  let fake = @testing.FakeTransport::ok([
    "{\"did\":\"did:plc:one\"}", "{\"did\":\"did:plc:two\"}",
  ])
  let first = send_through(fake, request_for("com.atproto.server.getSession"))
  let second = send_through(
    fake,
    request_for("com.atproto.identity.resolveHandle"),
  )
  assert_eq(
    @xrpc.interpret(first).get("did").unwrap().as_string(),
    Some("did:plc:one"),
  )
  assert_eq(
    @xrpc.interpret(second).get("did").unwrap().as_string(),
    Some("did:plc:two"),
  )
  // What went out is recorded, which is usually the more interesting half.
  assert_eq(fake.sent_count(), 2)
  assert_eq(fake.nsid_of(0), "com.atproto.server.getSession")
  assert_eq(fake.nsid_of(1), "com.atproto.identity.resolveHandle")
  assert_eq(@xrpc.Transport::describe(fake), "fake transport")
}

///|
/// An error response travels through the transport untouched and is interpreted
/// above it -- the transport itself has no opinion about status codes.
async test "a failure is the caller's to interpret, not the transport's" {
  let fake = @testing.FakeTransport::new([
    @testing.error_response(
      400,
      "InvalidSwap",
      message="swapCommit did not match",
    ),
  ])
  let response = send_through(fake, request_for("com.atproto.repo.putRecord"))
  assert_eq(response.status, 400)
  try @xrpc.interpret(response) |> ignore catch {
    e => {
      assert_eq(e.error_name(), "InvalidSwap")
      assert_eq(e.message(), Some("swapCommit did not match"))
    }
  } noraise {
    _ => fail("expected a raise")
  }
}

///|
/// The rate-limit path end to end, since it is the one a caller is expected to
/// act on rather than give up over.
async test "a rate limit arrives with its retry advice intact" {
  let fake = @testing.FakeTransport::new([@testing.rate_limited(30)])
  let response = send_through(fake, request_for("app.bsky.feed.getTimeline"))
  try @xrpc.interpret(response) |> ignore catch {
    e => {
      assert_true(e.should_retry())
      assert_eq(e.retry_after_millis(), Some(30000L))
    }
  } noraise {
    _ => fail("expected a raise")
  }
}

///|
/// The real transport is constructible and describes itself. It is not driven
/// against a server here -- that needs a loopback listener, and is what
/// `ext/cmd/main` is for.
test "the native transport satisfies the trait" {
  let http : &@xrpc.Transport = @transport.HttpTransport::new(
    description="https://bsky.social",
  )
  assert_eq(http.describe(), "https://bsky.social")
}
