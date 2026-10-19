// The interop corpus, and the two helpers every syntax test uses to read it.
//
// These lists are `interop-test-files/syntax/*.txt` from bluesky-social/atproto,
// which is the corpus every implementation of the protocol is expected to pass
// -- the TypeScript, Go and Rust ones all run exactly these strings. They are
// embedded rather than read from disk on purpose: all nine files together are
// under 20 KB, and reading them would put a filesystem dependency in the one
// package whose whole job is to have none, costing this library three backends
// to save 20 KB.
//
// `read_lines` reproduces the reference harness's own reader, which drops blank
// lines and `#` comments, so the corpus can be pasted in unedited -- comments
// and all -- and stay diffable against upstream.
//
// Provenance: github.com/bluesky-social/atproto, interop-test-files/syntax/.

///|
/// Blank lines and `#` comments are not test cases. This mirrors `readLines` in
/// packages/syntax/tests/_utils.ts.
fn read_lines(corpus : String) -> Array[String] {
  let out = []
  for line in corpus.split("\n") {
    let text = line.to_owned()
    if text.length() > 0 && !text.has_prefix("#") {
      out.push(text)
    }
  }
  out
}

///|
/// Asserts that every line of `valid` parses and every line of `invalid` does
/// not, reporting the offending line -- without which a failure in a 90-line
/// corpus tells you only that something is wrong.
fn check_corpus(
  valid : String,
  invalid : String,
  parse : (String) -> Unit raise @syntax.SyntaxError,
) -> Unit raise Error {
  for line in read_lines(valid) {
    parse(line) catch {
      e => fail("expected valid, was rejected: \{line}\n  \{e}")
    }
  }
  for line in read_lines(invalid) {
    // `noraise` rather than a `fail` inside the `try` body: a `fail` there
    // raises, and the `catch` arm would swallow it and pass.
    try parse(line) catch {
      _ => ()
    } noraise {
      _ => fail("expected invalid, was accepted: \{line}")
    }
  }
}
