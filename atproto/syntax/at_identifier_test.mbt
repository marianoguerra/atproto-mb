// Provenance: interop-test-files/syntax/atidentifier_syntax_{valid,invalid}.txt
// from bluesky-social/atproto.

///|
let at_identifier_valid : String =
  #|# allows valid handles
  #|XX.LCS.MIT.EDU
  #|john.test
  #|jan.test
  #|a234567890123456789.test
  #|john2.test
  #|john-john.test
  #|
  #|# allows valid DIDs
  #|did:method:val
  #|did:method:VAL
  #|did:method:val123
  #|did:method:123
  #|did:method:val-two

///|
let at_identifier_invalid : String =
  #|# invalid handles
  #|did:thing.test
  #|did:thing
  #|john-.test
  #|john.0
  #|john.-
  #|xn--bcher-.tld
  #|john..test
  #|jo_hn.test
  #|
  #|# invalid DIDs
  #|did
  #|didmethodval
  #|method:did:val
  #|did:method:
  #|didmethod:val
  #|did:methodval)
  #|:did:method:val
  #|did:method:val:
  #|did:method:val%
  #|DID:method:val
  #|
  #|# other invalid stuff
  #|email@example.com
  #|@handle@example.com
  #|@handle
  #|blah

///|
test "the interop corpus" {
  check_corpus(at_identifier_valid, at_identifier_invalid, s => {
    @syntax.AtIdentifier::parse(s) |> ignore
  })
}

///|
/// The `did:` prefix decides which validator runs, so which half of the union a
/// value lands in is a prefix test and never a guess.
test "the prefix decides the branch" {
  assert_true(@syntax.AtIdentifier::parse("did:plc:abc") is Did(_))
  assert_true(@syntax.AtIdentifier::parse("alice.bsky.social") is Handle(_))
  // `did:thing.test` looks handle-ish but is routed to the DID validator, and
  // is reported as a bad DID rather than a bad handle.
  try @syntax.AtIdentifier::parse("did:thing.test") |> ignore catch {
    e => assert_true(e.kind() is Did)
  } noraise {
    _ => fail("expected a raise")
  }
}

///|
test "the branch is recoverable, and the other side is None" {
  let d = @syntax.AtIdentifier::parse("did:plc:abc")
  assert_eq(d.as_did().unwrap().to_string(), "did:plc:abc")
  assert_true(d.as_handle() is None)
  let h = @syntax.AtIdentifier::parse("Alice.BSky.Social")
  // Normalization still applies: it is the handle parser that ran.
  assert_eq(h.as_handle().unwrap().to_string(), "alice.bsky.social")
  assert_true(h.as_did() is None)
  assert_eq(h.to_string(), "alice.bsky.social")
}
