// Provenance: interop-test-files/syntax/datetime_syntax_{valid,invalid}.txt and
// datetime_parse_invalid.txt from bluesky-social/atproto.
//
// Upstream splits the invalid cases in two: `syntax_invalid` fails the pattern,
// and `parse_invalid` passes the pattern but is not a real moment ("month
// zero"). Both must be refused by `parse`, so both are checked here -- but
// separately, because which tier a case falls in says which check is doing the
// work, and only one line in `parse_invalid` genuinely needs the calendar.

///|
let datetime_valid : String =
  #|# "preferred"
  #|1985-04-12T23:20:50.123Z
  #|1985-04-12T23:20:50.000Z
  #|2000-01-01T00:00:00.000Z
  #|1985-04-12T23:20:50.123456Z
  #|1985-04-12T23:20:50.120Z
  #|1985-04-12T23:20:50.120000Z
  #|
  #|# "supported"
  #|1985-04-12T23:20:50.1235678912345Z
  #|1985-04-12T23:20:50.100Z
  #|1985-04-12T23:20:50Z
  #|1985-04-12T23:20:50.0Z
  #|1985-04-12T23:20:50.123+00:00
  #|1985-04-12T23:20:50.123-07:00
  #|1985-04-12T23:20:50.123+07:00
  #|1985-04-12T23:20:50.123+01:45
  #|0985-04-12T23:20:50.123-07:00
  #|1985-04-12T23:20:50.123-07:00
  #|0123-01-01T00:00:00.000Z
  #|
  #|# various precisions, up through at least 12 digits
  #|1985-04-12T23:20:50.1Z
  #|1985-04-12T23:20:50.12Z
  #|1985-04-12T23:20:50.123Z
  #|1985-04-12T23:20:50.1234Z
  #|1985-04-12T23:20:50.12345Z
  #|1985-04-12T23:20:50.123456Z
  #|1985-04-12T23:20:50.1234567Z
  #|1985-04-12T23:20:50.12345678Z
  #|1985-04-12T23:20:50.123456789Z
  #|1985-04-12T23:20:50.1234567890Z
  #|1985-04-12T23:20:50.12345678901Z
  #|1985-04-12T23:20:50.123456789012Z
  #|
  #|# extreme but currently allowed
  #|0010-12-31T23:00:00.000Z
  #|1000-12-31T23:00:00.000Z
  #|1900-12-31T23:00:00.000Z
  #|3001-12-31T23:00:00.000Z

///|
let datetime_syntax_invalid : String =
  #|
  #|# subtle changes to: 1985-04-12T23:20:50.123Z
  #|1985-04-12T23:20:50.123z
  #|01985-04-12T23:20:50.123Z
  #|985-04-12T23:20:50.123Z
  #|1985-04-12T23:20:50.Z
  #|1985-04-32T23;20:50.123Z
  #|1985-04-32T23;20:50.123Z
  #|
  #|# en-dash and em-dash
  #|1985—04-32T23;20:50.123Z
  #|1985–04-32T23;20:50.123Z
  #|
  #|# whitespace
  #| 1985-04-12T23:20:50.123Z
  #|1985-04-12T 23:20:50.123Z
  #|
  #|# not enough zero padding
  #|1985-4-12T23:20:50.123Z
  #|1985-04-2T23:20:50.123Z
  #|1985-04-12T3:20:50.123Z
  #|1985-04-12T23:0:50.123Z
  #|1985-04-12T23:20:5.123Z
  #|
  #|# too much zero padding
  #|01985-04-12T23:20:50.123Z
  #|1985-004-12T23:20:50.123Z
  #|1985-04-012T23:20:50.123Z
  #|1985-04-12T023:20:50.123Z
  #|1985-04-12T23:020:50.123Z
  #|1985-04-12T23:20:050.123Z
  #|
  #|# strict capitalization (ISO-8601)
  #|1985-04-12t23:20:50.123Z
  #|1985-04-12T23:20:50.123z
  #|
  #|# RFC-3339, but not ISO-8601
  #|1985-04-12T23:20:50.123-00:00
  #|1985-04-12_23:20:50.123Z
  #|1985-04-12 23:20:50.123Z
  #|
  #|# ISO-8601, but weird
  #|1985-04-274T23:20:50.123Z
  #|
  #|# timezone is required
  #|1985-04-12T23:20:50.123
  #|1985-04-12T23:20:50
  #|
  #|1985-04-12
  #|1985-04-12T23:20Z
  #|1985-04-12T23:20:5Z
  #|1985-04-12T23:20:50.123
  #|+001985-04-12T23:20:50.123Z
  #|23:20:50.123Z
  #|
  #|1985-04-12T23:20:50.123+00
  #|1985-04-12T23:20:50.123+00:0
  #|1985-04-12T23:20:50.123+0:00
  #|1985-04-12T23:20:50.123
  #|1985-04-12T23:20:50.123+0000
  #|1985-04-12T23:20:50.123+00
  #|1985-04-12T23:20:50.123+
  #|1985-04-12T23:20:50.123-
  #|
  #|# ISO-8601, but normalizes to a negative time
  #|0000-01-01T00:00:00+01:00
  #|-000001-12-31T23:00:00.000Z

///|
let datetime_parse_invalid : String =
  #|# superficial syntax parses ok, but are not valid datetimes for semantic reasons (eg, "month zero")
  #|1985-00-12T23:20:50.123Z
  #|1985-04-00T23:20:50.123Z
  #|1985-13-12T23:20:50.123Z
  #|1985-04-12T25:20:50.123Z
  #|1985-04-12T23:99:50.123Z
  #|1985-04-12T23:20:61.123Z

///|
test "the interop corpus: syntax" {
  check_corpus(datetime_valid, datetime_syntax_invalid, s => {
    @syntax.Datetime::parse(s) |> ignore
  })
}

///|
/// These pass the pattern and fail on meaning. Upstream gets it by handing the
/// string to `new Date`; here it is an explicit calendar check, which also
/// catches 31 February -- something upstream's own corpus does not cover.
test "the interop corpus: semantics" {
  check_corpus("", datetime_parse_invalid, s => {
    @syntax.Datetime::parse(s) |> ignore
  })
  for
    value in [
      "1985-02-30T00:00:00.000Z", "1985-04-31T00:00:00.000Z", "1900-02-29T00:00:00.000Z",
      "2100-02-29T00:00:00.000Z",
    ] {
    assert_false(@syntax.Datetime::is_valid(value), msg=value)
  }
  // 2000 is a leap year (divisible by 400) and 2024 is; 1900 and 2100 are not.
  assert_true(@syntax.Datetime::is_valid("2000-02-29T00:00:00.000Z"))
  assert_true(@syntax.Datetime::is_valid("2024-02-29T00:00:00.000Z"))
}

///|
test "trailing whitespace is not trimmed away" {
  assert_false(@syntax.Datetime::is_valid("1985-04-12T23:20:50.123Z "))
  assert_false(@syntax.Datetime::is_valid(" 1985-04-12T23:20:50.123Z"))
}

///|
/// The three atproto-specific restrictions on top of RFC 3339, each with the
/// message that says which one was broken.
test "the atproto restrictions on RFC 3339" {
  fn reason_for(value : String) -> String {
    try {
      @syntax.Datetime::parse(value) |> ignore
      "no error"
    } catch {
      e => e.reason()
    }
  }

  // `-00:00` is well-formed RFC 3339 and means "UTC, offset unknown".
  assert_eq(
    reason_for("1985-04-12T23:20:50.123-00:00"),
    "datetime can not use \"-00:00\" for UTC timezone",
  )
  assert_true(@syntax.Datetime::is_valid("1985-04-12T23:20:50.123+00:00"))
  // A timezone is mandatory.
  assert_false(@syntax.Datetime::is_valid("1985-04-12T23:20:50.123"))
  // Uppercase T and Z only.
  assert_false(@syntax.Datetime::is_valid("1985-04-12t23:20:50.123Z"))
  assert_false(@syntax.Datetime::is_valid("1985-04-12T23:20:50.123z"))
  assert_eq(
    reason_for("1985-4-12T23:20:50.123Z"),
    "datetime is not in a valid format (must match RFC 3339 & ISO 8601 with 'Z' or ±hh:mm timezone)",
  )
}

///|
/// The corpus's last two lines. `0000-01-01T00:00:00+01:00` is the interesting
/// one: it is the OFFSET that pushes the instant before year zero, so a check
/// on the year alone would accept it.
test "an instant before year zero is refused" {
  fn reason_for(value : String) -> String {
    try {
      @syntax.Datetime::parse(value) |> ignore
      "no error"
    } catch {
      e => e.reason()
    }
  }

  assert_eq(
    reason_for("0000-01-01T00:00:00+01:00"),
    "datetime normalized to a negative time",
  )
  // The same local time in UTC, and with a negative offset, are both fine.
  assert_true(@syntax.Datetime::is_valid("0000-01-01T00:00:00Z"))
  assert_true(@syntax.Datetime::is_valid("0000-01-01T00:00:00-01:00"))
}

///|
/// The value re-serializes byte for byte. A record read and written back must
/// not have its `createdAt` rewritten, because that changes the record's CID.
test "the original spelling survives" {
  for value in read_lines(datetime_valid) {
    assert_eq(@syntax.Datetime::parse(value).to_string(), value, msg=value)
  }
  // Precision is preserved exactly, including trailing zeros, which a
  // parse-and-reformat round trip would normalize away.
  assert_eq(
    @syntax.Datetime::parse("1985-04-12T23:20:50.120000Z").to_string(),
    "1985-04-12T23:20:50.120000Z",
  )
  assert_eq(
    @syntax.Datetime::parse("1985-04-12T23:20:50.120000Z").parts().fraction,
    "120000",
  )
  assert_eq(
    @syntax.Datetime::parse("1985-04-12T23:20:50Z").parts().fraction,
    "",
  )
}

///|
test "the components come out as numbers" {
  let p = @syntax.Datetime::parse("1985-04-12T23:20:50.123-07:00").parts()
  assert_eq(p.year, 1985)
  assert_eq(p.month, 4)
  assert_eq(p.day, 12)
  assert_eq(p.hour, 23)
  assert_eq(p.minute, 20)
  assert_eq(p.second, 50)
  assert_eq(p.fraction, "123")
  assert_eq(p.offset_minutes, -420)
  assert_eq(
    @syntax.Datetime::parse("1985-04-12T23:20:50.123+01:45").parts().offset_minutes,
    105,
  )
  assert_eq(
    @syntax.Datetime::parse("1985-04-12T23:20:50.123Z").parts().offset_minutes,
    0,
  )
}

///|
/// The offset is applied, so two spellings of one instant compare equal as
/// seconds even though they are different strings.
test "epoch seconds account for the offset" {
  let utc = @syntax.Datetime::parse("2000-01-01T00:00:00.000Z")
  assert_eq(utc.to_epoch_seconds(), 946684800L)
  assert_eq(
    @syntax.Datetime::parse("1970-01-01T00:00:00Z").to_epoch_seconds(),
    0L,
  )
  // Same instant, three spellings.
  let a = @syntax.Datetime::parse("2000-01-01T00:00:00.000Z")
  let b = @syntax.Datetime::parse("2000-01-01T01:00:00.000+01:00")
  let c = @syntax.Datetime::parse("1999-12-31T19:00:00.000-05:00")
  assert_eq(a.to_epoch_seconds(), b.to_epoch_seconds())
  assert_eq(a.to_epoch_seconds(), c.to_epoch_seconds())
  // ... and they are still three different values, because they are three
  // different strings and the bytes are what a record carries.
  assert_not_eq(a, b)
}

///|
/// `from_epoch_millis` writes the spelling the spec calls "preferred", and what
/// it writes must be what `parse` accepts.
test "generating and parsing agree" {
  assert_eq(
    @syntax.Datetime::from_epoch_millis(0L).to_string(),
    "1970-01-01T00:00:00.000Z",
  )
  assert_eq(
    @syntax.Datetime::from_epoch_millis(946684800123L).to_string(),
    "2000-01-01T00:00:00.123Z",
  )
  // Before the epoch, where a truncating division would round the wrong way.
  assert_eq(
    @syntax.Datetime::from_epoch_millis(-1L).to_string(),
    "1969-12-31T23:59:59.999Z",
  )
  for
    millis in [
      0L, 1L, -1L, -86400000L, 946684800123L, 1700000000000L, 253402300799000L,
    ] {
    let dt = @syntax.Datetime::from_epoch_millis(millis)
    assert_true(@syntax.Datetime::is_valid(dt.to_string()), msg=dt.to_string())
    assert_eq(
      dt.to_epoch_seconds() * 1000L,
      millis - millis % 1000L + (if millis % 1000L < 0L { -1000L } else { 0L }),
      msg=dt.to_string(),
    )
  }
}
