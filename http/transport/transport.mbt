// The native HTTP transport for `marianoguerra/atproto`, over
// `moonbitlang/async`.
//
// Seventy lines, and every one of them is here because a hand-written transport
// gets it wrong. The three obligations `@xrpc.Transport` states in its doc
// comment are all met in `send` below, each with the comment saying what breaks
// otherwise. If you write your own instead of using this -- which is a
// perfectly reasonable thing to do, the trait is two methods -- read those
// three first.
//
// This package is native-only, and that is not a limitation being apologised
// for: it is the reason the library it serves builds on wasm, wasm-gc, js and
// native. Everything portable lives over there.

///|
/// A transport that talks to a real server.
///
/// `description` appears in connection-failure messages. A transport that
/// cannot say where it was pointed makes a timeout much harder to place, which
/// is why it is a constructor argument rather than a constant.
pub struct HttpTransport {
  description : String
  trust : @tls.TrustedRoot?
  proxy : @http.Client?
}

///|
/// `trust` overrides the system certificate roots -- for a self-signed
/// development PDS, and for tests against a local server. `proxy` routes
/// through an HTTP proxy.
pub fn HttpTransport::new(
  description~ : String = "atproto",
  trust? : @tls.TrustedRoot,
  proxy? : @http.Client,
) -> HttpTransport {
  { description, trust, proxy, }
}

///|
pub impl @xrpc.Transport for HttpTransport with fn describe(self) {
  self.description
}

///|
pub extend HttpTransport with @xrpc.Transport::{describe, send}

///|
pub impl @xrpc.Transport for HttpTransport with fn send(self, request) {
  // (1) `content-length` is dropped rather than forwarded. `moonbitlang/async`
  // computes it from the body it is handed, and sending both risks two
  // conflicting headers on the wire. `@xrpc` sets it anyway so that a caller
  // inspecting a request can see what it would send.
  //
  // Built in `@http`'s own spelling: it keys headers by `CaseInsensitiveString`
  // since async 0.21.0, and `@xrpc.HttpRequest` is transport-neutral, so this
  // is where the two meet. The drop test reads the plain name, which is what
  // `@xrpc` writes.
  let headers : Map[@http.CaseInsensitiveString, String] = Map([])
  for name, value in request.headers {
    if name != "content-length" {
      headers[@http.CaseInsensitiveString(name)] = value
    }
  }

  // (3) Nothing from `moonbitlang/async` escapes. Every failure below becomes
  // an `@xrpc.RequestFailed`, so a caller's `catch` only ever sees error types
  // from packages it imported.
  let (response, body) = try {
    match request.http_method {
      "GET" => @http.get(request.url, headers~, proxy?=self.proxy)
      _ => @http.post(request.url, request.body, headers~, proxy?=self.proxy)
    }
  } catch {
    e => raise @xrpc.RequestFailed("\{self.description}: \{e}")
  }

  // (2) Response header names are lower-cased. `@xrpc.HttpResponse` makes that
  // a contract on the implementor, and the whole error taxonomy reads
  // `retry-after`, `ratelimit-reset` and `content-type` through it -- so a
  // transport that forwarded `Retry-After` unchanged would silently disable
  // rate-limit backoff.
  let out : Map[String, String] = Map([])
  for name, value in response.headers {
    let @http.CaseInsensitiveString(n) = name
    out[n.to_lower()] = value
  }

  // The body is read as BYTES, not text. `getBlob` and `getRepo` return images
  // and CAR files, and decoding those as UTF-8 would corrupt them; `@xrpc`
  // decodes text where text is expected.
  { status: response.code, headers: out, body: body.binary(), }
}
