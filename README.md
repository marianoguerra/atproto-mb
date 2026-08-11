# atproto-mb

[![check](https://github.com/marianoguerra/atproto-mb/actions/workflows/ci.yml/badge.svg)](https://github.com/marianoguerra/atproto-mb/actions/workflows/ci.yml)

An [AT Protocol](https://atproto.com) (Bluesky) client for MoonBit.

**The library's own README, with the examples, is
[`atproto/README.mbt.md`](atproto/README.mbt.md).** This file is about the
repository.

```sh
moon add marianoguerra/atproto        # the library
moon add marianoguerra/atproto-http   # and a transport, if you want ours
```

## Three modules

```
atproto/   marianoguerra/atproto        published; no dependencies; wasm, wasm-gc, js, native
http/      marianoguerra/atproto-http   published; native HTTP over moonbitlang/async
ext/       marianoguerra/atproto-ext    not published; the generator, the corpus, the CLIs
```

The split is not cosmetic. In MoonBit the module is the unit of publication
*and* of dependencies, so an import applies to every package in the module. A
single module would make someone who only wants to build and validate records
on wasm-gc resolve an async runtime they will never link.

`atproto/` therefore imports nothing outside `moonbitlang/core`, and everything
that would have cost it that lives elsewhere: the HTTP transport in `http/`, and
the Lexicon code generator and the tests that read fixtures off disk in `ext/`.

`http/` is its own module rather than a package in `ext/` because a transport is
something consumers actually need. Leaving it in an unpublished module — as the
sibling [slack-mb](https://github.com/marianoguerra/slack-mb) originally did —
means every consumer copies the same 70 lines and makes the same three mistakes
in them.

Two published modules means two versions to keep in step: `http/moon.mod` pins
`marianoguerra/atproto` at an exact version, and they are released together.

| Package | What is in it |
| --- | --- |
| `atproto/syntax` | DID, handle, at-identifier, NSID, record key, TID, AT-URI, datetime, language, CID, URI |
| `atproto/data` | `LexValue`, `BlobRef`, the `$link`/`$bytes` codec, and the take-and-remove field helpers |
| `atproto/identity` | `DidDocument` and its accessors — the types, not the resolving |
| `atproto/xrpc` | The `Transport` trait, request building, query encoding, the error taxonomy |
| `atproto/testing` | `FakeTransport` — a scripted transport, published because apps need one |
| `atproto/lexicon` | The Lexicon schema language as data types, and its parser |
| `atproto/lex/com_atproto` | **generated** — 95 files of types for `com.atproto.*` |
| `atproto/lex/app_bsky` | **generated** — 149 files of types for `app.bsky.*` |
| `atproto/client` | `Client`, the session and its refresh, and **244 generated calls** |
| `http/transport` | `@xrpc.Transport` over `moonbitlang/async`, native only |
| `ext/lexicons` | The 253 vendored schema documents, with their provenance |
| `ext/tools/gen_lex` | The generator: 253 Lexicons in, 27,000 lines of MoonBit out |
| `ext/test/generated` | The generated types against real payloads |
| `ext/test/calling` | The client, driven end to end over a scripted transport |
| `ext/test/corpus` | Parses every one of them, and checks every ref resolves |
| `ext/test/sending` | Async tests for the transport seam, which can only live here |

What is left is the demo CLI, a recorded-response corpus, and the optional
extras the plan defers: an in-memory PDS for testing, OAuth, DAG-CBOR and the
firehose.

## Generated code

`atproto/lex/` is generated and must not be hand-edited; change
`ext/tools/gen_lex` and run `just gen`. CI fails when the two disagree.

```sh
just gen         # regenerate atproto/lex/ from ext/lexicons/
just gen-check   # fail if it is stale
just vendor ~/src/bluesky-social/atproto   # refresh the schemas themselves
```

The generator writes 244 type files, 21 call files covering 197 endpoints, and
47 `_all` pagination companions — one wherever the shape is unambiguous: a
cursor in, a cursor out, and exactly one array to collect.

It writes 244 type files — the other nine Lexicons define nothing but
OAuth permission sets, which describe scopes rather than data. Names are derived
mechanically and **collisions are a hard failure**, not a numeric suffix: the
check caught two real ones on its first runs, `EmbedRecordViewRecord` claimed by
both a union and a sibling def, and four different `#view` types all wanting to
be called `View` in `recordWithMedia`'s media union.

## Working on it

```sh
just            # check + test
just ci         # everything CI runs
just check      # moon check --deny-warn, per module
just backends   # the library on wasm, wasm-gc, js and native
just test       # moon test, then moon test --target native
just fmt        # moon fmt && moon info
```

`moon check` does **not** recurse into workspace members, so each module is
checked in its own directory — checking only from the root would silently skip
most of it. `moon test`, on the other hand, covers the whole workspace from
wherever it was invoked.

## Where the behaviour comes from

Almost nothing here is invented. atproto publishes machine-readable schemas and
a conformance corpus, and this library is built against both rather than against
a reading of the prose:

- **`interop-test-files/syntax/`** from `bluesky-social/atproto` — valid and
  invalid strings across nine identifier syntaxes, the same corpus the
  TypeScript, Go and Rust implementations run. All of it is embedded rather than
  read from disk, so `atproto/syntax` keeps its four backends.

  Two of the nine come in two tiers -- `language` and `datetime` each have a
  file of values that pass the loose check and fail the strict one. That gap is
  not a curiosity: the Lexicon `language` format applies the *loose* one, so a
  decoder that used the strict one would reject records other clients wrote.

  Two lines of the corpus cannot be transcribed into a source file: the pairs
  that differ only by trailing whitespace. Those are asserted separately, with a
  comment saying so — the first attempt lost one silently and turned an invalid
  case into a valid one, which the corpus test then caught.
- **The Lexicon documents** — 253 of them for the two namespaces in scope,
  vendored into `ext/lexicons/` with the upstream commit recorded beside them.
  `ext/test/corpus` parses every one, checks each document's `id` matches its
  path, and resolves every `ref` and union member — which is what would catch a
  partial re-vendor, since dropping `com.atproto` leaves a hundred dangling
  refs in `app.bsky`.

  It also asserts the shape of the corpus: 466 defs, 199 endpoints, 18 records,
  25 tokens. Those are the numbers the generator is sized against, so a
  re-vendor that changes them says so rather than surprising the generator.

  Hand-writing this was never on the table. The nearest existing attempt,
  [rsky](https://github.com/blacksky-algorithms/rsky), has four distinct
  wire-format bugs in about 500 lines of `app.bsky` types.
- **`@atproto/syntax`** — every validator here reports the upstream message
  verbatim, and the tests assert those messages, so a rejection can be shown to
  happen for the same reason upstream rejects rather than merely at the same
  time.

## Releasing

Two published modules, released together — `atproto-http` pins `atproto` at an
exact version, so publishing them out of step gives anyone who installs the
transport a resolution failure.

```sh
just ci                                    # everything must be green first
cd atproto && moon package --list          # check the payload
cd atproto && moon publish
cd http    && moon publish                 # after the library is up
```

Bumping a version means three places: `atproto/moon.mod`, `http/moon.mod`, and
the `marianoguerra/atproto@<version>` pin inside `http/moon.mod`. `ext/` is not
published — nothing in it is anyone's API.

## Licence

Apache-2.0. See [LICENSE](LICENSE).
