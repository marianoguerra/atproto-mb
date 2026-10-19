// Provenance: the rules pinned here come from
// packages/lex/lex-data/src/lex.ts and packages/lex/lex-json/src/{link,bytes}.ts
// in bluesky-social/atproto, and from rsky-lexicon's `atproto_bytes.rs` and
// `blob_refs.rs`.

///|
fn round_trip(text : String) -> String raise Error {
  @data.LexValue::parse(text).stringify()
}

///|
test "the eight kinds decode to what they are" {
  assert_true(@data.LexValue::parse("null") is Null)
  assert_true(@data.LexValue::parse("true") is Bool(true))
  assert_eq(@data.LexValue::parse("42").as_int(), Some(42L))
  assert_eq(@data.LexValue::parse("\"hi\"").as_string(), Some("hi"))
  assert_true(@data.LexValue::parse("[]") is Arr(_))
  assert_true(@data.LexValue::parse("{}") is Obj(_))
  assert_eq(
    @data.LexValue::parse("{\"$bytes\":\"AQID\"}").as_bytes(),
    Some(b"\x01\x02\x03"),
  )
  assert_eq(
    @data.LexValue::parse(
      "{\"$link\":\"bafkreihdwdcefgh4dqkjv67uzcmw7ojee6xedzdetojuzjevtenxquvyku\"}",
    )
    .as_link()
    .unwrap()
    .to_string(),
    "bafkreihdwdcefgh4dqkjv67uzcmw7ojee6xedzdetojuzjevtenxquvyku",
  )
}

///|
/// The atproto data model has no floats. A float is a decode error rather than
/// something that rounds, because DAG-CBOR forbids them -- a value accepted
/// here could not be written back out.
test "there are no floats" {
  for text in ["1.5", "0.1", "-2.75", "1.0000000000000002"] {
    try @data.LexValue::parse(text) |> ignore catch {
      e => assert_true(e.reason().has_prefix("not an integer"), msg=text)
    } noraise {
      _ => fail("expected \{text} to be refused")
    }
  }
}

///|
/// The one place the byte-for-byte round trip does not hold, stated rather than
/// hidden: a number whose VALUE is integral but whose spelling is not canonical
/// decodes to that integer and re-encodes canonically. `1.0` becomes `1` and
/// `1e10` becomes `10000000000`.
///
/// This matches the reference implementation exactly -- `Number.isInteger(1.0)`
/// and `Number.isInteger(1e10)` are both true there, and its encoder likewise
/// writes the value back rather than the spelling. It costs nothing in practice
/// because no server emits either form; JSON serializers write canonical
/// integers.
test "an integer written oddly decodes, and re-encodes canonically" {
  assert_eq(@data.LexValue::parse("1.0").as_int(), Some(1L))
  assert_eq(@data.LexValue::parse("1e10").as_int(), Some(10000000000L))
  assert_eq(round_trip("1.0"), "1")
  assert_eq(round_trip("1e10"), "10000000000")
}

///|
/// Integers go through their original text rather than through the `Double`
/// that JSON parsing produces, which is the only way a 53-bit value keeps its
/// identity. The protocol caps integers at 53 bits precisely because that is
/// what a JavaScript number holds exactly.
test "large integers survive" {
  // 2^53 - 1, the largest integer a Double represents exactly, and the
  // protocol's own ceiling.
  let max_safe = "9007199254740991"
  assert_eq(@data.LexValue::parse(max_safe).as_int(), Some(9007199254740991L))
  assert_eq(round_trip(max_safe), max_safe)
  // Beyond it, where a Double would round. Unusual for a server to send, but
  // not malformed -- and it must not silently change value.
  let beyond = "9007199254740993"
  assert_eq(@data.LexValue::parse(beyond).as_int(), Some(9007199254740993L))
  assert_eq(round_trip(beyond), beyond)
  assert_eq(round_trip("-9007199254740993"), "-9007199254740993")
  assert_eq(round_trip("0"), "0")
}

///|
/// `$link` and `$bytes` are recognised by having that key AND NO OTHER. The
/// rule is upstream's, and it is what keeps a genuine one-key map from being
/// mistaken for a CID.
test "a tagged object needs exactly one key" {
  let link = "{\"$link\":\"bafkreihdwdcefgh4dqkjv67uzcmw7ojee6xedzdetojuzjevtenxquvyku\"}"
  assert_true(@data.LexValue::parse(link) is Link(_))

  // Same key, one more field: an ordinary object, and it round-trips as one.
  let two_keys = "{\"$link\":\"bafkrei\",\"other\":1}"
  let decoded = @data.LexValue::parse(two_keys)
  assert_true(decoded is Obj(_))
  assert_eq(decoded.get("$link").unwrap().as_string(), Some("bafkrei"))

  // `$link` with a non-string value is likewise just an object.
  assert_true(@data.LexValue::parse("{\"$link\":42}") is Obj(_))
  assert_true(@data.LexValue::parse("{\"$bytes\":42}") is Obj(_))
}

///|
/// A malformed tagged value is an error, not an object. The one-key form is
/// unambiguous, so a `$link` that is not a CID is a server bug worth reporting
/// rather than a map to pass through.
test "a malformed tagged value is refused" {
  try @data.LexValue::parse("{\"$link\":\"not-a-cid\"}") |> ignore catch {
    e => assert_true(e.reason().has_prefix("invalid $link"))
  } noraise {
    _ => fail("expected a raise")
  }
  try @data.LexValue::parse("{\"$bytes\":\"!!!!\"}") |> ignore catch {
    e => assert_eq(e.reason(), "invalid $bytes: not base64")
  } noraise {
    _ => fail("expected a raise")
  }
}

///|
/// Base64 is the standard alphabet with padding stripped, which is what the
/// reference implementation emits -- so a value that arrives padded must
/// decode, and must go back out unpadded.
test "base64 is standard, unpadded on the way out" {
  assert_eq(@data.base64_encode(b"\x01\x02\x03"), "AQID")
  assert_eq(@data.base64_encode(b""), "")
  assert_eq(@data.base64_encode(b"\x01"), "AQ")
  assert_eq(@data.base64_encode(b"\x01\x02"), "AQI")
  // The two alphabets differ only in the last two digits; both decode.
  assert_eq(@data.base64_decode("+/8="), @data.base64_decode("-_8"))
  assert_eq(@data.base64_decode("AQID"), Some(b"\x01\x02\x03"))
  assert_eq(@data.base64_decode("AQI="), Some(b"\x01\x02"))
  assert_eq(@data.base64_decode("AQI"), Some(b"\x01\x02"))
  assert_true(@data.base64_decode("!!!") is None)
  // A lone trailing character cannot be produced by any encoding.
  assert_true(@data.base64_decode("A") is None)
  for bytes in [b"", b"\x00", b"\xff\xfe", b"\x01\x02\x03\x04\x05"] {
    assert_eq(
      @data.base64_decode(@data.base64_encode(bytes)),
      Some(bytes),
      msg="round trip",
    )
  }
}

///|
/// The property the whole design rests on. A record read and written back must
/// be byte-identical, or its CID changes and it becomes a different record.
test "values round-trip byte for byte" {
  for
    text in [
      "null", "true", "false", "0", "-1", "42", "\"\"", "\"hello\"", "[]", "{}",
      "[1,2,3]", "{\"a\":1,\"b\":[true,null]}", "{\"$bytes\":\"AQID\"}", "{\"$link\":\"bafkreihdwdcefgh4dqkjv67uzcmw7ojee6xedzdetojuzjevtenxquvyku\"}",
      "{\"$type\":\"app.bsky.feed.post\",\"text\":\"hi\",\"langs\":[\"en\"]}",
    ] {
    assert_eq(round_trip(text), text, msg=text)
  }
}

///|
/// Dispatch is on `$type`, never on shape. This is the accessor the generated
/// union decoders will use, and the reason they will not repeat rsky's
/// structural-matching mistake.
test "the type tag is readable" {
  let post = @data.LexValue::parse(
    "{\"$type\":\"app.bsky.feed.post\",\"text\":\"hi\"}",
  )
  assert_eq(post.type_tag(), Some("app.bsky.feed.post"))
  assert_true(@data.LexValue::parse("{\"text\":\"hi\"}").type_tag() is None)
  // A non-string `$type` is not a tag.
  assert_true(@data.LexValue::parse("{\"$type\":42}").type_tag() is None)
  assert_true(@data.LexValue::parse("[]").type_tag() is None)
}

///|
/// Both blob encodings decode; only the current one is produced. A legacy ref
/// is NOT upgraded on the way out -- rewriting it would change the record's
/// bytes, and so its CID.
test "both blob forms are read, and neither is rewritten" {
  let typed = @data.LexValue::parse(
    "{\"$type\":\"blob\",\"ref\":{\"$link\":\"bafkreihdwdcefgh4dqkjv67uzcmw7ojee6xedzdetojuzjevtenxquvyku\"},\"mimeType\":\"image/jpeg\",\"size\":12345}",
  )
  let blob = @data.BlobRef::from_lex(typed)
  assert_false(blob.is_legacy())
  assert_eq(blob.mime_type(), "image/jpeg")
  assert_eq(blob.size(), Some(12345L))
  assert_true(blob.cid().codec() is Raw)
  assert_eq(blob.to_lex().stringify(), typed.stringify())

  let legacy = @data.LexValue::parse(
    "{\"cid\":\"bafkreihdwdcefgh4dqkjv67uzcmw7ojee6xedzdetojuzjevtenxquvyku\",\"mimeType\":\"image/png\"}",
  )
  let old = @data.BlobRef::from_lex(legacy)
  assert_true(old.is_legacy())
  assert_eq(old.mime_type(), "image/png")
  assert_true(old.size() is None)
  assert_eq(old.to_lex().stringify(), legacy.stringify())
}

///|
test "a blob that is neither form is refused" {
  for
    text in [
      "{}", "42", "{\"mimeType\":\"image/png\"}", "{\"$type\":\"blob\",\"mimeType\":\"image/png\"}",
    ] {
    let value = @data.LexValue::parse(text)
    try @data.BlobRef::from_lex(value) |> ignore catch {
      _ => ()
    } noraise {
      _ => fail("expected \{text} to be refused")
    }
  }
}

///|
/// Take-and-remove: what a decoder models is consumed, and what is left is the
/// `extra` that makes unknown fields survive. This is the mechanism the whole
/// generated layer will be built on, so it is worth pinning directly.
test "take-and-remove leaves the unmodelled fields behind" {
  let value = @data.LexValue::parse(
    "{\"text\":\"hi\",\"createdAt\":\"2024-01-01T00:00:00.000Z\",\"futureField\":[1,2]}",
  )
  let rest = @data.object_fields(value)
  assert_eq(@data.take_string(rest, "text"), Some("hi"))
  let created = @data.take_format(rest, "createdAt", @syntax.Datetime::parse)
  assert_eq(created.unwrap().to_string(), "2024-01-01T00:00:00.000Z")
  // Only the unmodelled field is left, and it is intact.
  assert_eq(rest.length(), 1)
  assert_true(rest.get("futureField") is Some(Arr(_)))

  // Re-encoding puts it back, so the value survives a decode/encode cycle even
  // though nothing in the library knows what it is.
  let out : Map[String, @data.LexValue] = Map([])
  @data.put_string(out, "text", Some("hi"))
  assert_eq(
    @data.merge_extra(out, rest).stringify(),
    "{\"text\":\"hi\",\"futureField\":[1,2]}",
  )
}

///|
/// A field whose value has the wrong type is NOT taken, so it stays in `extra`
/// and round-trips rather than being dropped. That is the difference between
/// take-and-remove and a decoder that lists its known keys.
test "a wrongly-typed field is left in extra, not dropped" {
  let rest = @data.object_fields(@data.LexValue::parse("{\"text\":42}"))
  assert_true(@data.take_string(rest, "text") is None)
  assert_eq(rest.length(), 1)
  assert_eq(@data.merge_extra(Map([]), rest).stringify(), "{\"text\":42}")
}

///|
/// A `format` failure raises rather than answering `None`. A server sending a
/// malformed DID is a real problem, and turning it into an absent field would
/// hide it.
test "a malformed format field raises with its path" {
  let rest = @data.object_fields(@data.LexValue::parse("{\"did\":\"nope\"}"))
  try
    @data.take_format(rest, "did", path="author", @syntax.Did::parse) |> ignore
  catch {
    e => {
      assert_eq(e.path(), "author.did")
      assert_eq(e.reason(), "DID requires \"did:\" prefix")
    }
  } noraise {
    _ => fail("expected a raise")
  }
}

///|
/// The path is what makes a failure deep inside a response actionable.
test "the path names where it went wrong" {
  fn decode_feed(value : @data.LexValue) -> Unit raise @data.DecodeError {
    let rest = @data.object_fields(value)
    @data.require_array(rest, "feed", (item, path) => {
      let item_rest = @data.object_fields(item, path~)
      @data.require_string(item_rest, "uri", path~) |> ignore
    })
    |> ignore
  }

  let value = @data.LexValue::parse("{\"feed\":[{\"uri\":\"a\"},{\"uri\":42}]}")
  try decode_feed(value) catch {
    e => {
      assert_eq(e.path(), "feed[1].uri")
      assert_eq(e.reason(), "expected string, got integer")
      assert_eq(e.describe_error(), "feed[1].uri: expected string, got integer")
    }
  } noraise {
    _ => fail("expected a raise")
  }
}

///|
/// "Absent" and "present with the wrong type" get different messages, which is
/// only possible because `take_*` leaves what it would not accept.
test "missing and mistyped are told apart" {
  fn reason_for(text : String) -> String raise Error {
    let rest = @data.object_fields(@data.LexValue::parse(text))
    try {
      @data.require_string(rest, "uri") |> ignore
      "no error"
    } catch {
      e => e.reason()
    }
  }

  assert_eq(reason_for("{}"), "missing required field")
  assert_eq(reason_for("{\"uri\":42}"), "expected string, got integer")
  assert_eq(reason_for("{\"uri\":null}"), "expected string, got null")
}

///|
/// An absent optional field is OMITTED on encode, never written as null. For a
/// record this is not cosmetic: an extra key changes the DAG-CBOR bytes and so
/// the record's CID. rsky's `Post.entities` is missing the equivalent attribute
/// and emits `"entities": null`.
test "absent is not null" {
  let out : Map[String, @data.LexValue] = Map([])
  @data.put_string(out, "text", Some("hi"))
  @data.put_string(out, "absent", None)
  @data.put_int(out, "count", None)
  @data.put_bool(out, "flag", None)
  @data.put_string_array(out, "langs", None)
  assert_eq(@data.merge_extra(out, Map([])).stringify(), "{\"text\":\"hi\"}")
}

///|
/// Object key order is preserved through decode and encode. This is relied on
/// twice over: it is why the round-trip above is byte-for-byte rather than
/// merely equivalent, and it is what will make generated code deterministic --
/// a Lexicon's properties come out in the order the document declares them.
///
/// If `Map` ever stops being insertion-ordered, both of those break silently,
/// so it is pinned here rather than assumed.
test "object key order survives" {
  let text =
    #|{"zebra":1,"apple":2,"middle":3,"$type":"x","aardvark":4}
  assert_eq(round_trip(text), text)
  let keys = []
  for key, _ in @data.LexValue::parse(text).as_object().unwrap() {
    keys.push(key)
  }
  assert_eq(keys, ["zebra", "apple", "middle", "$type", "aardvark"])
}
