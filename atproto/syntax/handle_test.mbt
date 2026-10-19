// Provenance: interop-test-files/syntax/handle_syntax_{valid,invalid}.txt, and
// packages/syntax/tests/handle.test.ts, from bluesky-social/atproto.
//
// The corpus is pasted unedited, comments included, because its comments are
// what say WHY a line is there -- "allows punycode handles", "does not allow IP
// addresses as handles" -- and `read_lines` drops them anyway.

///|
let handle_valid : String =
  #|# allows valid handles
  #|A.ISI.EDU
  #|XX.LCS.MIT.EDU
  #|SRI-NIC.ARPA
  #|john.test
  #|jan.test
  #|a234567890123456789.test
  #|john2.test
  #|john-john.test
  #|john.bsky.app
  #|jo.hn
  #|a.co
  #|a.org
  #|joh.n
  #|j0.h0
  #|jaymome-johnber123456.test
  #|jay.mome-johnber123456.test
  #|john.test.bsky.app
  #|
  #|# max segment: 'short.' + 'o'.repeat(63) + '.test'
  #|short.ooooooooooooooooooooooooooooooooooooooooooooooooooooooooooooooo.test
  #|
  #|# NOTE: this probably isn't ever going to be a real domain, but my read of the RFC is that it would be possible
  #|john.t
  #|
  #|# allows .local and .arpa handles (proto-level)
  #|laptop.local
  #|laptop.arpa
  #|
  #|# allows punycode handles
  #|xn--ls8h.test
  #|xn--bcher-kva.tld
  #|xn--3jk.com
  #|xn--w3d.com
  #|xn--vqb.com
  #|xn--ppd.com
  #|xn--cs9a.com
  #|xn--8r9a.com
  #|xn--cfd.com
  #|xn--5jk.com
  #|xn--2lb.com
  #|
  #|# allows onion (Tor) handles
  #|expyuzz4wqqyqhjn.onion
  #|friend.expyuzz4wqqyqhjn.onion
  #|g2zyxa5ihm7nsggfxnu52rck2vv4rvmdlkiu3zzui5du4xyclen53wid.onion
  #|friend.g2zyxa5ihm7nsggfxnu52rck2vv4rvmdlkiu3zzui5du4xyclen53wid.onion
  #|2gzyxa5ihm7nsggfxnu52rck2vv4rvmdlkiu3zzui5du4xyclen53wid.onion
  #|friend.2gzyxa5ihm7nsggfxnu52rck2vv4rvmdlkiu3zzui5du4xyclen53wid.onion
  #|
  #|# correctly validates corner cases (modern vs. old RFCs)
  #|12345.test
  #|8.cn
  #|4chan.org
  #|4chan.o-g
  #|blah.4chan.org
  #|thing.a01
  #|120.0.0.1.com
  #|0john.test
  #|9sta--ck.com
  #|99stack.com
  #|0ohn.test
  #|john.t--t
  #|thing.0aa.thing
  #|
  #|# examples from stackoverflow
  #|stack.com
  #|sta-ck.com
  #|sta---ck.com
  #|sta--ck9.com
  #|stack99.com
  #|sta99ck.com
  #|google.com.uk
  #|google.co.in
  #|google.com
  #|maselkowski.pl
  #|m.maselkowski.pl
  #|xn--masekowski-d0b.pl
  #|xn--fiqa61au8b7zsevnm8ak20mc4a87e.xn--fiqs8s
  #|xn--stackoverflow.com
  #|stackoverflow.xn--com
  #|stackoverflow.co.uk

///|
let handle_invalid : String =
  #|# throws on invalid handles
  #|did:thing.test
  #|did:thing
  #|john-.test
  #|john.0
  #|john.-
  #|xn--bcher-.tld
  #|john..test
  #|jo_hn.test
  #|-john.test
  #|.john.test
  #|jo!hn.test
  #|jo%hn.test
  #|jo&hn.test
  #|jo@hn.test
  #|jo*hn.test
  #|jo|hn.test
  #|jo:hn.test
  #|jo/hn.test
  #|john💩.test
  #|bücher.test
  #|john .test
  #|john.test.
  #|john
  #|john.
  #|.john
  #|.john.test
  #| john.test
  #|joh-.test
  #|john.-est
  #|john.tes-
  #|
  #|# max segment: 'short.' + 'o'.repeat(64) + '.test'
  #|short.oooooooooooooooooooooooooooooooooooooooooooooooooooooooooooooooo.test
  #|
  #|# throws on "dotless" TLD handles
  #|org
  #|ai
  #|gg
  #|io
  #|
  #|# correctly validates corner cases (modern vs. old RFCs)
  #|cn.8
  #|thing.0aa
  #|
  #|# does not allow IP addresses as handles
  #|127.0.0.1
  #|192.168.0.142
  #|fe80::7325:8a97:c100:94b
  #|2600:3c03::f03c:9100:feb0:af1f
  #|
  #|# examples from stackoverflow
  #|-notvalid.at-all
  #|-thing.com
  #|www.masełkowski.pl.com

///|
fn repeat_str(s : String, n : Int32) -> String {
  let b = StringBuilder()
  for _ in 0..<n {
    b.write_string(s)
  }
  b.to_string()
}

///|
test "the interop corpus" {
  check_corpus(handle_valid, handle_invalid, s => {
    @syntax.Handle::parse(s) |> ignore
  })
}

///|
/// The corpus states these two as expressions rather than literals; so do we.
test "the overall cap is 253 characters" {
  let at_cap = "shoooort" +
    repeat_str(".loooooooooooooooooooooooooong", 8) +
    ".test"
  assert_eq(at_cap.length(), 253)
  assert_true(@syntax.Handle::is_valid(at_cap))
  let over_cap = "shoooort" +
    repeat_str(".loooooooooooooooooooooooooong", 9) +
    ".test"
  assert_eq(over_cap.length(), 283)
  assert_false(@syntax.Handle::is_valid(over_cap))
}

///|
/// Normalization is part of parsing, not a separate step a caller can forget.
test "parsing lower-cases" {
  assert_eq(@syntax.Handle::parse("A.ISI.EDU").to_string(), "a.isi.edu")
  assert_eq(@syntax.Handle::parse("John.Test").to_string(), "john.test")
  assert_eq(@syntax.Handle::parse("a.co"), @syntax.Handle::parse("A.CO"))
}

///|
/// `unchecked` does NOT normalize -- which is the whole reason it is spelled
/// that way, and why it must not be used on input that has not been through
/// `parse` at some earlier boundary.
test "unchecked does not normalize" {
  assert_eq(@syntax.Handle::unchecked("A.CO").to_string(), "A.CO")
}

///|
test "the reason names the first rule broken" {
  fn reason_for(handle : String) -> String {
    try {
      @syntax.Handle::parse(handle) |> ignore
      "no error"
    } catch {
      e => e.reason()
    }
  }

  assert_eq(
    reason_for("jo_hn.test"),
    "Disallowed characters in handle (ASCII letters, digits, dashes, periods only)",
  )
  assert_eq(reason_for("org"), "Handle domain needs at least two parts")
  assert_eq(reason_for("john..test"), "Handle parts can not be empty")
  assert_eq(
    reason_for("short." + repeat_str("o", 64) + ".test"),
    "Handle part too long (max 63 chars)",
  )
  assert_eq(
    reason_for("john-.test"),
    "Handle parts can not start or end with hyphens",
  )
  assert_eq(
    reason_for("cn.8"),
    "Handle final component (TLD) must start with ASCII letter",
  )
}

///|
/// The disallowed-TLD list is policy, applied separately -- so these parse and
/// then fail a different question. The corpus asserts the first half of that
/// ("allows .local and .arpa handles (proto-level)"); this asserts the second.
test "TLD policy is separate from syntax" {
  for handle in ["laptop.local", "laptop.arpa", "friend.expyuzz4wqqyqhjn.onion"] {
    let h = @syntax.Handle::parse(handle)
    assert_false(h.is_valid_tld(), msg=handle)
  }
  assert_true(@syntax.Handle::parse("john.test").is_valid_tld())
  assert_true(@syntax.Handle::parse("john.bsky.app").is_valid_tld())
}

///|
test "the handle.invalid sentinel is itself a valid handle" {
  let h = @syntax.Handle::parse(@syntax.INVALID_HANDLE)
  assert_true(h.is_invalid_sentinel())
  assert_false(@syntax.Handle::parse("john.test").is_invalid_sentinel())
}
