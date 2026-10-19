// There is no interop corpus for CIDs or URIs, so these cases are real values:
// CIDs taken from the multiformats and rsky test suites, and from what a PDS
// actually returns.

///|
/// A DAG-CBOR CID is what `createRecord` returns and what a strong ref holds; a
/// raw CID is what a blob ref holds. Telling them apart is the reason the codec
/// is read rather than assumed.
test "a CIDv1 header is decoded, not assumed" {
  // sha256 of the empty byte string, raw codec -- pinned by rsky's own test for
  // `sha256_to_cid`.
  let blob = @syntax.Cid::parse(
    "bafkreihdwdcefgh4dqkjv67uzcmw7ojee6xedzdetojuzjevtenxquvyku",
  )
  assert_eq(blob.version(), 1)
  assert_true(blob.codec() is Raw)
  assert_eq(blob.codec().code(), 0x55)
  assert_eq(blob.hash_code(), 0x12) // sha2-256

  let record = @syntax.Cid::parse(
    "bafyreidfayvfuwqa2to2ujkxmgphvzz5xshbeezm2mfpvfhhzuq6f4sxrq",
  )
  assert_eq(record.version(), 1)
  assert_true(record.codec() is DagCbor)
  assert_eq(record.codec().code(), 0x71)
  assert_eq(record.hash_code(), 0x12)
}

///|
/// CIDv0 is base58btc with no multibase prefix and no header bytes at all: the
/// codec and hash are implied by the format, so they are asserted rather than
/// read.
test "a CIDv0 is recognised by shape" {
  let v0 = @syntax.Cid::parse("QmYwAPJzv5CZsnA625s3Xf2nemtYgPpHdWEz79ojWnPbdG")
  assert_eq(v0.version(), 0)
  assert_true(v0.codec() is DagPb)
  assert_eq(v0.hash_code(), 0x12)
  // 46 characters exactly, from the base58btc alphabet.
  assert_false(
    @syntax.Cid::is_valid("QmYwAPJzv5CZsnA625s3Xf2nemtYgPpHdWEz79ojWnPbd"),
  )
  assert_false(
    @syntax.Cid::is_valid("QmYwAPJzv5CZsnA625s3Xf2nemtYgPpHdWEz79ojWnPbdGG"),
  )
  // `0`, `O`, `I` and `l` are not in the alphabet.
  assert_false(
    @syntax.Cid::is_valid("Qm0wAPJzv5CZsnA625s3Xf2nemtYgPpHdWEz79ojWnPbdG"),
  )
  assert_false(
    @syntax.Cid::is_valid("QmIwAPJzv5CZsnA625s3Xf2nemtYgPpHdWEz79ojWnPbdG"),
  )
}

///|
/// The declared digest length is what makes this a parser rather than a rubber
/// stamp: a base32 string that decodes fine still has to describe itself
/// consistently.
test "a string that merely decodes is not a CID" {
  fn reason_for(text : String) -> String {
    try {
      @syntax.Cid::parse(text) |> ignore
      "no error"
    } catch {
      e => e.reason()
    }
  }

  assert_eq(reason_for(""), "CID can not be empty")
  assert_eq(
    reason_for("zdpuAyvkgEDQmJ"),
    "CID must be base32 (\"b\" prefix) or a CIDv0 (\"Qm\" prefix)",
  )
  assert_eq(reason_for("bafkrei!!!"), "Disallowed characters in CID (base32)")
  // `bab` decodes to a single zero byte, which is a well-formed varint naming
  // version 0 -- so it fails on the version, not on truncation.
  assert_eq(reason_for("bab"), "CID version must be 1 (got 0)")
  // `bae` decodes to one byte, 0x01: a version and then nothing.
  assert_eq(reason_for("bae"), "CID is truncated")
  // Valid base32, valid header, wrong digest length.
  assert_eq(
    reason_for("bafkreihdwdcefgh4dqkjv67uzcmw7ojee6xedzdetojuzjevtenxquvyk"),
    "CID digest length does not match its multihash header",
  )
  // Uppercase base32 is a different multibase (`B`) and is not accepted.
  assert_false(
    @syntax.Cid::is_valid(
      "bAFKREIHDWDCEFGH4DQKJV67UZCMW7OJEE6XEDZDETOJUZJEVTENXQUVYKU",
    ),
  )
}

///|
/// An unrecognised codec must parse, not fail. A CID naming a content type this
/// library has never heard of is still a CID, and a record containing one has
/// to round-trip.
test "an unknown codec is carried, not rejected" {
  // dag-json, 0x0129 -- a two-byte varint, which also exercises the decoder.
  let dag_json = @syntax.Cid::parse(
    "baguqeerasords4njcts6vs7qvdjfcvgnume4hqohf65zsfguprqphs3icwea",
  )
  assert_eq(dag_json.version(), 1)
  assert_eq(dag_json.codec().code(), 0x0129)
  assert_true(dag_json.codec() is Other(_))
}

///|
/// A CID is a content hash, so a value that re-serializes differently refers to
/// nothing. The bytes in are the bytes out.
test "the original spelling survives" {
  for
    text in [
      "bafkreihdwdcefgh4dqkjv67uzcmw7ojee6xedzdetojuzjevtenxquvyku", "bafyreidfayvfuwqa2to2ujkxmgphvzz5xshbeezm2mfpvfhhzuq6f4sxrq",
      "QmYwAPJzv5CZsnA625s3Xf2nemtYgPpHdWEz79ojWnPbdG",
    ] {
    assert_eq(@syntax.Cid::parse(text).to_string(), text, msg=text)
  }
}

///|
/// The Lexicon `uri` format is deliberately permissive, so the test says what
/// it actually admits rather than implying a stricter contract.
test "URIs are shaped, not validated" {
  for
    uri in [
      "https://example.com", "https://example.com/a/b?c=d#e", "http://localhost:3000",
      "mailto:alice@example.com", "did:plc:7iza6de2dwap2sbkpav7c6c6", "at://alice.bsky.social/app.bsky.feed.post/abc",
      "ipfs://bafkreialpha", "x:y",
    ] {
    assert_true(@syntax.Uri::is_valid(uri), msg=uri)
  }
  for
    uri in [
      "", "example.com", "://example.com", "https://", "https:///path", "https://exa mple.com",
      "https://example.com\n", "-scheme:host",
    ] {
    assert_false(@syntax.Uri::is_valid(uri), msg=uri)
  }
}

///|
/// The scheme is the part worth branching on, and it lower-cases -- schemes are
/// case-insensitive even though the rest of a URI is not.
test "the scheme comes out lower-cased" {
  assert_eq(@syntax.Uri::parse("https://example.com").scheme(), "https")
  assert_eq(@syntax.Uri::parse("HTTPS://example.com").scheme(), "https")
  assert_eq(@syntax.Uri::parse("mailto:alice@example.com").scheme(), "mailto")
  assert_eq(@syntax.Uri::parse("did:plc:abc").scheme(), "did")
  // ... and the value itself is unchanged.
  assert_eq(
    @syntax.Uri::parse("HTTPS://example.com").to_string(),
    "HTTPS://example.com",
  )
}
