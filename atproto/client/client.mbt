// The client.
//
// Holds a transport, a service URL and whatever credential it has, and turns
// "call this NSID with these arguments" into a decoded response. Everything it
// does that is not a transport call is already tested elsewhere, without a
// socket, on four backends -- what is left here is composition, the session
// lifecycle, and the one piece of real behaviour: refresh-and-retry.
//
// What it deliberately does NOT do, following `@slack.client`: throttle, sleep
// or retry on its own. All three need a clock, a clock needs a runtime, and
// depending on one would make this package native-only. `@xrpc.XrpcError`
// computes what to wait; the caller waits it.

///|
/// How the client authenticates.
pub(all) enum AuthMode {
  /// No credential. Plenty of `app.bsky` reads work this way against
  /// `public.api.bsky.app`.
  Anonymous
  /// A token the caller obtained elsewhere -- a service token, or a session
  /// managed by something other than this library. Never refreshed, because
  /// this library has nothing to refresh it with.
  Bearer(String)
  /// An app-password session, refreshed automatically when it expires.
  Password(Session)
} derive(Eq, Debug)

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend AuthMode with Eq::{not_equal, equal}

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend AuthMode with Debug::{to_repr}

///|
pub struct Client {
  transport : &@xrpc.Transport
  /// Where requests go when there is no session to say otherwise.
  service : String
  mut auth : AuthMode
  /// Called whenever the session changes -- after a login, and after every
  /// refresh. This is the hook for persisting it; a caller that ignores it will
  /// silently re-login on every start.
  on_session : ((Session) -> Unit)?
  extra_headers : Map[String, String]
  /// Guards against a refresh triggering a refresh. The retry path calls
  /// `refreshSession`, which is itself a call -- without this, a 401 from the
  /// refresh endpoint would recurse.
  mut refreshing : Bool
}

///|
pub fn Client::new(
  transport : &@xrpc.Transport,
  service~ : String = "https://bsky.social",
  auth~ : AuthMode = Anonymous,
  on_session? : (Session) -> Unit,
  extra_headers~ : Map[String, String] = Map([]),
) -> Client {
  { transport, service, auth, on_session, extra_headers, refreshing: false, }
}

///|
/// The current session, if this client has one.
pub fn Client::session(self : Self) -> Session? {
  match self.auth {
    Password(session) => Some(session)
    _ => None
  }
}

///|
/// The authenticated account's DID, or `None` when there is no session.
pub fn Client::did(self : Self) -> @syntax.Did? {
  self.session().map(s => s.did)
}

///|
/// Where the next request will go: the session's PDS if it has one, else the
/// configured service.
pub fn Client::endpoint(self : Self) -> String {
  match self.session() {
    Some(session) => session.endpoint()
    None => self.service
  }
}

///|
fn Client::credential(self : Self) -> @xrpc.Credential {
  match self.auth {
    Anonymous => Anonymous
    Bearer(token) => Bearer(token)
    Password(session) => Bearer(session.access_jwt)
  }
}

///|
fn Client::adopt(self : Self, session : Session) -> Unit {
  self.auth = Password(session)
  if self.on_session is Some(hook) {
    hook(session)
  }
}

///|
/// One call, decoded into the data model.
///
/// The generated methods are all this with their arguments spelled out; it is
/// public because the corpus moves faster than any generated client, and a
/// caller who needs an endpoint this version has never heard of should not be
/// blocked on regenerating.
pub async fn Client::call(
  self : Self,
  nsid : @syntax.Nsid,
  kind : @xrpc.Method,
  params~ : @xrpc.Params = @xrpc.Params::new(),
  body~ : @xrpc.Body = Empty,
) -> @data.LexValue raise @xrpc.XrpcError {
  @xrpc.interpret(self.send(nsid, kind, params, body, "application/json"))
}

///|
/// A call whose response is not JSON: `getBlob`, `getRepo`, the video
/// endpoints. The bytes are the caller's to interpret.
pub async fn Client::call_bytes(
  self : Self,
  nsid : @syntax.Nsid,
  kind : @xrpc.Method,
  params~ : @xrpc.Params = @xrpc.Params::new(),
  body~ : @xrpc.Body = Empty,
  accept~ : String = "*/*",
) -> Bytes raise @xrpc.XrpcError {
  @xrpc.interpret_bytes(self.send(nsid, kind, params, body, accept))
}

///|
/// Sends, and retries ONCE against a refreshed session if the access token had
/// expired.
///
/// The retry condition is `@xrpc.XrpcError::is_expired_token`, which is HTTP
/// 401 or a 400 whose error name is `ExpiredToken` -- not the status alone. A
/// client that checked only the status would log the user out of a perfectly
/// good session every time a PDS chose the 400 spelling.
async fn Client::send(
  self : Self,
  nsid : @syntax.Nsid,
  kind : @xrpc.Method,
  params : @xrpc.Params,
  body : @xrpc.Body,
  accept : String,
) -> @xrpc.HttpResponse raise @xrpc.XrpcError {
  let response = self.send_once(nsid, kind, params, body, accept)
  // Only a password session can be refreshed: a bring-your-own token is the
  // caller's to renew, and this library has nothing to renew it with.
  guard self.auth is Password(_) && !self.refreshing else { return response }
  let failure = try {
    @xrpc.interpret(response) |> ignore
    None
  } catch {
    e => Some(e)
  }
  guard failure is Some(e) && e.is_expired_token() else { return response }
  // A refresh that itself fails leaves the original response to be reported.
  // Reporting the refresh failure instead would replace "your token expired"
  // with something about a different call.
  let refreshed = try {
    self.refresh() |> ignore
    true
  } catch {
    _ => false
  }
  if refreshed {
    self.send_once(nsid, kind, params, body, accept)
  } else {
    response
  }
}

///|
async fn Client::send_once(
  self : Self,
  nsid : @syntax.Nsid,
  kind : @xrpc.Method,
  params : @xrpc.Params,
  body : @xrpc.Body,
  accept : String,
) -> @xrpc.HttpResponse raise @xrpc.XrpcError {
  let request = @xrpc.build_request(
    self.endpoint(),
    nsid,
    kind,
    params~,
    body~,
    credential=self.credential(),
    accept~,
    extra_headers=self.extra_headers,
  )
  self.transport.send(request) catch {
    // Nothing from the transport's own libraries escapes into a caller's
    // `catch`; a transport that raised its own type would break that, so this
    // is the backstop for one that does.
    e => raise @xrpc.RequestFailed("\{self.transport.describe()}: \{e}")
  }
}

///|
/// Signs in with an app password.
///
/// Use an APP PASSWORD, not the account password. Bluesky issues them
/// separately, they can be revoked one at a time, and they cannot change the
/// account's own password or email.
pub async fn Client::login(
  self : Self,
  identifier~ : String,
  password~ : String,
  auth_factor_token? : String,
) -> Session raise @xrpc.XrpcError {
  let input : Map[String, @data.LexValue] = Map([])
  input["identifier"] = Str(identifier)
  input["password"] = Str(password)
  @data.put_string(input, "authFactorToken", auth_factor_token)
  // Anonymously and against the configured service: there is no session yet,
  // and its endpoint is what this call is for finding out.
  let response = self.send_once(
    @syntax.Nsid::unchecked("com.atproto.server.createSession"),
    Procedure,
    @xrpc.Params::new(),
    Json(Obj(input)),
    "application/json",
  )
  let value = @xrpc.interpret(response)
  let session = decode_session(value, self.service, "", "")
  self.adopt(session)
  session
}

///|
/// Picks a persisted session back up.
///
/// Spelled `resume_session` because `resume` is a reserved word.
///
/// Refreshes immediately rather than trusting the stored access token, which
/// has almost certainly expired -- a stored session is by definition old. The
/// refresh also re-reads the DID document, so routing is right before the first
/// real call rather than after its first failure.
pub async fn Client::resume_session(
  self : Self,
  session : Session,
) -> Session raise @xrpc.XrpcError {
  self.auth = Password(session)
  self.refresh()
}

///|
/// Exchanges the refresh token for a new pair.
///
/// The refresh token goes in the `Authorization` header for this ONE call --
/// the only place it is ever sent. A server error here is terminal: the session
/// is dropped, because `AccountTakedown`, `InvalidToken` and `ExpiredToken` all
/// mean it will not work again.
pub async fn Client::refresh(self : Self) -> Session raise @xrpc.XrpcError {
  guard self.auth is Password(session) else {
    raise @xrpc.RequestFailed("refresh: no session to refresh")
  }
  self.refreshing = true
  let request = @xrpc.build_request(
    session.endpoint(),
    @syntax.Nsid::unchecked("com.atproto.server.refreshSession"),
    Procedure,
    credential=Bearer(session.refresh_jwt),
    accept="application/json",
    extra_headers=self.extra_headers,
  )
  let response = self.transport.send(request) catch {
    e => {
      self.refreshing = false
      raise @xrpc.RequestFailed("\{self.transport.describe()}: \{e}")
    }
  }
  self.refreshing = false
  let value = @xrpc.interpret(response) catch {
    e => {
      // A refusal from the refresh endpoint means this session is dead --
      // keeping it would mean retrying with a credential the server has already
      // rejected. A network failure is different: the session may be fine.
      if e.status() is Some(_) {
        self.auth = Anonymous
      }
      raise e
    }
  }
  // Historically `refreshSession` did not echo every field, so what it omits is
  // carried over from the session being replaced rather than lost.
  let refreshed = decode_session(
    value,
    session.service,
    session.access_jwt,
    session.refresh_jwt,
  )
  let merged = {
    ..refreshed,
    email: match refreshed.email {
      Some(_) => refreshed.email
      None => session.email
    },
    email_confirmed: match refreshed.email_confirmed {
      Some(_) => refreshed.email_confirmed
      None => session.email_confirmed
    },
    did_doc: match refreshed.did_doc {
      Some(_) => refreshed.did_doc
      None => session.did_doc
    },
  }
  self.adopt(merged)
  merged
}

///|
/// Ends the session server-side, and forgets it locally whatever the server
/// says.
///
/// Local state is cleared even on failure: a caller who asked to log out has
/// logged out, and leaving a live credential in memory because the network was
/// down is the wrong answer to that.
pub async fn Client::logout(self : Self) -> Unit raise @xrpc.XrpcError {
  guard self.auth is Password(session) else {
    self.auth = Anonymous
    return
  }
  let request = @xrpc.build_request(
    session.endpoint(),
    @syntax.Nsid::unchecked("com.atproto.server.deleteSession"),
    Procedure,
    credential=Bearer(session.refresh_jwt),
    accept="application/json",
    extra_headers=self.extra_headers,
  )
  let outcome = try {
    @xrpc.interpret(self.transport.send(request)) |> ignore
    None
  } catch {
    e => Some(@xrpc.to_xrpc_error(e))
  }
  self.auth = Anonymous
  if outcome is Some(e) {
    raise e
  }
}

///|
fn decode_session(
  value : @data.LexValue,
  service : String,
  fallback_access : String,
  fallback_refresh : String,
) -> Session raise @xrpc.XrpcError {
  session_of_lex(value, service, fallback_access, fallback_refresh) catch {
    e => raise @xrpc.Decode(e)
  }
}

///|
/// Decodes a response body into a generated output type, turning a decode
/// failure into the XRPC error taxonomy.
///
/// Every generated call ends with this, which is why it is here rather than
/// repeated 199 times.
pub fn[T] decode_output(
  value : @data.LexValue,
  parse : (@data.LexValue, String) -> T raise @data.DecodeError,
) -> T raise @xrpc.XrpcError {
  parse(value, "") catch {
    e => raise @xrpc.Decode(e)
  }
}
