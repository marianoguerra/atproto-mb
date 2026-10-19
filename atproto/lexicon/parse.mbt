// Reading a Lexicon document.
//
// Strict, unlike everything else in this library that reads JSON. A record
// arriving from a server is data and gets the benefit of the doubt; a Lexicon
// is a schema, and one this code misreads produces wrong types for every record
// that uses it. So an unknown `type`, a `ref` at the top level, a `required`
// naming a property that does not exist -- all of them stop the parse rather
// than being skipped.
//
// The one deliberate exception is `permission-set`, which is kept as an opaque
// value. Those describe OAuth scopes rather than data, the generator has
// nothing to do with them, and refusing to read a document that contains one
// would make nine of the in-scope Lexicons unreadable for no gain.

///|
pub(all) suberror LexiconError {
  LexiconError(path~ : String, reason~ : String)
} derive(Eq, Debug)

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend LexiconError with Eq::{not_equal, equal}

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend LexiconError with Debug::{to_repr}

///|
pub fn LexiconError::path(self : Self) -> String {
  match self {
    LexiconError(path~, ..) => path
  }
}

///|
pub fn LexiconError::reason(self : Self) -> String {
  match self {
    LexiconError(reason~, ..) => reason
  }
}

///|
pub fn LexiconError::describe_error(self : Self) -> String {
  match self {
    LexiconError(path~, reason~) =>
      if path == "" {
        reason
      } else {
        "\{path}: \{reason}"
      }
  }
}

///|
pub impl Show for LexiconError with fn output(self, logger) {
  logger.write_string(self.describe_error())
}

///|
pub extend LexiconError with Show::{to_string}

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend LexiconError with Show::{output}

///|
/// One Lexicon document.
pub(all) struct LexiconDoc {
  id : @syntax.Nsid
  revision : Int64?
  description : String?
  /// Ordered, so generated output follows the document.
  defs : Array[(String, LexType)]
} derive(Eq, Debug)

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend LexiconDoc with Eq::{not_equal, equal}

///|
#deprecated(skip_current_package=true)
#doc(hidden)
pub extend LexiconDoc with Debug::{to_repr}

///|
/// The `main` def, which is where a record or a method must live.
pub fn LexiconDoc::main(self : Self) -> LexType? {
  self.def_named("main")
}

///|
pub fn LexiconDoc::def_named(self : Self, name : String) -> LexType? {
  for entry in self.defs {
    if entry.0 == name {
      return Some(entry.1)
    }
  }
  None
}

///|
pub fn parse_document(text : String) -> LexiconDoc raise LexiconError {
  let value = @data.LexValue::parse(text) catch {
    e => raise LexiconError(path="", reason=e.describe_error())
  }
  document_of_lex(value)
}

///|
pub fn document_of_lex(value : @data.LexValue) -> LexiconDoc raise LexiconError {
  let fields = obj(value, "")
  // The version is `1` and has been since the format was published. A document
  // claiming anything else is one this parser has no basis for reading.
  match fields.get("lexicon") {
    Some(Int(1L)) => ()
    Some(other) =>
      raise LexiconError(
        path="lexicon",
        reason="unsupported lexicon version: \{other.stringify()}",
      )
    None => raise LexiconError(path="lexicon", reason="missing")
  }
  let id_text = require_str(fields, "id", "")
  let id = @syntax.Nsid::parse(id_text) catch {
    e => raise LexiconError(path="id", reason=e.reason())
  }
  let revision = match fields.get("revision") {
    Some(Int(n)) => Some(n)
    _ => None
  }
  let defs = []
  guard fields.get("defs") is Some(Obj(def_map)) else {
    raise LexiconError(path="defs", reason="missing or not an object")
  }
  for name, def_value in def_map {
    let path = "defs.\{name}"
    let parsed = type_of_lex(def_value, path, top_level=true)
    if !parsed.is_top_level() {
      raise LexiconError(
        path~,
        reason="\{parsed.kind()} is only valid inside an object, array or payload",
      )
    }
    if parsed.must_be_main() && name != "main" {
      raise LexiconError(
        path~,
        reason="\{parsed.kind()} must be the main definition",
      )
    }
    defs.push((name, parsed))
  }
  { id, revision, description: opt_str(fields, "description"), defs, }
}

///|
fn type_of_lex(
  value : @data.LexValue,
  path : String,
  top_level~ : Bool = false,
) -> LexType raise LexiconError {
  let fields = obj(value, path)
  let kind = require_str(fields, "type", path)
  let description = opt_str(fields, "description")
  match kind {
    "boolean" =>
      Boolean({
        description,
        default_: opt_bool(fields, "default"),
        const_: opt_bool(fields, "const"),
      })
    "integer" =>
      Integer({
        description,
        default_: opt_int(fields, "default"),
        minimum: opt_int(fields, "minimum"),
        maximum: opt_int(fields, "maximum"),
        enum_: opt_int_array(fields, "enum", path),
        const_: opt_int(fields, "const"),
      })
    "string" => Str(string_of(fields, path, description))
    "unknown" => Unknown
    "bytes" =>
      Bytes({
        description,
        min_length: opt_small(fields, "minLength"),
        max_length: opt_small(fields, "maxLength"),
      })
    "cid-link" => CidLink
    "object" => Object(object_of(fields, path))
    "array" => Array_(array_of(fields, path))
    "ref" => Ref(require_str(fields, "ref", path))
    "union" =>
      Union(
        refs=opt_str_array(fields, "refs", path).unwrap_or([]),
        // Absent means open, and an open union must round-trip a `$type` this
        // code has never seen.
        closed=opt_bool(fields, "closed").unwrap_or(false),
      )
    "blob" =>
      Blob({
        description,
        accept: opt_str_array(fields, "accept", path),
        max_size: opt_int(fields, "maxSize"),
      })
    "token" => Token(description~)
    "record" =>
      Record(
        key=record_key_of(opt_str(fields, "key").unwrap_or("any"), path),
        record=match fields.get("record") {
          Some(inner) =>
            object_of(obj(inner, "\{path}.record"), "\{path}.record")
          None => raise LexiconError(path~, reason="record is missing `record`")
        },
        description~,
      )
    "query" => Query(method_of(fields, path, input_allowed=false))
    "procedure" => Procedure(method_of(fields, path, input_allowed=true))
    "subscription" =>
      Subscription(
        description~,
        parameters=opt_params(fields, path),
        message=match fields.get("message") {
          Some(m) => {
            let inner = obj(m, "\{path}.message")
            match inner.get("schema") {
              Some(schema) =>
                Some(type_of_lex(schema, "\{path}.message.schema"))
              None => None
            }
          }
          None => None
        },
        errors=errors_of(fields, path),
      )
    "permission-set" =>
      if top_level {
        PermissionSet(value)
      } else {
        raise LexiconError(
          path~,
          reason="permission-set must be a top-level def",
        )
      }
    other => raise LexiconError(path~, reason="unknown lexicon type: \{other}")
  }
}

///|
fn string_of(
  fields : Map[String, @data.LexValue],
  path : String,
  description : String?,
) -> LexString raise LexiconError {
  let format = match opt_str(fields, "format") {
    Some(name) =>
      match StringFormat::of_name(name) {
        Some(f) => Some(f)
        None =>
          raise LexiconError(path~, reason="unknown string format: \{name}")
      }
    None => None
  }
  {
    format,
    description,
    default_: opt_str(fields, "default"),
    min_length: opt_small(fields, "minLength"),
    max_length: opt_small(fields, "maxLength"),
    min_graphemes: opt_small(fields, "minGraphemes"),
    max_graphemes: opt_small(fields, "maxGraphemes"),
    enum_: opt_str_array(fields, "enum", path),
    const_: opt_str(fields, "const"),
    known_values: opt_str_array(fields, "knownValues", path),
  }
}

///|
fn object_of(
  fields : Map[String, @data.LexValue],
  path : String,
) -> LexObject raise LexiconError {
  let required = opt_str_array(fields, "required", path).unwrap_or([])
  let nullable = opt_str_array(fields, "nullable", path).unwrap_or([])
  let properties = []
  if fields.get("properties") is Some(Obj(props)) {
    for name, prop in props {
      properties.push((name, type_of_lex(prop, "\{path}.properties.\{name}")))
    }
  }
  // A `required` naming a property that does not exist is a document bug that
  // would otherwise surface as a generated field nobody can set.
  for name in required {
    if !has_property(properties, name) {
      raise LexiconError(
        path~,
        reason="required field \"\{name}\" is not defined",
      )
    }
  }
  for name in nullable {
    if !has_property(properties, name) {
      raise LexiconError(
        path~,
        reason="nullable field \"\{name}\" is not defined",
      )
    }
  }
  {
    description: opt_str(fields, "description"),
    required,
    nullable,
    properties,
  }
}

///|
fn has_property(properties : Array[(String, LexType)], name : String) -> Bool {
  for entry in properties {
    if entry.0 == name {
      return true
    }
  }
  false
}

///|
fn array_of(
  fields : Map[String, @data.LexValue],
  path : String,
) -> LexArray raise LexiconError {
  guard fields.get("items") is Some(items_value) else {
    raise LexiconError(path~, reason="array is missing `items`")
  }
  let items = type_of_lex(items_value, "\{path}.items")
  // The grammar forbids these, and the generator relies on it: nested structure
  // goes through a `ref`, which is what gives every generated type a name.
  match items {
    Array_(_) | Object(_) =>
      raise LexiconError(
        path="\{path}.items",
        reason="array items may not be an \{items.kind()}; use a ref",
      )
    _ => ()
  }
  {
    description: opt_str(fields, "description"),
    items,
    min_length: opt_small(fields, "minLength"),
    max_length: opt_small(fields, "maxLength"),
  }
}

///|
fn method_of(
  fields : Map[String, @data.LexValue],
  path : String,
  input_allowed~ : Bool,
) -> LexMethod raise LexiconError {
  if !input_allowed && fields.contains("input") {
    raise LexiconError(path~, reason="a query may not have an input")
  }
  {
    description: opt_str(fields, "description"),
    parameters: opt_params(fields, path),
    input: opt_payload(fields, "input", path),
    output: opt_payload(fields, "output", path),
    errors: errors_of(fields, path),
  }
}

///|
fn opt_params(
  fields : Map[String, @data.LexValue],
  path : String,
) -> LexObject? raise LexiconError {
  guard fields.get("parameters") is Some(value) else { return None }
  let here = "\{path}.parameters"
  let inner = obj(value, here)
  // `params` is a distinct `type` from `object`, and flatter: primitives and
  // arrays of primitives only. The shape is close enough to reuse the reader.
  match opt_str(inner, "type") {
    Some("params") | None => ()
    Some(other) =>
      raise LexiconError(
        path=here,
        reason="expected type `params`, got `\{other}`",
      )
  }
  Some(object_of(inner, here))
}

///|
fn opt_payload(
  fields : Map[String, @data.LexValue],
  key : String,
  path : String,
) -> LexPayload? raise LexiconError {
  guard fields.get(key) is Some(value) else { return None }
  let here = "\{path}.\{key}"
  let inner = obj(value, here)
  let schema = match inner.get("schema") {
    Some(s) => Some(type_of_lex(s, "\{here}.schema"))
    None => None
  }
  Some({
    encoding: require_str(inner, "encoding", here),
    description: opt_str(inner, "description"),
    schema,
  })
}

///|
fn errors_of(
  fields : Map[String, @data.LexValue],
  path : String,
) -> Array[LexError] raise LexiconError {
  let out = []
  if fields.get("errors") is Some(Arr(items)) {
    for i, item in items {
      let here = "\{path}.errors[\{i}]"
      let inner = obj(item, here)
      out.push({
        name: require_str(inner, "name", here),
        description: opt_str(inner, "description"),
      })
    }
  }
  out
}

///|
fn record_key_of(
  text : String,
  path : String,
) -> RecordKeyKind raise LexiconError {
  match text {
    "any" => Any
    "tid" => Tid
    "nsid" => Nsid
    _ =>
      if text.has_prefix("literal:") {
        Literal(text[8:].to_owned())
      } else {
        raise LexiconError(
          path~,
          reason="invalid record key definition (must be \"any\", \"nsid\", \"tid\", or \"literal:<string>\")",
        )
      }
  }
}

// Readers. Deliberately small and local rather than shared with `@data`: a
// Lexicon is read once, at generation time, and clarity beats reuse here.

///|
fn obj(
  value : @data.LexValue,
  path : String,
) -> Map[String, @data.LexValue] raise LexiconError {
  guard value.as_object() is Some(fields) else {
    raise LexiconError(path~, reason="expected an object, got \{value.kind()}")
  }
  fields
}

///|
fn require_str(
  fields : Map[String, @data.LexValue],
  key : String,
  path : String,
) -> String raise LexiconError {
  match fields.get(key) {
    Some(Str(s)) => s
    Some(other) =>
      raise LexiconError(
        path=join(path, key),
        reason="expected a string, got \{other.kind()}",
      )
    None => raise LexiconError(path=join(path, key), reason="missing")
  }
}

///|
fn opt_str(fields : Map[String, @data.LexValue], key : String) -> String? {
  match fields.get(key) {
    Some(Str(s)) => Some(s)
    _ => None
  }
}

///|
fn opt_bool(fields : Map[String, @data.LexValue], key : String) -> Bool? {
  match fields.get(key) {
    Some(Bool(b)) => Some(b)
    _ => None
  }
}

///|
fn opt_int(fields : Map[String, @data.LexValue], key : String) -> Int64? {
  match fields.get(key) {
    Some(Int(i)) => Some(i)
    _ => None
  }
}

///|
/// Length bounds are `Int`, because a bound that does not fit in one is not a
/// bound anyone meant.
fn opt_small(fields : Map[String, @data.LexValue], key : String) -> Int32? {
  match fields.get(key) {
    Some(Int(i)) => Some(i.to_int())
    _ => None
  }
}

///|
fn opt_str_array(
  fields : Map[String, @data.LexValue],
  key : String,
  path : String,
) -> Array[String]? raise LexiconError {
  guard fields.get(key) is Some(value) else { return None }
  guard value.as_array() is Some(items) else {
    raise LexiconError(
      path=join(path, key),
      reason="expected an array, got \{value.kind()}",
    )
  }
  let out = []
  for item in items {
    guard item.as_string() is Some(s) else {
      raise LexiconError(
        path=join(path, key),
        reason="expected an array of strings",
      )
    }
    out.push(s)
  }
  Some(out)
}

///|
fn opt_int_array(
  fields : Map[String, @data.LexValue],
  key : String,
  path : String,
) -> Array[Int64]? raise LexiconError {
  guard fields.get(key) is Some(value) else { return None }
  guard value.as_array() is Some(items) else {
    raise LexiconError(
      path=join(path, key),
      reason="expected an array, got \{value.kind()}",
    )
  }
  let out = []
  for item in items {
    guard item.as_int() is Some(i) else {
      raise LexiconError(
        path=join(path, key),
        reason="expected an array of integers",
      )
    }
    out.push(i)
  }
  Some(out)
}

///|
fn join(path : String, key : String) -> String {
  if path == "" {
    key
  } else {
    "\{path}.\{key}"
  }
}
