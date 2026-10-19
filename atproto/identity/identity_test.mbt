// Provenance: the accessor rules come from `getPdsEndpoint` / `getHandle` /
// `findItemById` in @atproto/common-web's did-doc.ts, and from rsky-common's
// `get_service_endpoint` / `get_handle`.

///|
/// A real `did:plc` document, of the shape plc.directory returns.
let example_doc : String =
  #|{
  #|  "@context": ["https://www.w3.org/ns/did/v1"],
  #|  "id": "did:plc:7iza6de2dwap2sbkpav7c6c6",
  #|  "alsoKnownAs": ["at://alice.bsky.social"],
  #|  "verificationMethod": [{
  #|    "id": "did:plc:7iza6de2dwap2sbkpav7c6c6#atproto",
  #|    "type": "Multikey",
  #|    "controller": "did:plc:7iza6de2dwap2sbkpav7c6c6",
  #|    "publicKeyMultibase": "zQ3shXjHeiBuRCKmM36cuYnm7YEMzhGnCmCyW92sRJ9pribSF"
  #|  }],
  #|  "service": [{
  #|    "id": "#atproto_pds",
  #|    "type": "AtprotoPersonalDataServer",
  #|    "serviceEndpoint": "https://shimeji.us-east.host.bsky.network"
  #|  }]
  #|}

///|
fn parse_doc(text : String) -> @identity.DidDocument raise Error {
  @identity.DidDocument::from_lex(@data.LexValue::parse(text))
}

///|
test "a real document reads" {
  let doc = parse_doc(example_doc)
  assert_eq(doc.id.to_string(), "did:plc:7iza6de2dwap2sbkpav7c6c6")
  assert_eq(
    doc.pds_endpoint(),
    Some("https://shimeji.us-east.host.bsky.network"),
  )
  assert_eq(doc.handle().unwrap().to_string(), "alice.bsky.social")
  assert_eq(doc.signing_key().unwrap().type_, "Multikey")
  // `@context` is not modelled, so it is in `extra` -- and still there.
  assert_true(doc.extra.contains("@context"))
}

///|
/// The id may be relative or absolute and both are in the wild. A lookup that
/// handled only one would silently fail to find the PDS for half the accounts
/// it saw, which presents as a network problem rather than a parsing one.
test "service and key ids match relative or absolute" {
  let relative = parse_doc(example_doc)
  assert_true(relative.pds_endpoint() is Some(_))
  assert_true(relative.signing_key() is Some(_))

  // The same document with the two spellings swapped.
  let swapped = parse_doc(
    example_doc
    .replace(
      old="\"id\": \"#atproto_pds\"",
      new="\"id\": \"did:plc:7iza6de2dwap2sbkpav7c6c6#atproto_pds\"",
    )
    .replace(
      old="\"id\": \"did:plc:7iza6de2dwap2sbkpav7c6c6#atproto\",",
      new="\"id\": \"#atproto\",",
    ),
  )
  assert_eq(swapped.pds_endpoint(), relative.pds_endpoint())
  assert_true(swapped.signing_key() is Some(_))
}

///|
/// The `type` is checked too, so a service that borrows the id without being a
/// PDS is not mistaken for one.
test "the service type must match" {
  let wrong_type = parse_doc(
    example_doc.replace(
      old="\"type\": \"AtprotoPersonalDataServer\"",
      new="\"type\": \"SomethingElse\"",
    ),
  )
  assert_true(wrong_type.pds_endpoint() is None)
  // ... and the endpoint is still reachable without the type constraint.
  assert_true(wrong_type.service_endpoint("#atproto_pds") is Some(_))
}

///|
/// A DID document is fetched from a third party and decides where this library
/// sends an access token. An endpoint that is not an http(s) URL is refused
/// rather than returned, because returning it would be handing a credential to
/// whatever it names.
test "a non-http endpoint is not an endpoint" {
  for
    endpoint in [
      "file:///etc/passwd", "data:text/plain,x", "ftp://example.com", "example.com",
      "", "https://",
    ] {
    let doc = parse_doc(
      example_doc.replace(
        old="\"serviceEndpoint\": \"https://shimeji.us-east.host.bsky.network\"",
        new="\"serviceEndpoint\": \"\{endpoint}\"",
      ),
    )
    assert_true(doc.pds_endpoint() is None, msg=endpoint)
  }
  // http is allowed, for a PDS on localhost during development.
  let dev = parse_doc(
    example_doc.replace(
      old="https://shimeji.us-east.host.bsky.network",
      new="http://localhost:2583",
    ),
  )
  assert_eq(dev.pds_endpoint(), Some("http://localhost:2583"))
}

///|
/// The handle in a document is a CLAIM. `verify_handle` is the second half of
/// bidirectional verification -- the half that makes it mean something.
test "the handle is a claim, and can be checked against" {
  let doc = parse_doc(example_doc)
  assert_true(doc.verify_handle(@syntax.Handle::parse("alice.bsky.social")))
  // Compared after normalizing, since the document may not be lower-cased.
  assert_true(doc.verify_handle(@syntax.Handle::parse("Alice.BSky.Social")))
  assert_false(doc.verify_handle(@syntax.Handle::parse("mallory.bsky.social")))

  // A document claiming nothing verifies nothing.
  let anonymous = parse_doc(
    example_doc.replace(
      old="\"alsoKnownAs\": [\"at://alice.bsky.social\"],",
      new="",
    ),
  )
  assert_true(anonymous.handle() is None)
  assert_false(
    anonymous.verify_handle(@syntax.Handle::parse("alice.bsky.social")),
  )
}

///|
/// `alsoKnownAs` is a list of third-party claims, so one malformed entry must
/// not hide a good one further down.
test "a malformed alsoKnownAs entry is skipped, not fatal" {
  let doc = parse_doc(
    example_doc.replace(
      old="[\"at://alice.bsky.social\"]",
      new="[\"https://example.com/alice\", \"at://not a handle\", \"at://alice.bsky.social\"]",
    ),
  )
  assert_eq(doc.handle().unwrap().to_string(), "alice.bsky.social")
}

///|
/// Unknown members survive. A DID document has more in it than atproto uses,
/// and a client that re-serializes one must not shorten it.
test "the document round-trips, unknown members included" {
  let doc = parse_doc(example_doc)
  let again = @identity.DidDocument::from_lex(doc.to_lex())
  assert_eq(again, doc)
  assert_eq(again.pds_endpoint(), doc.pds_endpoint())
  // The unmodelled `@context` is still in the re-encoded form.
  assert_true(doc.to_lex().get("@context") is Some(_))
}

///|
test "a document without an id is refused" {
  try
    @identity.DidDocument::from_lex(@data.LexValue::parse("{}")) |> ignore
  catch {
    // The raise type is `@data.DecodeError`, so this arm is exhaustive.
    e => assert_eq(e.describe_error(), "id: missing required field")
  } noraise {
    _ => fail("expected a raise")
  }
}
