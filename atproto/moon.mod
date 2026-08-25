// No `import` block, and that is the point: this module depends on nothing but
// moonbitlang/core, so it checks on wasm, wasm-gc, js and native. Anything that
// needs a socket, a filesystem or an async runtime lives in a sibling module --
// `../http` for the native transport, `../ext` for the code generator and the
// tests that read fixtures off disk. See ../moon.work.
//
// The atproto side of this is not incidental. A Lexicon record is a data
// structure, and validating one -- an NSID, an AT-URI, a datetime, a
// grapheme count -- involves no IO at all. Keeping that portable means a
// browser or a wasm host can build and check records without linking a runtime
// it will never call.

name = "marianoguerra/atproto"

version = "0.1.1"

readme = "README.mbt.md"

repository = "https://github.com/marianoguerra/atproto-mb"

license = "Apache-2.0"

keywords = [ "atproto", "bluesky", "xrpc", "lexicon", "client", "did" ]

preferred_target = "wasm"

description = "AT Protocol (Bluesky) client: typed Lexicon records and responses, the atproto data model, XRPC, app-password sessions, and validators for DID, handle, NSID, AT-URI, TID and record keys. No dependencies; runs on every backend."
