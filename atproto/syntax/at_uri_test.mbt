// Provenance: interop-test-files/syntax/aturi_syntax_{valid,invalid}.txt from
// bluesky-social/atproto -- the STRICT corpus, the one Lexicon references are
// held to, not the older permissive `AtUri` class.
//
// The literals below are generated from those files rather than typed out, and
// two classes of line cannot survive the trip into MoonBit source: the six with
// trailing whitespace, and the two stated as `'o'.repeat(n)`. Both are asserted
// explicitly further down, because a corpus line that vanishes silently is a
// test that passes for the wrong reason -- which is exactly what happened in
// `handle_test.mbt` before it was caught.

///|
let at_uri_valid : String =
  #|
  #|# enforces spec basics
  #|at://did:plc:asdf123
  #|at://user.bsky.social
  #|at://did:plc:asdf123/com.atproto.feed.post
  #|at://did:plc:asdf123/com.atproto.feed.post/record
  #|
  #|# very long: 'at://did:plc:asdf123/com.atproto.feed.post/' + 'o'.repeat(512)
  #|
  #|# enforces no trailing slashes
  #|at://did:plc:asdf123
  #|at://user.bsky.social
  #|at://did:plc:asdf123/com.atproto.feed.post
  #|at://did:plc:asdf123/com.atproto.feed.post/record
  #|
  #|# enforces strict paths
  #|at://did:plc:asdf123/com.atproto.feed.post/asdf123
  #|
  #|# is very permissive about record keys
  #|at://did:plc:asdf123/com.atproto.feed.post/asdf123
  #|at://did:plc:asdf123/com.atproto.feed.post/a
  #|
  #|at://did:plc:asdf123/com.atproto.feed.post/asdf-123
  #|at://did:abc:123
  #|at://did:abc:123/io.nsid.someFunc/record-key
  #|
  #|at://did:abc:123/io.nsid.someFunc/self.
  #|at://did:abc:123/io.nsid.someFunc/lang:
  #|at://did:abc:123/io.nsid.someFunc/:
  #|at://did:abc:123/io.nsid.someFunc/-
  #|at://did:abc:123/io.nsid.someFunc/_
  #|at://did:abc:123/io.nsid.someFunc/~
  #|at://did:abc:123/io.nsid.someFunc/...
  #|at://did:plc:asdf123/com.atproto.feed.postV2

///|
let at_uri_invalid : String =
  #|
  #|# enforces spec basics
  #|a://did:plc:asdf123
  #|at//did:plc:asdf123
  #|at:/a/did:plc:asdf123
  #|at:/did:plc:asdf123
  #|AT://did:plc:asdf123
  #|http://did:plc:asdf123
  #|://did:plc:asdf123
  #|at:did:plc:asdf123
  #|at:/did:plc:asdf123
  #|at:///did:plc:asdf123
  #|at://:/did:plc:asdf123
  #|at:/ /did:plc:asdf123
  #| at://did:plc:asdf123
  #|at://did:plc:asdf123/com.atproto.feed.post#fr ag
  #|//did:plc:asdf123
  #|at://name
  #|at://name.0
  #|at://diD:plc:asdf123
  #|at://did:plc:asdf123/com.atproto.feed.p@st
  #|at://did:plc:asdf123/com.atproto.feed.p$st
  #|at://did:plc:asdf123/com.atproto.feed.p%st
  #|at://did:plc:asdf123/com.atproto.feed.p&st
  #|at://did:plc:asdf123/com.atproto.feed.p()t
  #|at://did:plc:asdf123/com.atproto.feed_post
  #|at://did:plc:asdf123/-com.atproto.feed.post
  #|at://did:plc:asdf@123/com.atproto.feed.post
  #|at://DID:plc:asdf123
  #|at://user.bsky.123
  #|at://bsky
  #|at://did:plc:
  #|at://did:plc:
  #|at://frag
  #|
  #|# too long: 'at://did:plc:asdf123/com.atproto.feed.post/' + 'o'.repeat(8200)
  #|
  #|# has specified behavior on edge cases
  #|at://user.bsky.social//
  #|at://user.bsky.social//com.atproto.feed.post
  #|at://user.bsky.social/com.atproto.feed.post//
  #|at://did:plc:asdf123/com.atproto.feed.post/asdf123/more/more',
  #|at://did:plc:asdf123/short/stuff
  #|at://did:plc:asdf123/12345
  #|
  #|# enforces no trailing slashes
  #|at://did:plc:asdf123/
  #|at://user.bsky.social/
  #|at://did:plc:asdf123/com.atproto.feed.post/
  #|at://did:plc:asdf123/com.atproto.feed.post/record/
  #|at://did:plc:asdf123/com.atproto.feed.post/record/#/frag
  #|
  #|# enforces strict paths
  #|at://did:plc:asdf123/com.atproto.feed.post/asdf123/asdf
  #|
  #|# is very permissive about fragments
  #|at://did:plc:asdf123#
  #|at://did:plc:asdf123##
  #|#at://did:plc:asdf123
  #|at://did:plc:asdf123#/asdf#/asdf
  #|
  #|# new less permissive about record keys for Lexicon use (with recordkey more specified)
  #|at://did:plc:asdf123/com.atproto.feed.post/%23
  #|at://did:plc:asdf123/com.atproto.feed.post/$@!*)(:,;~.sdf123
  #|at://did:plc:asdf123/com.atproto.feed.post/~'sdf123")
  #|at://did:plc:asdf123/com.atproto.feed.post/$
  #|at://did:plc:asdf123/com.atproto.feed.post/@
  #|at://did:plc:asdf123/com.atproto.feed.post/!
  #|at://did:plc:asdf123/com.atproto.feed.post/*
  #|at://did:plc:asdf123/com.atproto.feed.post/(
  #|at://did:plc:asdf123/com.atproto.feed.post/,
  #|at://did:plc:asdf123/com.atproto.feed.post/;
  #|at://did:plc:asdf123/com.atproto.feed.post/abc%30123
  #|at://did:plc:asdf123/com.atproto.feed.post/%30
  #|at://did:plc:asdf123/com.atproto.feed.post/%3
  #|at://did:plc:asdf123/com.atproto.feed.post/%
  #|at://did:plc:asdf123/com.atproto.feed.post/%zz
  #|at://did:plc:asdf123/com.atproto.feed.post/%%%
  #|
  #|# disallow dot / double-dot
  #|at://did:plc:asdf123/com.atproto.feed.post/.
  #|at://did:plc:asdf123/com.atproto.feed.post/..

///|
test "the interop corpus" {
  check_corpus(at_uri_valid, at_uri_invalid, s => {
    @syntax.AtUri::parse(s) |> ignore
  })
}

///|
/// The six corpus lines that differ from a valid URI only by a trailing space.
/// Four of them would otherwise parse, and the last one would parse as a
/// perfectly good fragment -- so losing them costs real coverage.
test "trailing whitespace is not trimmed away" {
  for
    uri in [
      "at://did:plc:asdf123 ", "at://did:plc:asdf123/ ", "at://did:plc:asdf123/com.atproto.feed.post ",
      "at://did:plc:asdf123/com.atproto.feed.post# ", "at://did:plc:asdf123/com.atproto.feed.post#/ ",
      "at://did:plc:asdf123/com.atproto.feed.post#/frag ",
    ] {
    assert_false(@syntax.AtUri::is_valid(uri), msg=uri)
  }
  // The same string without the space IS valid, which is what makes the space
  // the thing under test.
  assert_true(
    @syntax.AtUri::is_valid("at://did:plc:asdf123/com.atproto.feed.post#/frag"),
  )
}

///|
/// The corpus's two length cases, stated there as `'o'.repeat(512)` and
/// `'o'.repeat(8200)` on a 43-character prefix.
test "the cap is 8192 characters" {
  let prefix = "at://did:plc:asdf123/com.atproto.feed.post/"
  assert_eq(prefix.length(), 43)
  let long = prefix + repeat_str("o", 512)
  assert_eq(long.length(), 555)
  assert_true(@syntax.AtUri::is_valid(long))
  let too_long = prefix + repeat_str("o", 8200)
  assert_eq(too_long.length(), 8243)
  assert_false(@syntax.AtUri::is_valid(too_long))
}

///|
/// The components come out as types, not as substrings to re-split.
test "parsing yields typed components" {
  let uri = @syntax.AtUri::parse(
    "at://did:plc:asdf123/app.bsky.feed.post/3jzfcijpj2z2a",
  )
  assert_eq(uri.authority().to_string(), "did:plc:asdf123")
  assert_eq(uri.collection().unwrap().to_string(), "app.bsky.feed.post")
  assert_eq(uri.rkey().unwrap().to_string(), "3jzfcijpj2z2a")
  assert_true(uri.fragment() is None)
  assert_true(uri.authority().as_did() is Some(_))
  // The collection is an Nsid, so its own accessors work without re-parsing.
  assert_eq(uri.collection().unwrap().authority(), "feed.bsky.app")
}

///|
/// The three shapes are an enum, so "a record key with no collection" is not a
/// value this type can hold. rsky models the path as a string and has a live
/// bug where `set_collection` writes the segment `get_collection` does not
/// read; a shape that cannot express the broken state cannot have that bug.
test "the path is one of exactly three shapes" {
  assert_true(@syntax.AtUri::parse("at://alice.bsky.social").path() is Repo)
  assert_true(
    @syntax.AtUri::parse("at://alice.bsky.social/app.bsky.feed.post").path()
    is Collection(_),
  )
  assert_true(
    @syntax.AtUri::parse("at://alice.bsky.social/app.bsky.feed.post/abc").path()
    is Record(_),
  )
  let repo = @syntax.AtUri::parse("at://alice.bsky.social")
  assert_true(repo.collection() is None)
  assert_true(repo.rkey() is None)
  let coll = @syntax.AtUri::parse("at://alice.bsky.social/app.bsky.feed.post")
  assert_true(coll.collection() is Some(_))
  assert_true(coll.rkey() is None)
}

///|
/// Round-tripping must be exact: an AT-URI is half of a strong ref, and a strong
/// ref that re-serializes differently no longer refers to the same record.
test "every corpus URI round-trips through to_string" {
  for line in read_lines(at_uri_valid) {
    assert_eq(@syntax.AtUri::parse(line).to_string(), line, msg=line)
  }
  // Including the two the corpus states as expressions, and a fragment.
  let long = "at://did:plc:asdf123/com.atproto.feed.post/" +
    repeat_str("o", 512)
  assert_eq(@syntax.AtUri::parse(long).to_string(), long)
  let fragged = "at://did:plc:asdf123/com.atproto.feed.post#/frag"
  assert_eq(@syntax.AtUri::parse(fragged).to_string(), fragged)
}

///|
/// `make` takes components that are already valid, so it cannot fail -- and
/// what it builds must be what `parse` accepts.
test "make and parse agree" {
  let built = @syntax.AtUri::make(
    Did(@syntax.Did::parse("did:plc:asdf123")),
    Record(
      collection=@syntax.Nsid::parse("app.bsky.feed.post"),
      rkey=@syntax.RecordKey::parse("3jzfcijpj2z2a"),
    ),
  )
  let expected = "at://did:plc:asdf123/app.bsky.feed.post/3jzfcijpj2z2a"
  assert_eq(built.to_string(), expected)
  assert_eq(built, @syntax.AtUri::parse(expected))
  let repo = @syntax.AtUri::make(
    Handle(@syntax.Handle::parse("alice.bsky.social")),
    Repo,
  )
  assert_eq(repo.to_string(), "at://alice.bsky.social")
}

///|
/// A fragment is a JSON pointer, not free text: it must start with `/`, and `#`
/// is not in its character set, so `#a#b` is rejected rather than read as a
/// fragment that contains a hash.
test "fragments are JSON pointers" {
  assert_true(@syntax.AtUri::is_valid("at://did:plc:asdf123#/frag"))
  assert_true(@syntax.AtUri::is_valid("at://did:plc:asdf123#/a/b/c"))
  assert_true(@syntax.AtUri::is_valid("at://did:plc:asdf123#/a%2Fb"))
  assert_false(@syntax.AtUri::is_valid("at://did:plc:asdf123#"))
  assert_false(@syntax.AtUri::is_valid("at://did:plc:asdf123#frag"))
  assert_false(@syntax.AtUri::is_valid("at://did:plc:asdf123##"))
  assert_false(@syntax.AtUri::is_valid("at://did:plc:asdf123#/a#b"))
  // Malformed percent escapes. Upstream gets this by letting
  // decodeURIComponent throw; we check the escape without decoding.
  assert_false(@syntax.AtUri::is_valid("at://did:plc:asdf123#/a%"))
  assert_false(@syntax.AtUri::is_valid("at://did:plc:asdf123#/a%2"))
  assert_false(@syntax.AtUri::is_valid("at://did:plc:asdf123#/a%zz"))
}

///|
/// Strict means strict: three things the older permissive parser accepted and
/// a server does not.
test "the strict rules the legacy parser did not enforce" {
  fn reason_for(uri : String) -> String {
    try {
      @syntax.AtUri::parse(uri) |> ignore
      "no error"
    } catch {
      e => e.reason()
    }
  }

  assert_eq(
    reason_for("at://did:plc:asdf123/"),
    "ATURI can not have a trailing slash",
  )
  assert_eq(
    reason_for("at://did:plc:asdf123?foo=bar"),
    "ATURI query part is not allowed",
  )
  assert_eq(
    reason_for("at://did:plc:asdf123/com.atproto.feed.post/."),
    "ATURI has invalid record key",
  )
  // And the prefix is required, where the legacy parser made it optional.
  assert_eq(
    reason_for("did:plc:asdf123/com.atproto.feed.post"),
    "ATURI must start with \"at://\"",
  )
  assert_eq(reason_for("at://name.0"), "ATURI has invalid authority")
  assert_eq(
    reason_for("at://did:plc:asdf123/12345"),
    "ATURI has invalid collection",
  )
}
