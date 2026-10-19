// Provenance: interop-test-files/syntax/did_syntax_{valid,invalid}.txt, and
// packages/syntax/tests/did.test.ts, from bluesky-social/atproto.

///|
/// Verbatim from `did_syntax_valid.txt`, less the two 250+ character lines,
/// which are built below rather than pasted -- their point is their length, and
/// a 2503-character string literal in a test file obscures every case near it.
let did_valid : String =
  #|did:method:val
  #|did:method:VAL
  #|did:method:val123
  #|did:method:123
  #|did:method:val-two
  #|did:method:val_two
  #|did:method:val.two
  #|did:method:val:two
  #|did:method:val%BB
  #|did:m:v
  #|did:method::::val
  #|did:method:-
  #|did:method:-:_:.:%ab
  #|did:method:.
  #|did:method:_
  #|did:method::.
  #|
  #|# allows some real DID values
  #|did:onion:2gzyxa5ihm7nsggfxnu52rck2vv4rvmdlkiu3zzui5du4xyclen53wid
  #|did:example:123456789abcdefghi
  #|did:plc:7iza6de2dwap2sbkpav7c6c6
  #|did:web:example.com
  #|did:web:localhost%3A1234
  #|did:key:zQ3shZc2QzApp2oymGvQbzP8eKheVshBHbU4ZYjeXqwSKEn6N
  #|did:ethr:0xb9c5714089478a327f09197987f16f9e5d936e8a

///|
/// Verbatim from `did_syntax_invalid.txt`, less the over-length line.
let did_invalid : String =
  #|did
  #|didmethodval
  #|method:did:val
  #|did:method:
  #|didmethod:val
  #|did:methodval)
  #|:did:method:val
  #|did.method.val
  #|did:method:val:
  #|did:method:val%
  #|DID:method:val
  #|did:METHOD:val
  #|did:m123:val
  #|did:method:val/two
  #|did:method:val?two
  #|did:method:val#two

///|
fn repeat_v(n : Int32) -> String {
  let b = StringBuilder(size_hint=n)
  for _ in 0..<n {
    b.write_char('v')
  }
  b.to_string()
}

///|
test "the interop corpus" {
  check_corpus(did_valid, did_invalid, s => @syntax.Did::parse(s) |> ignore)
}

///|
/// The two length cases the corpus states as literals: 252 characters is long
/// but legal, 2503 is over the 2048 cap.
test "the length cap is 2048, and it is a cap on the whole DID" {
  let long_but_legal = "did:method:" + repeat_v(241)
  assert_eq(long_but_legal.length(), 252)
  assert_true(@syntax.Did::is_valid(long_but_legal))
  let too_long = "did:method:" + repeat_v(2492)
  assert_eq(too_long.length(), 2503)
  assert_false(@syntax.Did::is_valid(too_long))

  // Exactly at the cap is allowed; one over is not.
  assert_true(@syntax.Did::is_valid("did:method:" + repeat_v(2048 - 11)))
  assert_false(@syntax.Did::is_valid("did:method:" + repeat_v(2048 - 10)))
}

///|
/// The reported reason is the first rule broken, not an arbitrary one. This is
/// what pins the check order against the reference implementation -- every
/// input below breaks more than one rule.
test "the reason names the first rule broken" {
  fn reason_for(did : String) -> String {
    try {
      @syntax.Did::parse(did) |> ignore
      "no error"
    } catch {
      e => e.reason()
    }
  }

  // Breaks prefix AND method-case; prefix is reported.
  assert_eq(reason_for("DID:method:val"), "DID requires \"did:\" prefix")
  // Breaks trailing-colon AND would break nothing else; and note it is checked
  // before the character set, which `:` also satisfies.
  assert_eq(
    reason_for("did:method:val:"),
    "DID can not end with \":\" or \"%\"",
  )
  assert_eq(
    reason_for("did:method:val)"),
    "Disallowed characters in DID (ASCII letters, digits, and a couple other characters only)",
  )
  assert_eq(
    reason_for("did:methodval"),
    "DID requires prefix, method, and method-specific content",
  )
  assert_eq(
    reason_for("did:METHOD:val"),
    "DID method must be lower-case letters",
  )
  assert_eq(reason_for("did::val"), "DID method must be lower-case letters")
}

///|
test "the method is recoverable, including when the content contains colons" {
  assert_eq(
    @syntax.Did::parse("did:plc:7iza6de2dwap2sbkpav7c6c6").method_name(),
    "plc",
  )
  assert_eq(@syntax.Did::parse("did:method:val:two").method_name(), "method")
  assert_eq(@syntax.Did::parse("did:m:v").method_name(), "m")
}

///|
test "kind and input travel with the error" {
  try @syntax.Did::parse("nope") |> ignore catch {
    e => {
      assert_true(e.kind() is Did)
      assert_eq(e.input(), "nope")
    }
  } noraise {
    _ => fail("expected a raise")
  }
}
