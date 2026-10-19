# Changelog

## 0.1.3

`marianoguerra/atproto` and `marianoguerra/atproto-http`, versioned and released
together, as always.

### Changed

Builds clean under `--deny-warn` on the current toolchain (moon 0.1.20261016,
moonc v0.10.16). That toolchain hides trait methods behind warning 0079 unless
a type re-exports them, so every public type now says which ones it keeps
callable with an explicit `pub extend`: `Show::to_string` on the error types
(`SyntaxError`, `DecodeError`, `LexiconError`, `XrpcError`), and
`@xrpc.Transport::{describe, send}` on `HttpTransport`. The `.mbti` files gain
the matching `to_string` lines; nothing was removed. The generated Lexicon types
keep `equal`/`not_equal`/`to_repr` callable as methods through hidden,
deprecated extends, the way `moonbitlang/core` does, until a breaking release
drops them; use `==` and `debug_inspect` instead.

`moonbitlang/async` 0.21.3 → 0.22.5 and `moonbitlang/x` 0.5.1 → 0.5.5. As
before, neither reaches a consumer of `marianoguerra/atproto`, which still
depends on nothing outside `moonbitlang/core`.

The tree is formatted by the current `moon fmt`, which spells `Int` as `Int32`
in the generated interfaces and defaulted labelled parameters as `x~ : T = d`.
Same types, same signatures; the generator in `ext/tools/gen_lex` emits the new
spelling, so `just gen-check` still agrees with `atproto/lex/`. Unused imports
are gone and test names are qualified.

## 0.1.2

`marianoguerra/atproto` and `marianoguerra/atproto-http`, versioned and released
together, as always.

### Changed

`moonbitlang/async` 0.21.0 → 0.21.3 and `moonbitlang/x` 0.4.49 → 0.5.1. Both are
source-compatible; nothing changed to take them. Neither reaches a consumer of
`marianoguerra/atproto`, which still depends on nothing outside
`moonbitlang/core` and still builds on wasm, wasm-gc, js and native.

The tree is formatted by the current `moon fmt`, which writes a trailing comma
into single-line record literals. Mechanical, and confined to whitespace.

### Fixed

The warnings the current toolchain raises: `Array::new(capacity=)` →
`Array(capacity=)` at three sites in `@data`, seven unused
`moonbitlang/core/test` imports, and an unused `utf8` import in
`@atproto-http/transport`. `just check` is clean under `--deny-warn` again.

No public API moved — every `.mbti` is unchanged. 177 tests pass.

## 0.1.1

### Changed

Came forward to `moonbitlang/async` 0.21.0. `@http` keys headers by
`CaseInsensitiveString` now, and since `@xrpc`'s request and response types are
transport-neutral and cannot name that type, `@atproto-http/transport` is where
the two spellings meet: requests are built in the wire's, responses come back
down to the lowercased plain map the error taxonomy reads `retry-after` and
`content-type` through.

`StringBuilder::new()` → `StringBuilder()` throughout, following the toolchain's
deprecation.

## 0.1.0

First release. `marianoguerra/atproto` and `marianoguerra/atproto-http`, versioned
and released together.

### Added

The identifier syntaxes, as opaque types with validating constructors: `Did`,
`Handle`, `AtIdentifier`, `Nsid`, `RecordKey`, `Tid`, `AtUri`, `Datetime`,
`Language`, `Cid` and `Uri`. Every validator reports the reference
implementation's message verbatim.

The atproto data model as an ADT — `LexValue`, with integers but no floats, and
`Bytes` and `Link` for what JSON can only spell as tagged objects. `BlobRef`
reads both the current and the pre-1.0 encoding and rewrites neither. `Json`
appears in no public signature; `LexValue::parse` and `stringify` are the
boundary.

`DidDocument` and its accessors, including the bidirectional handle check that
turns a document's claim into something worth believing.

The XRPC layer: the `Transport` trait, request building, query encoding, and an
error taxonomy that knows the difference between an expired token, a rate limit
and a failure worth retrying. Nothing in it sleeps.

The Lexicon schema language as data types, with a parser strict enough to refuse
a schema it might misread.

Generated types for every `com.atproto.*` and `app.bsky.*` Lexicon — 253
documents, 540 structs, 99 enums — and 244 methods on `Client`: 197 endpoints
and 47 `_all` pagination companions.

`Client`, with app-password sessions that refresh themselves, bring-your-own
bearer tokens, and `call` for an endpoint this version has never heard of.

`FakeTransport`, published rather than hidden in a test tree, because an app
built on this library needs one.

### Verification

177 tests. The load-bearing ones:

- The protocol's own `interop-test-files/syntax` corpus, embedded rather than
  read from disk so the package keeps its four backends.
- Every one of the 253 vendored Lexicons parses, each document's `id` matches
  its path, and every `ref` and union member resolves.
- Generated types against payloads of the shape a PDS returns: formats become
  types, unions dispatch on `$type`, unknown fields and unknown union members
  survive a round trip.
- The client over a scripted transport, including the refresh-and-retry path and
  its three failure modes.

### Not included

DAG-CBOR, CID computation, CAR files, the firehose, OAuth, and `tools.ozone.*`
and `chat.bsky.*`. A blob is bytes and stays bytes.
