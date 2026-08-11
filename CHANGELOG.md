# Changelog

## 0.1.0 — unreleased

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
