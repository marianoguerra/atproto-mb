// Not published. This module exists to keep the two published ones free of the
// dependencies below: `moonbitlang/x` (filesystem access, needed by the Lexicon
// code generator and by the conformance tests that read the recorded response
// corpus) and `moonbitlang/async` (the demo CLIs, and any test that has to be
// an `async test`).
//
// Nothing here is part of anyone's public API. The transport a consumer
// actually wants is `marianoguerra/atproto-http`, which is published.

name = "marianoguerra/atproto-ext"

version = "0.1.0"

license = "Apache-2.0"

preferred_target = "native"

description = "Lexicon code generator, vendored lexicons, recorded-response conformance tests and demo CLIs for marianoguerra/atproto. Not published."

import {
  "marianoguerra/atproto@0.1.0",
  "marianoguerra/atproto-http@0.1.0",
  "moonbitlang/async@0.21.0",
  "moonbitlang/x@0.4.49",
}
