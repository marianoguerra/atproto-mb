// Provenance: interop-test-files/syntax/recordkey_syntax_{valid,invalid}.txt,
// and packages/syntax/tests/recordkey.test.ts, from bluesky-social/atproto.

///|
let record_key_valid : String =
  #|# specs
  #|self
  #|example.com
  #|~1.2-3_
  #|dHJ1ZQ
  #|_
  #|literal:self
  #|pre:fix
  #|
  #|# more corner-cases
  #|:
  #|-
  #|_
  #|~
  #|...
  #|self.
  #|lang:
  #|:lang

///|
let record_key_invalid : String =
  #|# specs
  #|alpha/beta
  #|.
  #|..
  #|@handle
  #|any space
  #|any+space
  #|number[3]
  #|number(3)
  #|"quote"
  #|dHJ1ZQ==

///|
test "the interop corpus" {
  check_corpus(record_key_valid, record_key_invalid, s => {
    RecordKey::parse(s) |> ignore
  })
}

///|
/// The corpus's `#extra` line cannot go in the embedded list: `read_lines`
/// treats a leading `#` as a comment, exactly as the reference harness does, so
/// the line would be skipped rather than tested.
test "a leading hash is not a record key" {
  assert_false(RecordKey::is_valid("#extra"))
}

///|
/// `.` and `..` are excluded for what they mean as path components, not for
/// their characters -- so the reason must say so, and three dots are fine.
test "the two reserved path components are refused by name" {
  fn reason_for(rkey : String) -> String {
    try {
      RecordKey::parse(rkey) |> ignore
      "no error"
    } catch {
      e => e.reason()
    }
  }

  assert_eq(reason_for("."), "record key can not be \".\" or \"..\"")
  assert_eq(reason_for(".."), "record key can not be \".\" or \"..\"")
  assert_true(RecordKey::is_valid("..."))
  assert_true(RecordKey::is_valid("self."))
  assert_eq(reason_for(""), "record key must be 1 to 512 characters")
  assert_eq(reason_for("any space"), "record key syntax not valid (regex)")
}

///|
/// The corpus states both ends as `'o'.repeat(512)` and `'o'.repeat(513)`.
test "the cap is 512 characters" {
  assert_true(RecordKey::is_valid(repeat_str("o", 512)))
  assert_false(RecordKey::is_valid(repeat_str("o", 513)))
  assert_true(RecordKey::is_valid("o"))
  assert_false(RecordKey::is_valid(""))
}

///|
/// Unlike handles, record keys are case-sensitive, so nothing normalizes them.
/// `self` and `Self` are two different records.
test "record keys are case-sensitive" {
  assert_not_eq(RecordKey::parse("self"), RecordKey::parse("Self"))
  assert_eq(RecordKey::parse("Self").to_string(), "Self")
}

///|
/// Every TID is a valid record key, which is what lets most records use one.
test "a TID is a record key" {
  let tid = Tid::from_time(1_700_000_000_000_000L, 42)
  assert_true(RecordKey::is_valid(tid.to_string()))
}
