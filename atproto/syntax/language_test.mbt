// Provenance: interop-test-files/syntax/language_syntax_{valid,invalid}.txt and
// language_parse_invalid.txt from bluesky-social/atproto.
//
// The three files map onto the two levels exactly: `syntax_valid` passes both,
// `syntax_invalid` fails both, and `parse_invalid` is the gap -- well-formed,
// but not valid. That gap is the whole reason `is_well_formed` exists as a
// separate entry point, and the reason a decoder must call it rather than
// `parse`.

///|
let language_valid : String =
  #|ja
  #|ban
  #|pt-BR
  #|hy-Latn-IT-arevela
  #|en-GB
  #|zh-Hant
  #|sgn-BE-NL
  #|es-419
  #|en-GB-boont-r-extended-sequence-x-private
  #|
  #|# grandfathered
  #|zh-hakka
  #|i-default
  #|i-navajo
  #|
  #|# https://github.com/sebinsua/ietf-language-tag-regex/blob/master/test.js
  #|de-CH-1901
  #|qaa-Qaaa-QM-x-southern
  #|
  #|# private-use subtags are case-insensitive (RFC 5646 §2.1.1)
  #|X-fr-CH
  #|de-X-foo
  #|
  #|# multiple distinct (non-duplicate) variant/extension singleton subtags remain valid
  #|sl-rozaj-biske
  #|en-u-co-phonebk-t-en-US

///|
let language_syntax_invalid : String =
  #|.
  #|123
  #|j
  #|ja-
  #|a-DE
  #|
  #|# part of the "invalid" interop test, but current tests allow them:
  #|
  #|# jaja
  #|# JA
  #|
  #|# technically not valid, but allowing in naive parser
  #|de-419-DE

///|
let language_parse_invalid : String =
  #|# well-formed BCP 47 syntax, but not "valid" per RFC 5646 §2.2.9 / §4.1
  #|# because a variant or extension singleton subtag is repeated
  #|
  #|# duplicate variant subtag
  #|de-DE-1901-1901
  #|
  #|# duplicate variant subtag, case-insensitive match
  #|en-rozaj-ROZAJ
  #|
  #|# duplicate extension singleton subtag
  #|en-a-foo-a-bar
  #|
  #|# duplicate extension singleton subtag, case-insensitive match
  #|en-u-co-phonebk-U-ca-buddhist
  #|
  #|# well-formed, but the primary language subtag must be a lowercase 2-3 letter
  #|# code (RFC 5646 §2.1.1) — an uppercase primary subtag or a bare 4-letter run
  #|# is rejected by strict parsing while staying well-formed for isValidLanguage
  #|JA
  #|jaja

///|
test "the interop corpus: well-formed and valid" {
  check_corpus(language_valid, language_syntax_invalid, s => {
    @syntax.Language::parse(s) |> ignore
  })
  // Everything valid is also well-formed, by definition.
  for tag in read_lines(language_valid) {
    assert_true(@syntax.Language::is_well_formed(tag), msg=tag)
  }
}

///|
/// The gap between the two levels. Every line here is accepted by
/// `is_well_formed` -- which is what the Lexicon `language` format applies, so
/// records containing them exist and must decode -- and refused by `parse`.
test "the interop corpus: well-formed but not valid" {
  for tag in read_lines(language_parse_invalid) {
    assert_true(
      @syntax.Language::is_well_formed(tag),
      msg="should be well-formed: \{tag}",
    )
    assert_false(
      @syntax.Language::is_valid(tag),
      msg="should not be valid: \{tag}",
    )
  }
}

///|
/// The two rules that make up the gap, named. Neither can be written as a
/// pattern: duplicate detection needs a pass over the subtags.
test "the strict rules, one at a time" {
  fn reason_for(tag : String) -> String {
    try {
      @syntax.Language::parse(tag) |> ignore
      "no error"
    } catch {
      e => e.reason()
    }
  }

  assert_eq(
    reason_for("JA"),
    "language primary subtag must be 2-3 lower-case letters (RFC 5646 2.1.1)",
  )
  assert_eq(
    reason_for("jaja"),
    "language primary subtag must be 2-3 lower-case letters (RFC 5646 2.1.1)",
  )
  assert_eq(
    reason_for("de-DE-1901-1901"),
    "language has a repeated variant subtag",
  )
  assert_eq(
    reason_for("en-a-foo-a-bar"),
    "language has a repeated extension singleton subtag",
  )
  // Distinct variants and distinct singletons are fine; it is only repeats.
  assert_true(@syntax.Language::is_valid("sl-rozaj-biske"))
  assert_true(@syntax.Language::is_valid("en-u-co-phonebk-t-en-US"))
}

///|
/// Grandfathered tags do not fit the grammar and are matched whole. Without
/// this, `i-default` fails on its one-letter primary subtag and `sgn-BE-NL` on
/// its second region-shaped subtag.
test "grandfathered tags bypass the grammar" {
  for tag in ["i-default", "i-navajo", "zh-hakka", "sgn-BE-NL", "en-GB-oed"] {
    assert_true(@syntax.Language::is_valid(tag), msg=tag)
  }
  // Matched case-insensitively, as RFC 5646 requires.
  assert_true(@syntax.Language::is_valid("I-DEFAULT"))
  assert_true(@syntax.Language::is_valid("Sgn-Be-Nl"))
}

///|
/// A private-use tag names no language, so the primary-subtag rule cannot
/// apply to it -- and `X-fr-CH` in the valid corpus is there to say the `x` is
/// case-insensitive too.
test "private-use tags name no language" {
  assert_true(@syntax.Language::is_valid("X-fr-CH"))
  assert_true(@syntax.Language::is_valid("x-whatever"))
  assert_true(@syntax.Language::is_valid("de-X-foo"))
  assert_true(@syntax.Language::parse("X-fr-CH").primary() is None)
  assert_eq(@syntax.Language::parse("de-X-foo").primary(), Some("de"))
  // An `x` with nothing after it is not a private-use section.
  assert_false(@syntax.Language::is_well_formed("x"))
  assert_false(@syntax.Language::is_well_formed("de-x"))
}

///|
test "the subtags are recognised for what they are" {
  assert_eq(
    @syntax.Language::parse("en-GB-boont-r-extended-sequence-x-private").primary(),
    Some("en"),
  )
  assert_eq(@syntax.Language::parse("hy-Latn-IT-arevela").primary(), Some("hy"))
  assert_eq(@syntax.Language::parse("es-419").primary(), Some("es"))
  assert_eq(
    @syntax.Language::parse("qaa-Qaaa-QM-x-southern").primary(),
    Some("qaa"),
  )
}

///|
/// The tag round-trips byte for byte, case included. Nothing normalizes,
/// because a record carries the bytes it was written with.
test "the original spelling survives" {
  for tag in read_lines(language_valid) {
    assert_eq(@syntax.Language::parse(tag).to_string(), tag, msg=tag)
  }
  assert_eq(@syntax.Language::parse("X-fr-CH").to_string(), "X-fr-CH")
  assert_eq(@syntax.Language::parse("zh-Hant").to_string(), "zh-Hant")
}
