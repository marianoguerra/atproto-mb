// The session, and how a client proves who it is.
//
// atproto's app-password auth is two JWTs: a short-lived access token on every
// request, and a long-lived refresh token used for exactly one call. The
// interesting part is not obtaining them but knowing when the first has
// expired, and that is where implementations go wrong -- see
// `@xrpc.XrpcError::is_expired_token`.

///|
/// What a server says about an account that is not simply active.
pub(all) enum AccountStatus {
  Takendown
  Suspended
  Deactivated
  /// Anything the protocol adds later. `knownValues` is never enforced, so a
  /// status this code has not heard of must not fail the login.
  Other(String)
} derive(Eq, Debug)

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend AccountStatus with Eq::{not_equal, equal}

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend AccountStatus with Debug::{to_repr}

///|
pub fn AccountStatus::of_string(text : String) -> AccountStatus {
  match text {
    "takendown" => Takendown
    "suspended" => Suspended
    "deactivated" => Deactivated
    other => Other(other)
  }
}

///|
pub fn AccountStatus::to_string(self : Self) -> String {
  match self {
    Takendown => "takendown"
    Suspended => "suspended"
    Deactivated => "deactivated"
    Other(text) => text
  }
}

///|
/// An authenticated session.
///
/// Worth persisting: `resume` takes one of these back, and the refresh token
/// outlives the process. Worth persisting CAREFULLY: both JWTs are credentials.
pub(all) struct Session {
  did : @syntax.Did
  handle : @syntax.Handle
  access_jwt : String
  refresh_jwt : String
  email : String?
  email_confirmed : Bool?
  /// False when the account is takendown, suspended or deactivated. A session
  /// can be issued for an inactive account, and most calls will then fail.
  active : Bool?
  status : AccountStatus?
  /// The account's DID document, when the server sent one. This is what says
  /// where the account's PDS is, and so where requests should go.
  did_doc : @identity.DidDocument?
  /// The host this session was created against, and the fallback for routing
  /// when the DID document is absent or does not name a PDS.
  service : String
} derive(Eq, Debug)

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend Session with Eq::{not_equal, equal}

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend Session with Debug::{to_repr}

///|
/// Where this session's requests belong: the PDS from the DID document, or the
/// host it logged in to.
///
/// The distinction matters as soon as an account is not on the server it
/// authenticated against, which is the normal case for anything but
/// `bsky.social` -- entryway issues the session and the account lives
/// elsewhere.
pub fn Session::endpoint(self : Self) -> String {
  match self.did_doc {
    Some(doc) =>
      match doc.pds_endpoint() {
        Some(pds) => pds
        None => self.service
      }
    None => self.service
  }
}

///|
/// Decodes the body `createSession`, `refreshSession` and `getSession` all
/// share -- except that `getSession` sends no tokens, which is why they are
/// optional here and filled in by the caller.
fn session_of_lex(
  value : @data.LexValue,
  service : String,
  fallback_access : String,
  fallback_refresh : String,
) -> Session raise @data.DecodeError {
  let rest = @data.object_fields(value)
  let did = @data.require_format(rest, "did", @syntax.Did::parse)
  let handle = @data.require_format(rest, "handle", @syntax.Handle::parse)
  let access_jwt = @data.take_string(rest, "accessJwt").unwrap_or(
    fallback_access,
  )
  let refresh_jwt = @data.take_string(rest, "refreshJwt").unwrap_or(
    fallback_refresh,
  )
  // A malformed `didDoc` is dropped rather than fatal. It is an optimisation --
  // it saves a resolution -- and losing a login over it would be the wrong
  // trade.
  let did_doc = match rest.get("didDoc") {
    Some(doc_value) => {
      rest.remove("didDoc") |> ignore
      Some(@identity.DidDocument::from_lex(doc_value)) catch {
        _ => None
      }
    }
    None => None
  }
  {
    did,
    handle,
    access_jwt,
    refresh_jwt,
    email: @data.take_string(rest, "email"),
    email_confirmed: @data.take_bool(rest, "emailConfirmed"),
    active: @data.take_bool(rest, "active"),
    status: @data.take_string(rest, "status").map(AccountStatus::of_string),
    did_doc,
    service,
  }
}
