// A transport that answers from a list instead of a socket.
//
// Ported from `slack/testing`, including the decision that matters most:
// running out of scripted responses ABORTS rather than returning an error.
// Reporting it as an HTTP failure would send the code under test down its error
// path and hide the actual mistake, which is that the test did not script
// enough responses.
//
// This is for tests about ONE call, where the response IS the fixture -- a 500,
// a malformed body, a specific `error` name. For tests about a sequence, where
// the second call has to see what the first one did, an in-memory PDS is the
// right tool; that is a later package.

///|
pub struct FakeTransport {
  responses : Array[@xrpc.HttpResponse]
  /// Every request that was sent, so a test can assert on what went OUT --
  /// which is usually the more interesting half.
  sent : Array[@xrpc.HttpRequest]
  mut index : Int32
  description : String
}

///|
pub fn FakeTransport::new(
  responses : Array[@xrpc.HttpResponse],
  description~ : String = "fake transport",
) -> FakeTransport {
  { responses, sent: [], index: 0, description, }
}

///|
/// Each body as a 200 with `application/json`, which is the common case.
pub fn FakeTransport::ok(bodies : Array[String]) -> FakeTransport {
  FakeTransport::new(bodies.map(body => json_response(body)))
}

///|
/// A single 200 with an empty body -- what `deleteSession` and friends return.
pub fn FakeTransport::empty() -> FakeTransport {
  FakeTransport::new([response(200, "")])
}

///|
pub fn json_response(
  body : String,
  status~ : Int32 = 200,
  headers~ : Array[(String, String)] = [],
) -> @xrpc.HttpResponse {
  let all : Array[(String, String)] = [("content-type", "application/json")]
  for header in headers {
    all.push(header)
  }
  response(status, body, headers=all)
}

///|
/// Header names are lower-cased here, because that is what the `Transport`
/// contract requires of a real implementation and a fake that did not would let
/// a bug through.
pub fn response(
  status : Int32,
  body : String,
  headers~ : Array[(String, String)] = [],
) -> @xrpc.HttpResponse {
  let map : Map[String, String] = Map([])
  for header in headers {
    map[header.0.to_lower()] = header.1
  }
  { status, headers: map, body: @utf8.encode(body), }
}

///|
/// The XRPC error envelope, which is the shape every failure has.
pub fn error_response(
  status : Int32,
  error : String,
  message? : String,
) -> @xrpc.HttpResponse {
  let body = match message {
    Some(text) => "{\"error\":\"\{error}\",\"message\":\"\{text}\"}"
    None => "{\"error\":\"\{error}\"}"
  }
  json_response(body, status~)
}

///|
pub fn rate_limited(retry_after_seconds : Int32) -> @xrpc.HttpResponse {
  json_response("{\"error\":\"RateLimitExceeded\"}", status=429, headers=[
    ("retry-after", retry_after_seconds.to_string()),
  ])
}

///|
pub fn FakeTransport::sent_count(self : Self) -> Int32 {
  self.sent.length()
}

///|
/// Aborts out of range: a test asking for a request that was never sent has a
/// bug, and an option would let it pass quietly.
pub fn FakeTransport::request(self : Self, n : Int32) -> @xrpc.HttpRequest {
  if n < 0 || n >= self.sent.length() {
    abort(
      "FakeTransport: asked for request \{n}, but only \{self.sent.length()} were sent",
    )
  }
  self.sent[n]
}

///|
pub fn FakeTransport::last_request(self : Self) -> @xrpc.HttpRequest? {
  if self.sent.length() == 0 {
    None
  } else {
    Some(self.sent[self.sent.length() - 1])
  }
}

///|
/// The NSID of the nth request, from its path. What a test usually wants to
/// assert first, and tedious to pick out of a URL by hand.
pub fn FakeTransport::nsid_of(self : Self, n : Int32) -> String {
  let url = self.request(n).url
  let without_query = match url.split_once("?") {
    Some((head, _)) => head.to_owned()
    None => url
  }
  match without_query.rev_find("/xrpc/") {
    Some(at) => without_query[at + 6:].to_owned()
    None => without_query
  }
}

///|
/// The query string of the nth request, or `""`.
pub fn FakeTransport::query_of(self : Self, n : Int32) -> String {
  match self.request(n).url.split_once("?") {
    Some((_, query)) => query.to_owned()
    None => ""
  }
}

///|
pub fn FakeTransport::body_of(self : Self, n : Int32) -> String {
  self.request(n).body_text()
}

///|
pub fn FakeTransport::header_of(
  self : Self,
  n : Int32,
  name : String,
) -> String? {
  self.request(n).headers.get(name)
}

///|
pub impl @xrpc.Transport for FakeTransport with fn send(self, request) {
  self.sent.push(request)
  if self.index >= self.responses.length() {
    abort(
      "FakeTransport: ran out of scripted responses at request \{self.index + 1} (\{request.url})",
    )
  }
  let response = self.responses[self.index]
  self.index = self.index + 1
  response
}

///|
pub extend FakeTransport with @xrpc.Transport::{describe, send}

///|
pub impl @xrpc.Transport for FakeTransport with fn describe(self) {
  self.description
}
