// Provenance: interop-test-files/syntax/tid_syntax_{valid,invalid}.txt, and
// packages/syntax/tests/tid.test.ts, from bluesky-social/atproto.

///|
let tid_valid : String =
  #|# 13 digits
  #|# 234567abcdefghijklmnopqrstuvwxyz
  #|
  #|3jzfcijpj2z2a
  #|7777777777777
  #|3zzzzzzzzzzzz
  #|
  #|# letter first characters (decoded value < 16, high bit zero)
  #|a222222222222
  #|j222222222222
  #|azzzzzzzzzzzz

///|
let tid_invalid : String =
  #|# not base32
  #|3jzfcijpj2z21
  #|0000000000000
  #|
  #|# too long/short
  #|3jzfcijpj2z2aa
  #|3jzfcijpj2z2
  #|
  #|# old dashes syntax not actually supported (TTTT-TTT-TTTT-CC)
  #|3jzf-cij-pj2z-2a
  #|
  #|# high bit can't be high
  #|zzzzzzzzzzzzz
  #|kjzfcijpj2z2a

///|
test "the interop corpus" {
  check_corpus(tid_valid, tid_invalid, s => @syntax.Tid::parse(s) |> ignore)
}

///|
/// The corpus states this rule twice -- `zzzzzzzzzzzzz` and `kjzfcijpj2z2a` --
/// and it is the one that catches a validator written as "13 characters from
/// the alphabet". `k` is digit 16, so it sets the bit that must be zero.
test "the first digit carries the always-zero high bit" {
  assert_true(@syntax.Tid::is_valid("j222222222222"))
  assert_false(@syntax.Tid::is_valid("k222222222222"))
  // Every digit from `k` up is refused in first position and accepted after it.
  for c in "klmnopqrstuvwxyz".iter() {
    let first = String::from_array([c]) + "222222222222"
    assert_false(@syntax.Tid::is_valid(first), msg=first)
    let later = "3" + String::from_array([c]) + "22222222222"
    assert_true(@syntax.Tid::is_valid(later), msg=later)
  }
}

///|
/// The property the whole format exists for. If this fails, record ordering is
/// wrong everywhere and nothing else in the library will notice.
test "lexicographic order is chronological order" {
  let a = @syntax.Tid::from_time(1_700_000_000_000_000L, 42)
  let b = @syntax.Tid::from_time(1_700_000_000_000_001L, 7)
  let c = @syntax.Tid::from_time(1_800_000_000_000_000L, 0)
  assert_true(a < b)
  assert_true(b < c)
  // ... and as strings, which is how a server sorts them.
  assert_true(a.to_string() < b.to_string())
  assert_true(b.to_string() < c.to_string())
}

///|
test "a generated TID round-trips through its own accessors" {
  let micros = 1_700_000_000_123_456L
  let tid = @syntax.Tid::from_time(micros, 517)
  assert_eq(tid.to_string().length(), 13)
  assert_true(@syntax.Tid::is_valid(tid.to_string()))
  assert_eq(tid.timestamp(), micros)
  assert_eq(tid.clock_id(), 517)
}

///|
/// The timestamp is left-padded rather than truncated. Without the padding a
/// small timestamp yields a short string, and every accessor that slices by
/// position then reads the wrong digits -- which is a live bug in rsky's
/// `TID::from_time`.
test "small timestamps are padded, not shortened" {
  let tid = @syntax.Tid::from_time(1L, 0)
  assert_eq(tid.to_string(), "2222222222322")
  assert_eq(tid.to_string().length(), 13)
  assert_eq(tid.timestamp(), 1L)
  assert_eq(tid.clock_id(), 0)
  assert_eq(@syntax.Tid::from_time(0L, 0).to_string(), "2222222222222")
}

///|
/// `from_time` is total: it masks rather than failing, so no argument produces
/// something `parse` would reject.
test "out-of-range inputs are masked, not rejected" {
  for micros in [0L, 1L, -1L, 9_223_372_036_854_775_807L] {
    for clock in [0, 1, 1023, 1024, 99999] {
      let tid = @syntax.Tid::from_time(micros, clock)
      assert_true(@syntax.Tid::is_valid(tid.to_string()), msg=tid.to_string())
    }
  }
}

///|
/// A ticker must never repeat or go backwards, including when the clock does.
/// This is what stops two records written in the same microsecond from
/// colliding on their key.
test "the ticker is monotonic across a stalled and a reversed clock" {
  let ticker = @syntax.Ticker::new(42)
  let stalled = []
  for _ in 0..<5 {
    stalled.push(ticker.next(1_700_000_000_000_000L))
  }
  for i in 1..<stalled.length() {
    assert_true(stalled[i] > stalled[i - 1], msg="stalled clock")
  }
  // The clock jumps backwards by a full second; the TIDs must still increase.
  let after = ticker.next(1_699_999_999_000_000L)
  assert_true(after > stalled[stalled.length() - 1], msg="reversed clock")
  let forward = ticker.next(1_800_000_000_000_000L)
  assert_true(forward > after)
  assert_eq(forward.timestamp(), 1_800_000_000_000_000L)
}

///|
test "the clock id distinguishes writers within one microsecond" {
  let now = 1_700_000_000_000_000L
  assert_not_eq(@syntax.Tid::from_time(now, 1), @syntax.Tid::from_time(now, 2))
  assert_eq(
    @syntax.Tid::from_time(now, 1).timestamp(),
    @syntax.Tid::from_time(now, 2).timestamp(),
  )
}
