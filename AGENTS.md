# Project Agents.md Guide

This is a [MoonBit](https://docs.moonbitlang.com) project.

You can browse and install extra skills here:
<https://github.com/moonbitlang/skills>

## Project Structure

- MoonBit packages are organized per directory; each directory contains a
  `moon.pkg` file listing its dependencies. Each package has its files and
  blackbox test files (ending in `_test.mbt`) and whitebox test files (ending in
  `_wbtest.mbt`).

- In the toplevel directory, there is a `moon.mod` file listing module
  metadata.

## Rules specific to this repository

1. **`atproto/` must not gain a dependency.** Not `moonbitlang/async`, not
   `moonbitlang/x`, nothing outside `moonbitlang/core`. It is what lets the
   library build on wasm, wasm-gc, js and native, and `just backends` is the
   gate. Anything needing a socket, a filesystem or a clock goes in `http/` or
   `ext/`, or behind an argument the caller supplies (`now : Int64`,
   `&Transport`).

2. **The caller never handles a `Json`.** No public signature in `atproto/`
   mentions it. Lexicon `unknown` fields are `@data.LexValue`, the atproto data
   model as an ADT. `Json` is confined to `atproto/internal/`.

3. **Identifiers are types, not strings.** `Did`, `Handle`, `Nsid`, `AtUri`,
   `Cid`, `Tid`, `RecordKey`, `Datetime`. A generated field whose Lexicon
   declares `format` gets the matching type; a `String` there is a bug.

4. **Every behavioural rule cites its source.** Validators carry the upstream
   message verbatim and the tests assert it, so a rejection can be shown to
   happen for the same reason the reference implementation rejects, not merely
   at the same time. The interop corpus is embedded, not paraphrased.

5. **The Lexicon types are generated.** Do not hand-edit anything under
   `atproto/lex/`; change the generator in `ext/tools/gen_lex` and rerun
   `just gen`. CI fails when the two disagree.

6. **Absent is not null.** A `None` field is omitted on encode, never emitted as
   `null`, because an extra key changes a record's DAG-CBOR bytes and therefore
   its CID. Lexicon `nullable` is a third state and gets `Nullable[T]`.

7. **Unknown data round-trips.** Every generated struct carries
   `extra : Map[String, LexValue]`, and every open union an `Unknown` variant
   that re-encodes verbatim. Parsing is total; strictness is a separate
   `validate()` walk.

8. **Async tests live in `ext/`.** An `async test` needs `moonbitlang/async`
   imported, which rule 1 forbids in `atproto/`.

9. **A package's own name is in scope as an alias**, so a test package named
   `client` would shadow `@client`. Name test packages for what they test, not
   after the package under test.

## Coding convention

- MoonBit code is organized in block style, each block is separated by `///|`,
  the order of each block is irrelevant. In some refactorings, you can process
  block by block independently.

- Try to keep deprecated blocks in file called `deprecated.mbt` in each
  directory.

## Tooling

- `moon fmt` is used to format your code properly.

- `moon ide` provides project navigation helpers like `peek-def`, `outline`, and
  `find-references`. See $moonbit-agent-guide for details.

- `moon info` is used to update the generated interface of the package, each
  package has a generated interface file `.mbti`, it is a brief formal
  description of the package. If nothing in `.mbti` changes, this means your
  change does not bring the visible changes to the external package users, it is
  typically a safe refactoring.

- In the last step, run `moon info && moon fmt` to update the interface and
  format the code. Check the diffs of `.mbti` file to see if the changes are
  expected.

- Run `moon test` to check tests pass. MoonBit supports snapshot testing; when
  changes affect outputs, run `moon test --update` to refresh snapshots.

- Prefer `assert_eq` or `assert_true(pattern is Pattern(...))` for results that
  are stable or very unlikely to change. For snapshot tests that record
  structured debugging output, derive `Debug` and use `debug_inspect`, rather
  than deriving `Show` for debugging. For solid, well-defined results (e.g.
  scientific computations), prefer assertion tests. You can use
  `moon coverage analyze > uncovered.log` to see which parts of your code are
  not covered by tests.
