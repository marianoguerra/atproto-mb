// The documents below are verbatim from bluesky-social/atproto's `lexicons/`
// directory. Real schemas rather than invented ones, because the point of this
// parser is to read those exact files and the ways they actually vary --
// `literal:self` keys, open unions, `knownValues`, grapheme limits -- are not
// things one would think to invent.

///|
/// `app.bsky.feed.post`, trimmed of its deprecated `entities` half. Exercises
/// a record with a TID key, a union, a formatted string, a grapheme limit and
/// an array of formatted strings.
let post_doc : String =
  #|{
  #|  "lexicon": 1,
  #|  "id": "app.bsky.feed.post",
  #|  "defs": {
  #|    "main": {
  #|      "type": "record",
  #|      "description": "Record containing a Bluesky post.",
  #|      "key": "tid",
  #|      "record": {
  #|        "type": "object",
  #|        "required": ["text", "createdAt"],
  #|        "properties": {
  #|          "text": {
  #|            "type": "string",
  #|            "maxLength": 3000,
  #|            "maxGraphemes": 300
  #|          },
  #|          "facets": {
  #|            "type": "array",
  #|            "items": { "type": "ref", "ref": "app.bsky.richtext.facet" }
  #|          },
  #|          "reply": { "type": "ref", "ref": "#replyRef" },
  #|          "embed": {
  #|            "type": "union",
  #|            "refs": ["app.bsky.embed.images", "app.bsky.embed.external"]
  #|          },
  #|          "langs": {
  #|            "type": "array",
  #|            "maxLength": 3,
  #|            "items": { "type": "string", "format": "language" }
  #|          },
  #|          "createdAt": { "type": "string", "format": "datetime" }
  #|        }
  #|      }
  #|    },
  #|    "replyRef": {
  #|      "type": "object",
  #|      "required": ["root", "parent"],
  #|      "properties": {
  #|        "root": { "type": "ref", "ref": "com.atproto.repo.strongRef" },
  #|        "parent": { "type": "ref", "ref": "com.atproto.repo.strongRef" }
  #|      }
  #|    }
  #|  }
  #|}

///|
/// `com.atproto.repo.putRecord`, trimmed. Exercises a procedure with
/// parameters absent, an input, an output, a declared error, `knownValues`, and
/// the one `nullable` field that matters in the whole in-scope corpus.
let put_record_doc : String =
  #|{
  #|  "lexicon": 1,
  #|  "id": "com.atproto.repo.putRecord",
  #|  "defs": {
  #|    "main": {
  #|      "type": "procedure",
  #|      "description": "Write a repository record.",
  #|      "input": {
  #|        "encoding": "application/json",
  #|        "schema": {
  #|          "type": "object",
  #|          "required": ["repo", "collection", "rkey", "record"],
  #|          "nullable": ["swapRecord"],
  #|          "properties": {
  #|            "repo": { "type": "string", "format": "at-identifier" },
  #|            "collection": { "type": "string", "format": "nsid" },
  #|            "rkey": { "type": "string", "format": "record-key", "maxLength": 512 },
  #|            "validate": { "type": "boolean" },
  #|            "record": { "type": "unknown" },
  #|            "swapRecord": { "type": "string", "format": "cid" }
  #|          }
  #|        }
  #|      },
  #|      "output": {
  #|        "encoding": "application/json",
  #|        "schema": {
  #|          "type": "object",
  #|          "required": ["uri", "cid"],
  #|          "properties": {
  #|            "uri": { "type": "string", "format": "at-uri" },
  #|            "cid": { "type": "string", "format": "cid" },
  #|            "validationStatus": {
  #|              "type": "string",
  #|              "knownValues": ["valid", "unknown"]
  #|            }
  #|          }
  #|        }
  #|      },
  #|      "errors": [{ "name": "InvalidSwap" }]
  #|    }
  #|  }
  #|}

///|
test "a record document reads" {
  let doc = @lexicon.parse_document(post_doc)
  assert_eq(doc.id.to_string(), "app.bsky.feed.post")
  assert_eq(doc.defs.length(), 2)
  // Document order is preserved, which is what makes generated output stable.
  assert_eq(doc.defs[0].0, "main")
  assert_eq(doc.defs[1].0, "replyRef")
  guard doc.main() is Some(Record(key~, record~, ..)) else {
    fail("main should be a record")
  }
  assert_true(key is Tid)
  assert_eq(record.required, ["text", "createdAt"])
  assert_eq(record.properties.length(), 6)
  // ... and in document order, too.
  assert_eq(record.properties[0].0, "text")
  assert_eq(record.properties[5].0, "createdAt")
}

///|
/// The two length units are different fields and must stay so: `maxLength` is
/// UTF-8 bytes and `maxGraphemes` is what a person calls a character. A post is
/// capped at 3000 of the former and 300 of the latter.
test "byte and grapheme limits are distinct" {
  guard @lexicon.parse_document(post_doc).main() is Some(Record(record~, ..)) else {
    fail("expected a record")
  }
  guard record.properties[0] is (_, Str(text)) else {
    fail("expected a string")
  }
  assert_eq(text.max_length, Some(3000))
  assert_eq(text.max_graphemes, Some(300))
  assert_true(text.min_length is None)
}

///|
/// A format string names a type in `@syntax`, which is the whole reason that
/// package exists.
test "string formats resolve to the eleven known ones" {
  guard @lexicon.parse_document(post_doc).main() is Some(Record(record~, ..)) else {
    fail("expected a record")
  }
  guard record.properties[5] is (_, Str(created)) else {
    fail("expected a string")
  }
  assert_true(created.format is Some(Datetime))
  // Inside an array, too.
  guard record.properties[4] is (_, Array_(langs)) else {
    fail("expected an array")
  }
  assert_eq(langs.max_length, Some(3))
  guard langs.items is Str(lang) else { fail("expected a string") }
  assert_true(lang.format is Some(Language))
  // Every name round-trips.
  for
    name in [
      "datetime", "uri", "at-uri", "did", "handle", "at-identifier", "nsid", "cid",
      "language", "tid", "record-key",
    ] {
    assert_eq(
      @lexicon.StringFormat::of_name(name).unwrap().name(),
      name,
      msg=name,
    )
  }
  assert_true(@lexicon.StringFormat::of_name("email") is None)
}

///|
/// `closed` is absent on almost every union in the corpus, and absent means
/// OPEN -- which is what obliges the generator to emit an `Unknown` variant
/// that round-trips a `$type` this code has never heard of.
test "a union is open unless it says otherwise" {
  guard @lexicon.parse_document(post_doc).main() is Some(Record(record~, ..)) else {
    fail("expected a record")
  }
  guard record.properties[3] is (_, Union(refs~, closed~)) else {
    fail("expected a union")
  }
  assert_false(closed)
  assert_eq(refs, ["app.bsky.embed.images", "app.bsky.embed.external"])
}

///|
/// The three ref spellings, all of which the generator has to resolve.
test "refs keep their spelling for the resolver" {
  guard @lexicon.parse_document(post_doc).main() is Some(Record(record~, ..)) else {
    fail("expected a record")
  }
  // `#name` -- a def in this document.
  guard record.properties[2] is (_, Ref(local_ref)) else {
    fail("expected a ref")
  }
  assert_eq(local_ref, "#replyRef")
  // `nsid` -- another document's `main`.
  guard record.properties[1] is (_, Array_(facets)) else {
    fail("expected an array")
  }
  guard facets.items is Ref(remote) else { fail("expected a ref") }
  assert_eq(remote, "app.bsky.richtext.facet")
}

///|
test "a procedure reads, with its payloads and declared errors" {
  let doc = @lexicon.parse_document(put_record_doc)
  guard doc.main() is Some(Procedure(proc)) else {
    fail("main should be a procedure")
  }
  assert_true(proc.parameters is None)
  guard proc.input is Some(input) else { fail("expected an input") }
  assert_eq(input.encoding, "application/json")
  guard input.schema is Some(Object(schema)) else {
    fail("expected an object schema")
  }
  assert_eq(schema.required, ["repo", "collection", "rkey", "record"])
  // A lexicon `unknown` is where the typed layer necessarily stops.
  guard schema.properties[4] is ("record", Unknown) else {
    fail("record should be unknown")
  }
  guard proc.output is Some(output) else { fail("expected an output") }
  assert_true(output.schema is Some(Object(_)))
  assert_eq(proc.errors.length(), 1)
  assert_eq(proc.errors[0].name, "InvalidSwap")
}

///|
/// `nullable` is a THIRD state, distinct from absent, and `putRecord`'s
/// `swapRecord` is the one place in the in-scope corpus where it carries
/// meaning: null means "must not already exist".
test "nullable is read, and is not the same as required" {
  guard @lexicon.parse_document(put_record_doc).main() is Some(Procedure(proc)) else {
    fail("expected a procedure")
  }
  guard proc.input is Some(input) else { fail("expected an input") }
  guard input.schema is Some(Object(schema)) else { fail("expected an object") }
  assert_eq(schema.nullable, ["swapRecord"])
  assert_false(schema.required.contains("swapRecord"))
}

///|
/// `knownValues` is an OPEN set and is never enforced at runtime -- so the
/// generator emits an enum with an `Other(String)` case, and this is where that
/// distinction is read.
test "knownValues and enum are different fields" {
  guard @lexicon.parse_document(put_record_doc).main() is Some(Procedure(proc)) else {
    fail("expected a procedure")
  }
  guard proc.output is Some(output) else { fail("expected an output") }
  guard output.schema is Some(Object(schema)) else {
    fail("expected an object")
  }
  guard schema.properties[2] is (_, Str(status)) else {
    fail("expected a string")
  }
  assert_eq(status.known_values, Some(["valid", "unknown"]))
  assert_true(status.enum_ is None)
}

///|
/// Parsing a schema is strict where parsing data is lenient. A schema this code
/// misreads produces wrong types for every record that uses it, so the parse
/// stops rather than guessing.
test "malformed documents are refused, with the reason" {
  fn reason_for(text : String) -> String {
    try {
      @lexicon.parse_document(text) |> ignore
      "no error"
    } catch {
      e => e.describe_error()
    }
  }

  assert_eq(
    reason_for("{\"lexicon\":2,\"id\":\"a.b.c\",\"defs\":{}}"),
    "lexicon: unsupported lexicon version: 2",
  )
  assert_eq(
    reason_for("{\"lexicon\":1,\"id\":\"nope\",\"defs\":{}}"),
    "id: NSID needs at least three parts",
  )
  assert_eq(
    reason_for("{\"lexicon\":1,\"id\":\"a.b.c\"}"),
    "defs: missing or not an object",
  )
  assert_eq(
    reason_for(
      "{\"lexicon\":1,\"id\":\"a.b.c\",\"defs\":{\"main\":{\"type\":\"nonsense\"}}}",
    ),
    "defs.main: unknown lexicon type: nonsense",
  )
  // A `ref` may not be a top-level def -- it has nothing to name.
  assert_eq(
    reason_for(
      "{\"lexicon\":1,\"id\":\"a.b.c\",\"defs\":{\"main\":{\"type\":\"ref\",\"ref\":\"#x\"}}}",
    ),
    "defs.main: ref is only valid inside an object, array or payload",
  )
  // A record must be `main`.
  assert_eq(
    reason_for(
      "{\"lexicon\":1,\"id\":\"a.b.c\",\"defs\":{\"other\":{\"type\":\"record\",\"key\":\"tid\",\"record\":{\"type\":\"object\"}}}}",
    ),
    "defs.other: record must be the main definition",
  )
  // A query with an input is not a query.
  assert_eq(
    reason_for(
      "{\"lexicon\":1,\"id\":\"a.b.c\",\"defs\":{\"main\":{\"type\":\"query\",\"input\":{\"encoding\":\"application/json\"}}}}",
    ),
    "defs.main: a query may not have an input",
  )
}

///|
/// A `required` naming a property that does not exist would otherwise become a
/// generated field nobody can set.
test "a required field must exist" {
  fn reason_for(text : String) -> String {
    try {
      @lexicon.parse_document(text) |> ignore
      "no error"
    } catch {
      e => e.describe_error()
    }
  }

  assert_eq(
    reason_for(
      "{\"lexicon\":1,\"id\":\"a.b.c\",\"defs\":{\"main\":{\"type\":\"object\",\"required\":[\"ghost\"],\"properties\":{\"real\":{\"type\":\"string\"}}}}}",
    ),
    "defs.main: required field \"ghost\" is not defined",
  )
}

///|
/// The grammar forbids nested structure without a name, and the generator
/// relies on it: every type it emits has something to be referred to by.
test "arrays may not hold arrays or inline objects" {
  fn reason_for(items : String) -> String {
    try {
      @lexicon.parse_document(
        "{\"lexicon\":1,\"id\":\"a.b.c\",\"defs\":{\"main\":{\"type\":\"array\",\"items\":\{items}}}}",
      )
      |> ignore
      "no error"
    } catch {
      e => e.describe_error()
    }
  }

  assert_eq(
    reason_for("{\"type\":\"array\",\"items\":{\"type\":\"string\"}}"),
    "defs.main.items: array items may not be an array; use a ref",
  )
  assert_eq(
    reason_for("{\"type\":\"object\",\"properties\":{}}"),
    "defs.main.items: array items may not be an object; use a ref",
  )
  assert_eq(reason_for("{\"type\":\"ref\",\"ref\":\"#x\"}"), "no error")
}

///|
/// The four record-key forms, including the `literal:` one that singletons like
/// `app.bsky.actor.profile` use.
test "record keys take four forms" {
  fn key_of(key : String) -> @lexicon.RecordKeyKind raise Error {
    let doc = @lexicon.parse_document(
      "{\"lexicon\":1,\"id\":\"a.b.c\",\"defs\":{\"main\":{\"type\":\"record\",\"key\":\"\{key}\",\"record\":{\"type\":\"object\"}}}}",
    )
    guard doc.main() is Some(Record(key~, ..)) else {
      fail("expected a record")
    }
    key
  }

  assert_true(key_of("any") is Any)
  assert_true(key_of("tid") is Tid)
  assert_true(key_of("nsid") is Nsid)
  assert_eq(key_of("literal:self"), Literal("self"))
  try key_of("sometimes") |> ignore catch {
    _ => ()
  } noraise {
    _ => fail("expected an invalid key to be refused")
  }
}

///|
/// A permission set describes OAuth scopes rather than data. It is kept whole
/// so a document containing one is readable, and the generator skips it --
/// refusing would make nine in-scope Lexicons unreadable for no gain.
test "permission sets are kept, not understood" {
  let doc = @lexicon.parse_document(
    "{\"lexicon\":1,\"id\":\"app.bsky.authFullApp\",\"defs\":{\"main\":{\"type\":\"permission-set\",\"permissions\":[]}}}",
  )
  assert_true(doc.main() is Some(PermissionSet(_)))
  assert_eq(doc.main().unwrap().kind(), "permission-set")
}
