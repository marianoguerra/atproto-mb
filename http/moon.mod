// The native HTTP transport, as its own module, because in MoonBit the module
// is the unit of publication AND of dependencies.
//
// It cannot live in `marianoguerra/atproto`: an import there applies to the
// whole module, so `moonbitlang/async` would land in the dependency graph of
// someone who only wants to build and validate records on wasm-gc. It should
// not stay in `marianoguerra/atproto-ext` either -- that module is not
// published, and it carries the Lexicon code generator, `moonbitlang/x` and the
// recorded response corpus, none of which a consumer of a transport wants.
//
// So: one module, one package, two dependencies. What a caller who wants to
// reach a PDS over a socket needs, and nothing else.

name = "marianoguerra/atproto-http"

version = "0.1.0"

readme = "README.md"

repository = "https://github.com/marianoguerra/atproto-mb"

license = "Apache-2.0"

keywords = [ "atproto", "bluesky", "xrpc", "http", "transport" ]

preferred_target = "native"

description = "Native HTTP transport for marianoguerra/atproto, over moonbitlang/async. Implements @xrpc.Transport; native target only."

import {
  "marianoguerra/atproto@0.1.0",
  "moonbitlang/async@0.20.4",
}
