// Provenance: interop-test-files/syntax/nsid_syntax_{valid,invalid}.txt, and
// packages/syntax/tests/nsid.test.ts, from bluesky-social/atproto.

///|
let nsid_valid : String =
  #|# length checks
  #|com.ooooooooooooooooooooooooooooooooooooooooooooooooooooooooooooooo.foo
  #|com.example.ooooooooooooooooooooooooooooooooooooooooooooooooooooooooooooooo
  #|
  #|# valid examples
  #|com.example.fooBar
  #|com.example.fooBarV2
  #|net.users.bob.ping
  #|a.b.c
  #|m.xn--masekowski-d0b.pl
  #|one.two.three
  #|one.two.three.four-and.FiVe
  #|one.2.three
  #|a-0.b-1.c
  #|a0.b1.cc
  #|cn.8.lex.stuff
  #|test.12345.record
  #|a01.thing.record
  #|a.0.c
  #|xn--fiqs8s.xn--fiqa61au8b7zsevnm8ak20mc4a87e.record.two
  #|a0.b1.c3
  #|com.example.f00
  #|
  #|# allows onion (Tor) NSIDs
  #|onion.expyuzz4wqqyqhjn.spec.getThing
  #|onion.g2zyxa5ihm7nsggfxnu52rck2vv4rvmdlkiu3zzui5du4xyclen53wid.lex.deleteThing
  #|
  #|# allows starting-with-numeric segments (same as domains)
  #|org.4chan.lex.getThing
  #|cn.8.lex.stuff
  #|onion.2gzyxa5ihm7nsggfxnu52rck2vv4rvmdlkiu3zzui5du4xyclen53wid.lex.deleteThing

///|
/// `one.two.three ` (trailing space) is omitted -- see the whitespace test
/// below, and the same note in `handle_test.mbt`.
let nsid_invalid : String =
  #|# length checks
  #|com.oooooooooooooooooooooooooooooooooooooooooooooooooooooooooooooooo.foo
  #|com.example.oooooooooooooooooooooooooooooooooooooooooooooooooooooooooooooooo
  #|
  #|# invalid examples
  #|com.example.foo.*
  #|com.example.foo.blah*
  #|com.example.foo.*blah
  #|com.exa💩ple.thing
  #|a-0.b-1.c-3
  #|a-0.b-1.c-o
  #|1.0.0.127.record
  #|0two.example.foo
  #|example.com
  #|com.example
  #|a.
  #|.one.two.three
  #|one.two..three
  #|one .two.three
  #| one.two.three
  #|com.atproto.feed.p@st
  #|com.atproto.feed.p_st
  #|com.atproto.feed.p*st
  #|com.atproto.feed.po#t
  #|com.atproto.feed.p!ot
  #|com.example-.foo
  #|com.example.fooBar.2

///|
test "the interop corpus" {
  check_corpus(nsid_valid, nsid_invalid, s => @syntax.Nsid::parse(s) |> ignore)
}

///|
test "surrounding whitespace is not trimmed away" {
  assert_false(@syntax.Nsid::is_valid("one.two.three "))
  assert_false(@syntax.Nsid::is_valid(" one.two.three"))
}

///|
/// The corpus's two long lines: 317 is the cap, and it is 253 + 1 + 63 because
/// the authority is a domain name and the name is one more DNS label.
test "the overall cap is 317 characters" {
  let at_cap = "com." + repeat_str("middle.", 40) + "foo"
  assert_eq(at_cap.length(), 287)
  assert_true(@syntax.Nsid::is_valid(at_cap))
  let over_cap = "com." + repeat_str("middle.", 50) + "foo"
  assert_eq(over_cap.length(), 357)
  assert_false(@syntax.Nsid::is_valid(over_cap))
}

///|
/// The name part is stricter than the authority parts, and this is the rule a
/// hand-written validator most often gets wrong. Every left-hand pair below is
/// legal in an authority segment and illegal as the name.
test "the name part forbids hyphens and a leading digit" {
  assert_true(@syntax.Nsid::is_valid("one.two.three.four-and.FiVe"))
  assert_false(@syntax.Nsid::is_valid("a-0.b-1.c-3"))
  assert_true(@syntax.Nsid::is_valid("a.0.c"))
  assert_false(@syntax.Nsid::is_valid("com.example.fooBar.2"))
}

///|
/// Only the FIRST authority segment may not start with a digit; middle ones
/// may, because domain labels may.
test "a leading digit is refused in the first segment only" {
  assert_false(@syntax.Nsid::is_valid("0two.example.foo"))
  assert_false(@syntax.Nsid::is_valid("1.0.0.127.record"))
  assert_true(@syntax.Nsid::is_valid("cn.8.lex.stuff"))
  assert_true(@syntax.Nsid::is_valid("test.12345.record"))
}

///|
/// The authority is the domain in reverse. `app.bsky.feed.post` is published by
/// whoever controls `bsky.app`, not `app.bsky`.
test "the authority reverses back into DNS order" {
  let post = @syntax.Nsid::parse("app.bsky.feed.post")
  assert_eq(post.authority(), "feed.bsky.app")
  assert_eq(post.name(), "post")
  let short = @syntax.Nsid::parse("a.b.c")
  assert_eq(short.authority(), "b.a")
  assert_eq(short.name(), "c")
}

///|
test "the reason names the first rule broken" {
  fn reason_for(nsid : String) -> String {
    try {
      @syntax.Nsid::parse(nsid) |> ignore
      "no error"
    } catch {
      e => e.reason()
    }
  }

  assert_eq(
    reason_for("com.atproto.feed.p_st"),
    "Disallowed characters in NSID (ASCII letters, digits, dashes, periods only)",
  )
  assert_eq(reason_for("com.example"), "NSID needs at least three parts")
  assert_eq(reason_for("one.two..three"), "NSID parts can not be empty")
  assert_eq(
    reason_for("com." + repeat_str("o", 64) + ".foo"),
    "NSID part too long (max 63 chars)",
  )
  assert_eq(
    reason_for("com.example-.foo"),
    "NSID parts can not start or end with hyphen",
  )
  assert_eq(
    reason_for("0two.example.foo"),
    "NSID first part may not start with a digit",
  )
  assert_eq(
    reason_for("a-0.b-1.c-3"),
    "NSID name part must be only letters and digits (and no leading digit)",
  )
}
