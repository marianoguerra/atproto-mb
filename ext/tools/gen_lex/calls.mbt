// The client surface: one method per endpoint.
//
// Query parameters become labelled arguments and the request body stays a
// generated struct. That split is not arbitrary. Parameters are few, mostly
// optional and URL-shaped, so spelling them out makes a call read as prose --
// `client.feed_get_author_feed(actor~, limit=30)`. An input body is a value
// with a name and a schema of its own, sometimes twenty fields deep, and
// flattening it into the signature would produce something nobody can read and
// that changes shape every time upstream adds a field.
//
// Required arguments are labelled too, rather than positional. Half the
// required parameters in the corpus are strings, and `get_record(repo, rkey,
// collection)` silently transposed is exactly the bug labels exist to prevent.

///|
/// Emits `Type::new`, so a caller can build a value without knowing that every
/// generated struct ends in an `extra` field.
fn Registry::emit_constructor(
  self : Self,
  out : StringBuilder,
  package_name : String,
  current : String,
  name : String,
  object : @lexicon.LexObject,
) -> Unit raise GenError {
  let required = []
  let optional = []
  for property in object.properties {
    let (key, type_) = property
    if key == "$type" {
      continue
    }
    let base = self.type_expr(package_name, current, type_, name, key)
    let field = snake_case(key)
    if object.nullable.contains(key) {
      optional.push((field, "@data.Nullable[\{base}]", true))
    } else if object.required.contains(key) {
      required.push((field, base))
    } else {
      optional.push((field, base, false))
    }
  }
  out.write_string("///|\n")
  out.write_string("/// Builds a `\{name}`.\n")
  out.write_string("pub fn \{name}::new(\n")
  for field in required {
    out.write_string("  \{field.0}~ : \{field.1},\n")
  }
  for field in optional {
    if field.2 {
      // A nullable field defaults to absent, not null: writing an explicit null
      // is a deliberate act and must be spelled as one.
      out.write_string("  \{field.0}? : \{field.1} = Absent,\n")
    } else {
      out.write_string("  \{field.0}? : \{field.1},\n")
    }
  }
  out.write_string("  extra? : Map[String, @data.LexValue] = Map([]),\n")
  out.write_string(") -> \{name} {\n  {\n")
  for field in required {
    out.write_string("    \{field.0},\n")
  }
  for field in optional {
    out.write_string("    \{field.0},\n")
  }
  out.write_string("    extra,\n  }\n}\n\n")
}

///|
/// Emits one `Client` method for an endpoint.
fn Registry::emit_call(
  self : Self,
  out : StringBuilder,
  id : String,
  base : String,
  proc : @lexicon.LexMethod,
  is_query : Bool,
) -> Unit raise GenError {
  let package_name = namespace_of(id).unwrap().package_name
  // Spelled `pkg` because `alias` is a reserved word.
  let pkg = "@\{package_name}"
  let params = match proc.parameters {
    Some(p) => p.properties
    None => []
  }
  let required_params = []
  let optional_params = []
  for property in params {
    let (key, type_) = property
    let spec = self.param_spec(package_name, id, base + "Params", key, type_)
    if proc.parameters.unwrap().required.contains(key) {
      required_params.push(spec)
    } else {
      optional_params.push(spec)
    }
  }
  // A JSON input is passed as its generated struct; raw bytes are passed as
  // bytes with the media type the caller chose.
  let input = match proc.input {
    Some(payload) =>
      if payload.schema is Some(Object(_)) {
        Some(("input~ : \{pkg}.\{base}Input", "Json(input.to_lex())"))
      } else {
        Some(
          (
            "body~ : Bytes,\n  mime_type~ : String", "Blob(bytes=body, mime_type~)",
          ),
        )
      }
    None => None
  }
  let json_output = match proc.output {
    Some(payload) => payload.schema is Some(Object(_))
    None => false
  }
  out.write_string("///|\n")
  if proc.description is Some(text) {
    for line in wrap_comment(text) {
      out.write_string("/// \{line}\n")
    }
    out.write_string("///\n")
  }
  out.write_string(
    "/// `\{if is_query { "GET" } else { "POST" }} /xrpc/\{id}`\n",
  )
  if proc.errors.length() > 0 {
    let names = proc.errors.map(e => e.name)
    out.write_string("///\n/// Declared errors: \{names.join(", ")}.\n")
  }
  out.write_string("pub async fn Client::\{method_name(id)}(\n  self : Self,\n")
  if input is Some((declaration, _)) {
    out.write_string("  \{declaration},\n")
  }
  for spec in required_params {
    out.write_string("  \{spec.name}~ : \{spec.type_},\n")
  }
  for spec in optional_params {
    out.write_string("  \{spec.name}? : \{spec.type_},\n")
  }
  let return_type = if json_output {
    "\{pkg}.\{base}Output"
  } else if proc.output is Some(_) {
    "Bytes"
  } else {
    "Unit"
  }
  out.write_string(") -> \{return_type} raise @xrpc.XrpcError {\n")
  out.write_string("  let params = @xrpc.Params::new()\n")
  for spec in required_params {
    out.write_string("  \{spec.put_required}\n")
  }
  for spec in optional_params {
    out.write_string("  \{spec.put_optional}\n")
  }
  let body = match input {
    Some((_, expression)) => expression
    None => "Empty"
  }
  let kind = if is_query { "Query" } else { "Procedure" }
  let nsid = "@syntax.Nsid::unchecked(\"\{id}\")"
  if json_output {
    out.write_string(
      "  let value = self.call(\{nsid}, \{kind}, params~, body=\{body})\n",
    )
    out.write_string(
      "  decode_output(value, \{pkg}.\{base}Output::from_lex)\n}\n\n",
    )
  } else if proc.output is Some(_) {
    out.write_string(
      "  self.call_bytes(\{nsid}, \{kind}, params~, body=\{body})\n}\n\n",
    )
  } else {
    out.write_string(
      "  self.call(\{nsid}, \{kind}, params~, body=\{body}) |> ignore\n}\n\n",
    )
  }
}

///|
/// Prefixes a bare generated type name with its package pkg, inside arrays
/// too. Builtins and already-qualified names are left alone.
fn qualify_for_client(spelled : String, pkg : String) -> String {
  if spelled.has_prefix("Array[") && spelled.has_suffix("]") {
    let inner = spelled[6:spelled.length() - 1].to_owned()
    return "Array[" + qualify_for_client(inner, pkg) + "]"
  }
  match spelled {
    "String" | "Bool" | "Int64" | "Int" | "Bytes" | "Double" => spelled
    _ => if spelled.has_prefix("@") { spelled } else { pkg + "." + spelled }
  }
}

///|
/// One query parameter: how it is spelled as an argument, and how it goes into
/// the query string.
priv struct ParamSpec {
  name : String
  type_ : String
  put_required : String
  put_optional : String
}

///|
fn Registry::param_spec(
  self : Self,
  package_name : String,
  current : String,
  owner : String,
  key : String,
  type_ : @lexicon.LexType,
) -> ParamSpec raise GenError {
  let name = snake_case(key)
  // Qualified for the CLIENT package. `type_expr` answers for the package the
  // type lives in, where a sibling is a bare name; from `@client` the same type
  // needs its `@app_bsky.` prefix.
  let spelled = qualify_for_client(
    self.type_expr(package_name, current, type_, owner, key),
    "@\{package_name}",
  )
  // `to_string` where the argument is a type rather than a String: every
  // `@syntax` newtype and every generated enum has one.
  let (put, needs_to_string) = match type_ {
    Boolean(_) => ("put_bool", false)
    Integer(_) => ("put_int", false)
    Str(spec) => ("put_string", spec.format is Some(_) || spelled != "String")
    Array_(array) => {
      // Not just formats: an array of a `knownValues` enum needs mapping too,
      // and asking `type_expr` what the item became is the reliable way to know
      // rather than re-deriving the rule.
      let item = self.type_expr(package_name, current, array.items, owner, key)
      ("put_strings", item != "String")
    }
    // A `params` block admits only primitives and arrays of them, so anything
    // else is a Lexicon this generator has not seen the like of.
    _ =>
      raise GenError(
        "\{current}: parameter `\{key}` is a \{type_.kind()}, which params may not hold",
      )
  }
  let required = if needs_to_string {
    if put == "put_strings" {
      "params.\{put}(\"\{key}\", Some(\{name}.map(v => v.to_string())))"
    } else {
      "params.\{put}(\"\{key}\", Some(\{name}.to_string()))"
    }
  } else {
    "params.\{put}(\"\{key}\", Some(\{name}))"
  }
  let optional = if needs_to_string {
    if put == "put_strings" {
      "params.\{put}(\"\{key}\", \{name}.map(vs => vs.map(v => v.to_string())))"
    } else {
      "params.\{put}(\"\{key}\", \{name}.map(v => v.to_string()))"
    }
  } else {
    "params.\{put}(\"\{key}\", \{name})"
  }
  { name, type_: spelled, put_required: required, put_optional: optional, }
}

///|
/// Whether an endpoint is cursor-paginated in the shape a generic loop can
/// drive: a `cursor` going in, a `cursor` coming back, and exactly one array
/// in the output to collect.
///
/// 47 of the 197 endpoints qualify. The "exactly one array" part is what makes
/// it safe to generate -- `getFollows` returns both `follows` and a `subject`,
/// and an endpoint with two arrays would leave the generator guessing which one
/// the caller wanted.
fn Registry::paginated_item(
  self : Registry,
  id : String,
  base : String,
  proc : @lexicon.LexMethod,
) -> (String, String)? raise GenError {
  guard proc.parameters is Some(params) else { return None }
  guard params.properties.iter().any(p => p.0 == "cursor") else { return None }
  guard proc.output is Some(payload) else { return None }
  guard payload.schema is Some(Object(schema)) else { return None }
  guard schema.properties.iter().any(p => p.0 == "cursor") else { return None }
  let arrays = schema.properties.filter(p => p.1 is Array_(_))
  guard arrays.length() == 1 else { return None }
  let (field, type_) = arrays[0]
  guard type_ is Array_(array) else { return None }
  let package_name = namespace_of(id).unwrap().package_name
  let item = qualify_for_client(
    self.type_expr(package_name, id, array.items, base + "Output", field),
    "@\{package_name}",
  )
  Some((snake_case(field), item))
}

///|
/// Emits the `_all` companion: the same call, driven to exhaustion.
///
/// Bounded by `max_pages` rather than unbounded. A feed is effectively
/// infinite, and a helper that could not be stopped would be a footgun rather
/// than a convenience.
fn Registry::emit_paginator(
  self : Self,
  out : StringBuilder,
  id : String,
  base : String,
  proc : @lexicon.LexMethod,
) -> Unit raise GenError {
  guard self.paginated_item(id, base, proc) is Some((field, item)) else {
    return
  }
  let package_name = namespace_of(id).unwrap().package_name
  let call = method_name(id)
  let required = []
  let optional = []
  if proc.parameters is Some(params) {
    for property in params.properties {
      let (key, type_) = property
      // `cursor` is the loop's business, and `limit` stays available so a
      // caller can ask for bigger pages.
      if key == "cursor" {
        continue
      }
      let spec = self.param_spec(package_name, id, base + "Params", key, type_)
      if params.required.contains(key) {
        required.push(spec)
      } else {
        optional.push(spec)
      }
    }
  }
  out.write_string("///|\n")
  out.write_string(
    "/// Every page of `\{call}`, concatenated.\n///\n/// Stops at `max_pages`, or when the server stops sending a cursor. An EMPTY\n/// cursor counts as no cursor -- treating it as a value is the classic way to\n/// loop forever on the last page.\n",
  )
  out.write_string("pub async fn Client::\{call}_all(\n  self : Self,\n")
  for spec in required {
    out.write_string("  \{spec.name}~ : \{spec.type_},\n")
  }
  for spec in optional {
    out.write_string("  \{spec.name}? : \{spec.type_},\n")
  }
  out.write_string("  max_pages? : Int = 100,\n")
  out.write_string(") -> Array[\{item}] raise @xrpc.XrpcError {\n")
  out.write_string("  let collected = []\n  let mut cursor : String? = None\n")
  out.write_string("  let mut pages = 0\n  while pages < max_pages {\n")
  out.write_string("    let page = self.\{call}(\n")
  for spec in required {
    out.write_string("      \{spec.name}~,\n")
  }
  for spec in optional {
    out.write_string("      \{spec.name}?,\n")
  }
  out.write_string("      cursor?,\n    )\n")
  out.write_string(
    "    for item in page.\{field} {\n      collected.push(item)\n    }\n",
  )
  out.write_string("    pages = pages + 1\n")
  out.write_string(
    "    match page.cursor {\n      Some(next) => if next == \"\" { break } else { cursor = Some(next) }\n      None => break\n    }\n",
  )
  out.write_string("  }\n  collected\n}\n\n")
}
