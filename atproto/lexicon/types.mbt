// The Lexicon type system.
//
// https://atproto.com/specs/lexicon
//
// Fifteen `type` values may appear as a top-level def, and two more -- `ref` and
// `union` -- only inside an object, an array or a payload. `params` and the
// XRPC body are shapes with no `type` tag at all. All of that is modelled here
// as one enum, with the placement rules enforced by the parser rather than the
// type, because a Lexicon that puts a `ref` at the top level is a malformed
// document rather than an unrepresentable value.
//
// Three constraints the grammar imposes that are easy to miss, and that the
// generator depends on:
//
//   - An array's items may NOT be an array or an inline object. Nested
//     structure goes through a `ref`, which is why every generated type has a
//     name to be referred to by.
//   - An object's properties may not be inline objects either, for the same
//     reason -- but they MAY be arrays.
//   - A `params` block is flatter still: primitives, and arrays of primitives.

///|
/// The eleven `format` values a string may declare. Each one corresponds to a
/// type in `@syntax`, which is the whole reason that package exists.
pub(all) enum StringFormat {
  Datetime
  Uri
  AtUri
  Did
  Handle
  AtIdentifier
  Nsid
  Cid
  Language
  Tid
  RecordKey
} derive(Eq, Debug)

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend StringFormat with Eq::{not_equal, equal}

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend StringFormat with Debug::{to_repr}

///|
pub fn StringFormat::of_name(name : String) -> StringFormat? {
  match name {
    "datetime" => Some(Datetime)
    "uri" => Some(Uri)
    "at-uri" => Some(AtUri)
    "did" => Some(Did)
    "handle" => Some(Handle)
    "at-identifier" => Some(AtIdentifier)
    "nsid" => Some(Nsid)
    "cid" => Some(Cid)
    "language" => Some(Language)
    "tid" => Some(Tid)
    "record-key" => Some(RecordKey)
    _ => None
  }
}

///|
pub fn StringFormat::name(self : Self) -> String {
  match self {
    Datetime => "datetime"
    Uri => "uri"
    AtUri => "at-uri"
    Did => "did"
    Handle => "handle"
    AtIdentifier => "at-identifier"
    Nsid => "nsid"
    Cid => "cid"
    Language => "language"
    Tid => "tid"
    RecordKey => "record-key"
  }
}

///|
pub(all) struct LexString {
  format : StringFormat?
  description : String?
  default_ : String?
  /// UTF-8 BYTES, not characters. The distinction is invisible until someone
  /// posts in a language that is not English.
  min_length : Int32?
  max_length : Int32?
  /// Grapheme clusters -- what a person would call a character, and what a
  /// post's 300-character limit is actually counted in.
  min_graphemes : Int32?
  max_graphemes : Int32?
  /// A CLOSED set: a value outside it is invalid.
  enum_ : Array[String]?
  const_ : String?
  /// An OPEN set: documentation, never enforced at runtime. The generator turns
  /// these into an enum with an `Other(String)` case, because a server may send
  /// a value added after this code was generated.
  known_values : Array[String]?
} derive(Eq, Debug)

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend LexString with Eq::{not_equal, equal}

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend LexString with Debug::{to_repr}

///|
pub(all) struct LexInteger {
  description : String?
  default_ : Int64?
  /// Inclusive, both ends.
  minimum : Int64?
  maximum : Int64?
  enum_ : Array[Int64]?
  const_ : Int64?
} derive(Eq, Debug)

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend LexInteger with Eq::{not_equal, equal}

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend LexInteger with Debug::{to_repr}

///|
pub(all) struct LexBoolean {
  description : String?
  default_ : Bool?
  const_ : Bool?
} derive(Eq, Debug)

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend LexBoolean with Eq::{not_equal, equal}

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend LexBoolean with Debug::{to_repr}

///|
pub(all) struct LexBytes {
  description : String?
  min_length : Int32?
  max_length : Int32?
} derive(Eq, Debug)

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend LexBytes with Eq::{not_equal, equal}

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend LexBytes with Debug::{to_repr}

///|
pub(all) struct LexBlob {
  description : String?
  /// MIME types, with `image/*` and `*/*` wildcards allowed.
  accept : Array[String]?
  max_size : Int64?
} derive(Eq, Debug)

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend LexBlob with Eq::{not_equal, equal}

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend LexBlob with Debug::{to_repr}

///|
pub(all) struct LexArray {
  description : String?
  items : LexType
  min_length : Int32?
  max_length : Int32?
} derive(Eq, Debug)

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend LexArray with Eq::{not_equal, equal}

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend LexArray with Debug::{to_repr}

///|
/// Properties are an ORDERED list, not a map. Generated code comes out in
/// document order, which makes the generator's output stable and its diffs
/// reviewable against the schema it came from.
pub(all) struct LexObject {
  description : String?
  required : Array[String]
  /// Fields that may be present AND null -- a third state, distinct from
  /// absent. Rare (three fields in the whole in-scope corpus) and load-bearing
  /// where it appears: a null `swapRecord` on `putRecord` means "must not
  /// already exist".
  nullable : Array[String]
  properties : Array[(String, LexType)]
} derive(Eq, Debug)

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend LexObject with Eq::{not_equal, equal}

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend LexObject with Debug::{to_repr}

///|
/// How a record's key is formed.
pub(all) enum RecordKeyKind {
  /// Any valid record key.
  Any
  /// A TID -- what almost every record uses.
  Tid
  Nsid
  /// A fixed string; `literal:self` for singletons like `actor.profile`.
  Literal(String)
} derive(Eq, Debug)

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend RecordKeyKind with Eq::{not_equal, equal}

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend RecordKeyKind with Debug::{to_repr}

///|
/// The request or response payload of an XRPC method.
pub(all) struct LexPayload {
  /// A MIME type. `application/json` for almost everything; `*/*` for
  /// `uploadBlob` and `getBlob`.
  encoding : String
  description : String?
  /// Absent for a payload that is raw bytes.
  schema : LexType?
} derive(Eq, Debug)

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend LexPayload with Eq::{not_equal, equal}

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend LexPayload with Debug::{to_repr}

///|
/// A named error an endpoint may return, from its Lexicon's `errors` array.
/// These become the constants a caller matches `XrpcError::error_name` against.
pub(all) struct LexError {
  name : String
  description : String?
} derive(Eq, Debug)

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend LexError with Eq::{not_equal, equal}

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend LexError with Debug::{to_repr}

///|
pub(all) struct LexMethod {
  description : String?
  /// Query-string parameters. Present on procedures too, which surprises
  /// people -- a procedure's input is its body, and its parameters are still in
  /// the URL.
  parameters : LexObject?
  input : LexPayload?
  output : LexPayload?
  errors : Array[LexError]
} derive(Eq, Debug)

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend LexMethod with Eq::{not_equal, equal}

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend LexMethod with Debug::{to_repr}

///|
/// Every shape a Lexicon definition can take.
pub(all) enum LexType {
  Boolean(LexBoolean)
  Integer(LexInteger)
  Str(LexString)
  /// A value of any shape -- `record`, `value`, `didDoc`. This is where the
  /// typed layer necessarily stops, and the generator emits `@data.LexValue`.
  Unknown
  Bytes(LexBytes)
  CidLink
  Object(LexObject)
  Array_(LexArray)
  /// `#name` for a local def, `nsid` for another document's `main`,
  /// `nsid#name` for a named def in another document.
  Ref(String)
  /// `closed` defaults to false, and an OPEN union must round-trip a `$type`
  /// this code has never heard of.
  Union(refs~ : Array[String], closed~ : Bool)
  Blob(LexBlob)
  /// A named constant with no value; its NSID is the value.
  Token(description~ : String?)
  Record(key~ : RecordKeyKind, record~ : LexObject, description~ : String?)
  Query(LexMethod)
  Procedure(LexMethod)
  Subscription(
    description~ : String?,
    parameters~ : LexObject?,
    message~ : LexType?,
    errors~ : Array[LexError]
  )
  /// An OAuth permission set. Parsed so a document containing one is readable,
  /// and skipped by the generator -- these describe scopes, not data.
  PermissionSet(@data.LexValue)
} derive(Eq, Debug)

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend LexType with Eq::{not_equal, equal}

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend LexType with Debug::{to_repr}

///|
/// The `type` string this def would be written as, for error messages.
pub fn LexType::kind(self : Self) -> String {
  match self {
    Boolean(_) => "boolean"
    Integer(_) => "integer"
    Str(_) => "string"
    Unknown => "unknown"
    Bytes(_) => "bytes"
    CidLink => "cid-link"
    Object(_) => "object"
    Array_(_) => "array"
    Ref(_) => "ref"
    Union(..) => "union"
    Blob(_) => "blob"
    Token(..) => "token"
    Record(..) => "record"
    Query(_) => "query"
    Procedure(_) => "procedure"
    Subscription(..) => "subscription"
    PermissionSet(_) => "permission-set"
  }
}

///|
/// Whether this def may appear at the top level of a document. A `ref` or a
/// `union` may not; everything else may.
pub fn LexType::is_top_level(self : Self) -> Bool {
  match self {
    Ref(_) | Union(..) => false
    _ => true
  }
}

///|
/// Whether this def must be the document's `main`. The spec says so for
/// records, methods and permission sets, and a document that puts one under
/// another name is malformed.
pub fn LexType::must_be_main(self : Self) -> Bool {
  match self {
    Record(..)
    | Query(_)
    | Procedure(_)
    | Subscription(..)
    | PermissionSet(_) => true
    _ => false
  }
}
