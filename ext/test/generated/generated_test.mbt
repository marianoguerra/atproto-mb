// The generated types, against payloads of the shape a PDS actually returns.

///|
/// A post with a reply, a facet, an image embed, a self-label and a language --
/// most of the interesting machinery in one record.
let post_json : String =
  #|{
  #|  "$type": "app.bsky.feed.post",
  #|  "text": "hello @bob.test",
  #|  "createdAt": "2024-01-01T00:00:00.000Z",
  #|  "langs": ["en", "pt-BR"],
  #|  "facets": [{
  #|    "index": { "byteStart": 6, "byteEnd": 15 },
  #|    "features": [{
  #|      "$type": "app.bsky.richtext.facet#mention",
  #|      "did": "did:plc:7iza6de2dwap2sbkpav7c6c6"
  #|    }]
  #|  }],
  #|  "reply": {
  #|    "root": {
  #|      "uri": "at://did:plc:abc/app.bsky.feed.post/3jzfcijpj2z2a",
  #|      "cid": "bafyreidfayvfuwqa2to2ujkxmgphvzz5xshbeezm2mfpvfhhzuq6f4sxrq"
  #|    },
  #|    "parent": {
  #|      "uri": "at://did:plc:abc/app.bsky.feed.post/3jzfcijpj2z2b",
  #|      "cid": "bafyreidfayvfuwqa2to2ujkxmgphvzz5xshbeezm2mfpvfhhzuq6f4sxrq"
  #|    }
  #|  },
  #|  "embed": {
  #|    "$type": "app.bsky.embed.images",
  #|    "images": [{
  #|      "alt": "a cat",
  #|      "image": {
  #|        "$type": "blob",
  #|        "ref": { "$link": "bafkreihdwdcefgh4dqkjv67uzcmw7ojee6xedzdetojuzjevtenxquvyku" },
  #|        "mimeType": "image/jpeg",
  #|        "size": 12345
  #|      }
  #|    }]
  #|  }
  #|}

///|
fn post_of(text : String) -> @app_bsky.FeedPost raise Error {
  @app_bsky.FeedPost::from_lex(@data.LexValue::parse(text), "")
}

///|
/// Formats become types. This is the claim the whole library is built on: a
/// `createdAt` is a `Datetime` and a facet's `did` is a `Did`, so the compiler
/// knows which is which.
test "a format field decodes into its type, not a String" {
  let post = post_of(post_json)
  assert_eq(post.text, "hello @bob.test")
  // `@syntax.Datetime`, and it kept the bytes it arrived as.
  assert_eq(post.created_at.to_string(), "2024-01-01T00:00:00.000Z")
  assert_eq(post.created_at.parts().year, 2024)
  // `Array[@syntax.Language]`.
  let langs = post.langs.unwrap()
  assert_eq(langs.length(), 2)
  assert_eq(langs[1].to_string(), "pt-BR")
  assert_eq(langs[0].primary(), Some("en"))
  // A reply's strong ref, from the OTHER generated package.
  let reply = post.reply.unwrap()
  assert_eq(reply.root.uri.rkey().unwrap().to_string(), "3jzfcijpj2z2a")
  assert_true(reply.root.cid.codec() is DagCbor)
}

///|
/// Unions dispatch on `$type`, never on shape -- which is the mistake rsky's
/// untagged enums make, where the first structurally-compatible variant wins.
test "a union is matched on its type tag" {
  let post = post_of(post_json)
  guard post.embed is Some(Images(images)) else {
    fail("expected an images embed")
  }
  assert_eq(images.images.length(), 1)
  assert_eq(images.images[0].alt, "a cat")
  // The blob came through as a typed ref, with a raw-codec CID.
  let blob = images.images[0].image
  assert_eq(blob.mime_type(), "image/jpeg")
  assert_eq(blob.size(), Some(12345L))
  assert_true(blob.cid().codec() is Raw)
  assert_false(blob.is_legacy())

  // ... and a nested union, one level down.
  let facet = post.facets.unwrap()[0]
  assert_eq(facet.index.byte_start, 6L)
  guard facet.features[0] is Mention(mention) else {
    fail("expected a mention")
  }
  assert_eq(mention.did.to_string(), "did:plc:7iza6de2dwap2sbkpav7c6c6")
  assert_eq(mention.did.method_name(), "plc")
}

///|
/// An open union keeps a `$type` it has never heard of, and gives it back
/// unchanged. Bluesky adds embed types; a client generated before one existed
/// must not lose posts that use it.
test "an unknown union member survives" {
  let future = post_json.replace(
    old="\"$type\": \"app.bsky.embed.images\"",
    new="\"$type\": \"app.bsky.embed.holograph\"",
  )
  let post = post_of(future)
  guard post.embed is Some(Unknown(type_~, ..)) else {
    fail("expected the unknown variant")
  }
  assert_eq(type_, "app.bsky.embed.holograph")
  // And it re-encodes as exactly what arrived.
  let again = post.to_lex()
  let embed = again.get("embed").unwrap()
  assert_eq(embed.type_tag(), Some("app.bsky.embed.holograph"))
  assert_true(embed.get("images") is Some(_))
}

///|
/// Fields the schema does not mention survive. Lexicons gain them
/// continuously, and a client that truncated records on read-modify-write
/// would destroy data it never knew about.
test "unknown fields round-trip" {
  let post = post_of(
    "{\"$type\":\"app.bsky.feed.post\",\"text\":\"hi\",\"createdAt\":\"2024-01-01T00:00:00.000Z\",\"fieldFromNextYear\":[1,2]}",
  )
  assert_true(post.extra.contains("fieldFromNextYear"))
  let again = post.to_lex()
  assert_eq(again.get("fieldFromNextYear").unwrap().stringify(), "[1,2]")
}

///|
/// A record decoded and re-encoded has exactly the fields it arrived with, and
/// exactly the same values -- the property that makes read-modify-write safe.
///
/// Not the same BYTES, and the distinction is worth being precise about rather
/// than overclaiming. A generated struct has the field order the Lexicon
/// declares, so the output is in schema order rather than wire order. That does
/// not affect a record's identity: a CID is taken over the DAG-CBOR encoding,
/// which sorts map keys canonically, so JSON field order is not part of it.
/// Field PRESENCE and field VALUES are, and those are what this checks.
///
/// The `@data.LexValue` round trip IS byte-for-byte -- that one is pinned in
/// `atproto/data`'s own tests. It is only the struct layer that reorders.
test "a record round-trips, field for field" {
  assert_eq(
    canonical(post_of(post_json).to_lex()),
    canonical(@data.LexValue::parse(post_json)),
  )
}

///|
/// A value with every object's keys sorted, so two encodings can be compared
/// for content rather than for order.
fn canonical(value : @data.LexValue) -> String {
  match value {
    Obj(fields) => {
      let keys = []
      for key, _ in fields {
        keys.push(key)
      }
      keys.sort()
      let parts = keys.map(key => "\{key}:\{canonical(fields[key])}")
      "{" + parts.join(",") + "}"
    }
    Arr(items) => "[" + items.map(canonical).join(",") + "]"
    other => other.stringify()
  }
}

///|
/// A record writes its own `$type`; a plain object does not. The union adds the
/// tag for its members, so an object that is tagged twice -- or not at all --
/// is a bug in one of the two.
test "only records tag themselves" {
  let post = post_of(post_json)
  assert_eq(post.to_lex().type_tag(), Some("app.bsky.feed.post"))
  // A strong ref is a bare {uri, cid} when it stands alone.
  let ref_ = post.reply.unwrap().root
  assert_true(ref_.to_lex().type_tag() is None)
  // A facet feature carries no tag of its own either. It ARRIVED with one --
  // union members are tagged on the wire -- and the decoder drops it, because a
  // tag is not data. Left in `extra` it would be written back by a value that
  // is no longer inside a union.
  let facet = post.facets.unwrap()[0]
  guard facet.features[0] is Mention(mention) else {
    fail("expected a mention")
  }
  assert_true(mention.to_lex().type_tag() is None)
  assert_eq(
    facet.features[0].to_lex().type_tag(),
    Some("app.bsky.richtext.facet#mention"),
  )
}

///|
/// A `knownValues` set is open, because the protocol never enforces it -- so a
/// value added after this code was generated comes through as `Other` rather
/// than failing the whole response.
test "an open string enum keeps what it does not know" {
  fn status_of(
    value : String,
  ) -> @com_atproto.RepoPutRecordOutputValidationStatus? raise Error {
    let out = @com_atproto.RepoPutRecordOutput::from_lex(
      @data.LexValue::parse(
        "{\"uri\":\"at://did:plc:abc/app.bsky.feed.post/x\",\"cid\":\"bafyreidfayvfuwqa2to2ujkxmgphvzz5xshbeezm2mfpvfhhzuq6f4sxrq\",\"validationStatus\":\"\{value}\"}",
      ),
      "",
    )
    out.validation_status
  }

  assert_true(status_of("valid") is Some(Valid))
  assert_true(status_of("unknown") is Some(Unknown))
  guard status_of("provisional") is Some(Other(text)) else {
    fail("expected Other")
  }
  assert_eq(text, "provisional")
  // ... and it goes back out as the string it came in as.
  assert_eq(status_of("provisional").unwrap().to_string(), "provisional")
}

///|
/// A record key literal, and the singleton profile that uses it. `actor.profile`
/// is `literal:self`, which is why every account has exactly one.
test "a profile decodes, blobs and all" {
  let profile = @app_bsky.ActorProfile::from_lex(
    @data.LexValue::parse(
      (
        #|{"$type":"app.bsky.actor.profile","displayName":"Alice",
        #| "avatar":{"$type":"blob","ref":{"$link":"bafkreihdwdcefgh4dqkjv67uzcmw7ojee6xedzdetojuzjevtenxquvyku"},"mimeType":"image/png","size":100}}
      ),
    ),
    "",
  )
  assert_eq(profile.display_name, Some("Alice"))
  assert_eq(profile.avatar.unwrap().mime_type(), "image/png")
  assert_true(profile.description is None)
  // An absent optional is OMITTED, never written as null -- an extra key would
  // change the record's CID.
  let encoded = profile.to_lex().stringify()
  assert_false(encoded.contains("description"))
  assert_false(encoded.contains("null"))
}

///|
/// A malformed value deep in a response names where it went wrong.
test "a decode failure carries its path" {
  let broken = post_json.replace(
    old="\"did\": \"did:plc:7iza6de2dwap2sbkpav7c6c6\"",
    new="\"did\": \"not-a-did\"",
  )
  try post_of(broken) |> ignore catch {
    e => {
      let text = e.to_string()
      assert_true(text.contains("facets"), msg=text)
      assert_true(text.contains("did"), msg=text)
    }
  } noraise {
    _ => fail("expected a raise")
  }
}
