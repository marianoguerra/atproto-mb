// The client, end to end over a scripted transport.
//
// The generated calls compiling proves their types line up. These prove they
// send the right request and read the right response -- and, for the session
// lifecycle, that the one piece of real behaviour in the client works: the
// refresh-and-retry.

///|
let session_body : String =
  #|{"did":"did:plc:7iza6de2dwap2sbkpav7c6c6","handle":"alice.bsky.social",
  #| "accessJwt":"access-1","refreshJwt":"refresh-1","email":"alice@example.com",
  #| "emailConfirmed":true,"active":true}

///|
/// The same, plus a DID document naming a PDS that is NOT the login host.
let session_with_pds : String =
  #|{"did":"did:plc:7iza6de2dwap2sbkpav7c6c6","handle":"alice.bsky.social",
  #| "accessJwt":"access-1","refreshJwt":"refresh-1","active":true,
  #| "didDoc":{"id":"did:plc:7iza6de2dwap2sbkpav7c6c6",
  #|           "alsoKnownAs":["at://alice.bsky.social"],
  #|           "service":[{"id":"#atproto_pds","type":"AtprotoPersonalDataServer",
  #|                       "serviceEndpoint":"https://shimeji.us-east.host.bsky.network"}]}}

///|
async test "login sends an app password and adopts the session" {
  let fake = @testing.FakeTransport::ok([session_body])
  let client = @client.Client::new(fake, service="https://bsky.social")
  let session = client.login(
    identifier="alice.bsky.social",
    password="app-password",
  )
  assert_eq(session.did.to_string(), "did:plc:7iza6de2dwap2sbkpav7c6c6")
  assert_eq(session.handle.to_string(), "alice.bsky.social")
  assert_eq(session.email, Some("alice@example.com"))
  // The request went where it should, with the credential in the body and not
  // the URL.
  assert_eq(fake.nsid_of(0), "com.atproto.server.createSession")
  assert_eq(fake.request(0).http_method, "POST")
  assert_true(fake.body_of(0).contains("app-password"))
  assert_false(fake.request(0).url.contains("app-password"))
  // ... and the client is now authenticated.
  assert_true(client.session() is Some(_))
  assert_eq(
    client.did().unwrap().to_string(),
    "did:plc:7iza6de2dwap2sbkpav7c6c6",
  )
}

///|
/// Requests go to the account's PDS, not the host it logged in to. As soon as
/// an account is not on `bsky.social` itself these differ, which is the normal
/// case -- entryway issues the session and the account lives elsewhere.
async test "requests route to the PDS from the DID document" {
  let fake = @testing.FakeTransport::ok([session_with_pds, "{\"count\":3}"])
  let client = @client.Client::new(fake, service="https://bsky.social")
  client.login(identifier="alice.bsky.social", password="pw") |> ignore
  assert_eq(client.endpoint(), "https://shimeji.us-east.host.bsky.network")
  client.notification_get_unread_count() |> ignore
  assert_true(
    fake.request(1).url.has_prefix(
      "https://shimeji.us-east.host.bsky.network/xrpc/",
    ),
  )
  // The login itself still went to the configured service: there was no
  // session yet to say otherwise.
  assert_true(fake.request(0).url.has_prefix("https://bsky.social/xrpc/"))
}

///|
/// A generated query: labelled arguments in, a typed response out.
async test "a query spells its parameters and decodes its output" {
  let feed_body =
    #|{"cursor":"page-2","feed":[{"post":{
    #|  "uri":"at://did:plc:abc/app.bsky.feed.post/3jzfcijpj2z2a",
    #|  "cid":"bafyreidfayvfuwqa2to2ujkxmgphvzz5xshbeezm2mfpvfhhzuq6f4sxrq",
    #|  "author":{"did":"did:plc:abc","handle":"bob.test"},
    #|  "record":{"$type":"app.bsky.feed.post","text":"hi"},
    #|  "indexedAt":"2024-01-01T00:00:00.000Z"}}]}
  let fake = @testing.FakeTransport::ok([feed_body])
  let client = @client.Client::new(fake, auth=Bearer("token"))
  let out = client.feed_get_author_feed(
    actor=Handle(@syntax.Handle::parse("bob.test")),
    limit=30,
    filter=PostsWithMedia,
  )
  assert_eq(out.cursor, Some("page-2"))
  assert_eq(out.feed.length(), 1)
  // Typed all the way down: the author's handle is a `Handle`, the timestamp a
  // `Datetime`, the uri an `AtUri`.
  let post = out.feed[0].post
  assert_eq(post.author.handle.to_string(), "bob.test")
  assert_eq(post.indexed_at.parts().year, 2024)
  assert_eq(post.uri.rkey().unwrap().to_string(), "3jzfcijpj2z2a")
  // The parameters went into the query string, in the protocol's spelling.
  let query = fake.query_of(0)
  assert_true(query.contains("actor=bob.test"), msg=query)
  assert_true(query.contains("limit=30"), msg=query)
  assert_true(query.contains("filter=posts_with_media"), msg=query)
  assert_eq(fake.request(0).http_method, "GET")
  assert_eq(fake.header_of(0, "authorization"), Some("Bearer token"))
}

///|
/// A generated procedure: the input is its own generated struct, built with a
/// constructor rather than a map literal.
async test "a procedure sends a typed body" {
  let created =
    #|{"uri":"at://did:plc:abc/app.bsky.feed.post/3jzfcijpj2z2a",
    #| "cid":"bafyreidfayvfuwqa2to2ujkxmgphvzz5xshbeezm2mfpvfhhzuq6f4sxrq",
    #| "validationStatus":"valid"}
  let fake = @testing.FakeTransport::ok([created])
  let client = @client.Client::new(fake, auth=Bearer("token"))
  let post = @app_bsky.FeedPost::new(
    text="hello",
    created_at=@syntax.Datetime::from_epoch_millis(0L),
    langs=[@syntax.Language::parse("en")],
  )
  let out = client.repo_create_record(
    input=@com_atproto.RepoCreateRecordInput::new(
      repo=Did(@syntax.Did::parse("did:plc:abc")),
      collection=@syntax.Nsid::parse("app.bsky.feed.post"),
      record=post.to_lex(),
    ),
  )
  assert_eq(out.uri.collection().unwrap().to_string(), "app.bsky.feed.post")
  assert_true(out.validation_status is Some(Valid))
  // The body is the record, with its `$type`, and nothing this library invented.
  let sent = @data.LexValue::parse(fake.body_of(0))
  assert_eq(
    sent.get("collection").unwrap().as_string(),
    Some("app.bsky.feed.post"),
  )
  let record = sent.get("record").unwrap()
  assert_eq(record.type_tag(), Some("app.bsky.feed.post"))
  assert_eq(record.get("text").unwrap().as_string(), Some("hello"))
  assert_eq(record.get("langs").unwrap().stringify(), "[\"en\"]")
  assert_eq(fake.request(0).http_method, "POST")
}

///|
/// The one piece of real behaviour in the client. An expired access token is
/// refreshed and the original call retried, once, transparently.
async test "an expired token is refreshed and the call retried" {
  let refreshed =
    #|{"did":"did:plc:7iza6de2dwap2sbkpav7c6c6","handle":"alice.bsky.social",
    #| "accessJwt":"access-2","refreshJwt":"refresh-2","active":true}
  let saved = []
  let fake = @testing.FakeTransport::new([
    @testing.json_response(session_body),
    @testing.error_response(400, "ExpiredToken", message="Token has expired"),
    @testing.json_response(refreshed),
    @testing.json_response("{\"count\":7}"),
  ])
  let client = @client.Client::new(fake, service="https://bsky.social", on_session=session => {
    saved.push(session.access_jwt)
  })
  client.login(identifier="alice.bsky.social", password="pw") |> ignore
  let out = client.notification_get_unread_count()
  assert_eq(out.count, 7L)

  // Four requests: login, the call that failed, the refresh, the retry.
  assert_eq(fake.sent_count(), 4)
  assert_eq(fake.nsid_of(1), "app.bsky.notification.getUnreadCount")
  assert_eq(fake.nsid_of(2), "com.atproto.server.refreshSession")
  assert_eq(fake.nsid_of(3), "app.bsky.notification.getUnreadCount")
  // The refresh used the REFRESH token -- the only call that ever does.
  assert_eq(fake.header_of(2, "authorization"), Some("Bearer refresh-1"))
  // ... and the retry used the new access token.
  assert_eq(fake.header_of(1, "authorization"), Some("Bearer access-1"))
  assert_eq(fake.header_of(3, "authorization"), Some("Bearer access-2"))
  // The persistence hook fired for both the login and the refresh.
  assert_eq(saved, ["access-1", "access-2"])
}

///|
/// A plain 401 triggers the same path. Upstream treats both spellings as an
/// expired token, and a client that handled only one would log the user out
/// against half the servers it met.
async test "a 401 refreshes too, not just a 400 ExpiredToken" {
  let refreshed =
    #|{"did":"did:plc:7iza6de2dwap2sbkpav7c6c6","handle":"alice.bsky.social",
    #| "accessJwt":"access-2","refreshJwt":"refresh-2","active":true}
  let fake = @testing.FakeTransport::new([
    @testing.json_response(session_body),
    @testing.error_response(401, "AuthenticationRequired"),
    @testing.json_response(refreshed),
    @testing.json_response("{\"count\":1}"),
  ])
  let client = @client.Client::new(fake)
  client.login(identifier="alice.bsky.social", password="pw") |> ignore
  client.notification_get_unread_count() |> ignore
  assert_eq(fake.sent_count(), 4)
  assert_eq(fake.nsid_of(2), "com.atproto.server.refreshSession")
}

///|
/// A refusal from the refresh endpoint is terminal: the session is dropped
/// rather than retried with a credential the server has already rejected.
async test "a dead refresh token ends the session" {
  let fake = @testing.FakeTransport::new([
    @testing.json_response(session_body),
    @testing.error_response(400, "ExpiredToken"),
    @testing.error_response(400, "InvalidToken"),
  ])
  let client = @client.Client::new(fake)
  client.login(identifier="alice.bsky.social", password="pw") |> ignore
  try client.notification_get_unread_count() |> ignore catch {
    // The ORIGINAL failure is reported, not the refresh's -- replacing it would
    // say something about a call the caller never made.
    e => assert_eq(e.error_name(), "ExpiredToken")
  } noraise {
    _ => fail("expected a raise")
  }
  assert_true(client.session() is None)
  assert_eq(fake.sent_count(), 3)
}

///|
/// An error that is not an expired token is reported as-is, with no refresh
/// and no retry.
async test "an ordinary failure is not retried" {
  let fake = @testing.FakeTransport::new([
    @testing.json_response(session_body),
    @testing.error_response(400, "InvalidSwap", message="swapCommit mismatch"),
  ])
  let client = @client.Client::new(fake)
  client.login(identifier="alice.bsky.social", password="pw") |> ignore
  try client.notification_get_unread_count() |> ignore catch {
    e => {
      assert_eq(e.error_name(), "InvalidSwap")
      assert_eq(e.message(), Some("swapCommit mismatch"))
      assert_false(e.should_retry())
    }
  } noraise {
    _ => fail("expected a raise")
  }
  assert_eq(fake.sent_count(), 2)
  assert_true(client.session() is Some(_))
}

///|
/// A bring-your-own token is never refreshed: this library has nothing to
/// refresh it with, and pretending otherwise would send a nonsense request.
async test "a bearer token is not refreshed" {
  let fake = @testing.FakeTransport::new([
    @testing.error_response(401, "AuthenticationRequired"),
  ])
  let client = @client.Client::new(fake, auth=Bearer("someone-elses-token"))
  try client.notification_get_unread_count() |> ignore catch {
    e => assert_eq(e.status(), Some(401))
  } noraise {
    _ => fail("expected a raise")
  }
  assert_eq(fake.sent_count(), 1)
}

///|
/// Logging out clears the local session whatever the server says. A caller who
/// asked to log out has logged out; leaving a live credential in memory because
/// the network was down is the wrong answer to that.
async test "logout clears the session even when it fails" {
  let fake = @testing.FakeTransport::new([
    @testing.json_response(session_body),
    @testing.error_response(502, "UpstreamFailure"),
  ])
  let client = @client.Client::new(fake)
  client.login(identifier="alice.bsky.social", password="pw") |> ignore
  try client.logout() catch {
    e => assert_eq(e.status(), Some(502))
  } noraise {
    _ => fail("expected a raise")
  }
  assert_true(client.session() is None)
  // And the delete used the refresh token, as the lexicon requires.
  assert_eq(fake.header_of(1, "authorization"), Some("Bearer refresh-1"))
}

///|
/// The escape hatch. The corpus moves faster than any generated client, so an
/// endpoint this version has never heard of is still callable.
async test "an unknown endpoint is callable by name" {
  let fake = @testing.FakeTransport::ok(["{\"answer\":42}"])
  let client = @client.Client::new(fake, auth=Bearer("token"))
  let params = @xrpc.Params::new()
  params.put_string("q", Some("hello"))
  let value = client.call(
    @syntax.Nsid::parse("com.example.future.method"),
    Query,
    params~,
  )
  assert_eq(value.get("answer").unwrap().as_int(), Some(42L))
  assert_eq(fake.nsid_of(0), "com.example.future.method")
}

///|
/// The `_all` companion drives a cursor to exhaustion. 47 of the 197 endpoints
/// get one, wherever the shape is unambiguous: a cursor in, a cursor out, and
/// exactly one array to collect.
async test "a paginated call collects every page" {
  fn page(cursor : String?, uri : String) -> @xrpc.HttpResponse {
    let tail = match cursor {
      Some(next) => "\"cursor\":\"\{next}\","
      None => ""
    }
    @testing.json_response(
      "{\{tail}\"feed\":[{\"post\":{\"uri\":\"\{uri}\",\"cid\":\"bafyreidfayvfuwqa2to2ujkxmgphvzz5xshbeezm2mfpvfhhzuq6f4sxrq\",\"author\":{\"did\":\"did:plc:abc\",\"handle\":\"bob.test\"},\"record\":{},\"indexedAt\":\"2024-01-01T00:00:00.000Z\"}}]}",
    )
  }

  let fake = @testing.FakeTransport::new([
    page(Some("p2"), "at://did:plc:abc/app.bsky.feed.post/aaa"),
    page(Some("p3"), "at://did:plc:abc/app.bsky.feed.post/bbb"),
    page(None, "at://did:plc:abc/app.bsky.feed.post/ccc"),
  ])
  let client = @client.Client::new(fake, auth=Bearer("token"))
  let all = client.feed_get_author_feed_all(
    actor=Handle(@syntax.Handle::parse("bob.test")),
    limit=1,
  )
  assert_eq(all.length(), 3)
  assert_eq(all[2].post.uri.rkey().unwrap().to_string(), "ccc")
  assert_eq(fake.sent_count(), 3)
  // The first request carries no cursor; the later ones carry the previous
  // page's.
  assert_false(fake.query_of(0).contains("cursor"))
  assert_true(fake.query_of(1).contains("cursor=p2"))
  assert_true(fake.query_of(2).contains("cursor=p3"))
}

///|
/// An EMPTY cursor means done. Treating it as a value is the classic way to
/// loop forever on the last page -- `@slack.client` documents the same bug.
async test "an empty cursor stops the loop" {
  let last =
    #|{"cursor":"","feed":[]}
  let fake = @testing.FakeTransport::ok([last])
  let client = @client.Client::new(fake, auth=Bearer("token"))
  let all = client.feed_get_author_feed_all(
    actor=Handle(@syntax.Handle::parse("bob.test")),
  )
  assert_eq(all.length(), 0)
  assert_eq(fake.sent_count(), 1)
}

///|
/// A feed is effectively infinite, so the helper is bounded. Without a cap it
/// would be a footgun rather than a convenience.
async test "pagination stops at max_pages" {
  let forever = []
  for _ in 0..<5 {
    forever.push(
      @testing.json_response(
        "{\"cursor\":\"more\",\"feed\":[{\"post\":{\"uri\":\"at://did:plc:abc/app.bsky.feed.post/x\",\"cid\":\"bafyreidfayvfuwqa2to2ujkxmgphvzz5xshbeezm2mfpvfhhzuq6f4sxrq\",\"author\":{\"did\":\"did:plc:abc\",\"handle\":\"bob.test\"},\"record\":{},\"indexedAt\":\"2024-01-01T00:00:00.000Z\"}}]}",
      ),
    )
  }
  let fake = @testing.FakeTransport::new(forever)
  let client = @client.Client::new(fake, auth=Bearer("token"))
  let all = client.feed_get_author_feed_all(
    actor=Handle(@syntax.Handle::parse("bob.test")),
    max_pages=3,
  )
  assert_eq(all.length(), 3)
  assert_eq(fake.sent_count(), 3)
}
