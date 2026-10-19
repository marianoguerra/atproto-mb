// Emitting the four kinds of generated type.
//
//   struct   an object or a record, or a method's params / input / output
//   union    a `$type`-tagged sum, with an `Unknown` case when it is open
//   enum     a closed `enum` or an open `knownValues`, over strings
//   const    a token's NSID, and a method's declared error names
//
// The rules that are not obvious, each enforced in one place below:
//
//   - Absent is not null. A `None` field is omitted on encode, never written
//     as null, because an extra key changes a record's CID.
//   - `extra` carries what the schema did not mention, and comes back out.
//   - The UNION owns the `$type`; its members do not.
//   - An open union and an open enum both keep the value they did not
//     recognise, so a server that adds a variant does not break a round trip.

///|
/// Names and emits a `$type`-tagged union.
///
/// Identical unions are shared. `threadViewPost`'s `parent` and `replies` are
/// the same three refs, and generating two types for them would mean a value
/// read from one could not be passed to the other.
fn Registry::declare_union(
  self : Self,
  package_name : String,
  current : String,
  owner : String,
  field : String,
  refs : Array[String],
  closed : Bool,
) -> String raise GenError {
  // Keyed on the fully-qualified members, sorted, so two spellings of the same
  // union share a type.
  let wire_types = refs.map(target => wire_type_of(current, target))
  let sorted = wire_types.copy()
  sorted.sort()
  let key = (if closed { "closed:" } else { "open:" }) + sorted.join(",")
  let table = self.unions[package_name]
  if table.get(key) is Some(existing) {
    return existing
  }
  // The `Union` suffix is not decoration. Without it,
  // `app.bsky.embed.record#view`'s `record` property and the sibling def
  // `#viewRecord` both want to be `EmbedRecordViewRecord` -- which the
  // collision check caught on the generator's first run.
  let name = owner + pascal_case(field) + "Union"
  self.claim(package_name, name, "\{current}#\{field} (union)")
  table[key] = name
  let out = StringBuilder()
  out.write_string("///|\n")
  out.write_string(
    "/// A \{if closed { "closed" } else { "open" }} union: \{sorted.join(", ")}.\n",
  )
  if !closed {
    out.write_string(
      "///\n/// Open, so a `$type` this code has never heard of is kept in `Unknown` and\n/// re-encoded unchanged rather than failing to decode.\n",
    )
  }
  let variants = variant_names_of(wire_types, name)
  out.write_string("pub(all) enum \{name} {\n")
  for i, target in refs {
    let type_ref = type_reference(package_name, current, target)
    out.write_string("  \{variants[i]}(\{type_ref})\n")
  }
  if !closed {
    out.write_string("  Unknown(type_~ : String, value~ : @data.LexValue)\n")
  }
  write_derive_eq_debug(out, name)

  // Decode: dispatch on `$type`, never on shape.
  out.write_string("///|\n")
  out.write_string(
    "pub fn \{name}::from_lex(\n  value : @data.LexValue,\n  path : String,\n) -> \{name} raise @data.DecodeError {\n",
  )
  out.write_string("  match value.type_tag() {\n")
  for i, target in refs {
    let type_ref = type_reference(package_name, current, target)
    out.write_string(
      "    Some(\"\{wire_types[i]}\") => \{variants[i]}(\{type_ref}::from_lex(value, path))\n",
    )
  }
  if closed {
    // Computed into a binding first: a nested string literal inside an
    // interpolation inside a string literal is more than the generator, or the
    // reader, should have to keep straight.
    out.write_string("    other => {\n")
    out.write_string(
      "      let tag = match other {\n        Some(t) => t\n        None => \"<none>\"\n      }\n",
    )
    out.write_string(
      "      raise @data.DecodeError(\n        path~,\n        reason=\"unexpected type tag in closed union: \\{tag}\",\n      )\n    }\n",
    )
  } else {
    out.write_string(
      "    other => Unknown(type_=other.unwrap_or(\"\"), value~)\n",
    )
  }
  out.write_string("  }\n}\n\n")

  // Encode: the union adds the tag its member does not carry.
  out.write_string("///|\n")
  out.write_string("pub fn \{name}::to_lex(self : Self) -> @data.LexValue {\n")
  out.write_string("  match self {\n")
  for i, _ in refs {
    out.write_string(
      "    \{variants[i]}(v) => @data.tagged(v.to_lex(), \"\{wire_types[i]}\")\n",
    )
  }
  if !closed {
    out.write_string("    Unknown(value~, ..) => value\n")
  }
  out.write_string("  }\n}\n\n")
  self.pending.push(out.to_string())
  name
}

///|
/// Variant names for a union's members: short where that is unambiguous, and
/// qualified where it is not.
///
/// The short form is the def name, or the last NSID segment for a `main`. That
/// is enough almost everywhere and reads well -- `ThreadViewPost`, `Images`.
/// It is NOT enough for `recordWithMedia`'s media union, whose members are
/// `embed.images#view`, `embed.video#view`, `embed.gallery#view` and
/// `embed.external#view`: four different types all called `View`. Those get
/// their NSID segment back, becoming `ImagesView` and so on.
///
/// Qualifying only the collisions keeps the common case short; qualifying
/// everything would turn `ThreadViewPost` into `DefsThreadViewPost`.
fn variant_names_of(
  wire_types : Array[String],
  union_name : String,
) -> Array[String] raise GenError {
  let short = wire_types.map(short_variant_name)
  let counts : Map[String, Int32] = Map([])
  for name in short {
    counts[name] = counts.get(name).unwrap_or(0) + 1
  }
  let out = []
  let used : Map[String, String] = Map([])
  for i, wire_type in wire_types {
    let name = if counts[short[i]] > 1 {
      pascal_case(nsid_segment_of(wire_type)) + short[i]
    } else {
      short[i]
    }
    if used.get(name) is Some(first) {
      raise GenError(
        "union \{union_name}: `\{first}` and `\{wire_type}` both become variant `\{name}`",
      )
    }
    used[name] = wire_type
    out.push(name)
  }
  out
}

///|
fn short_variant_name(wire_type : String) -> String {
  match wire_type.split_once("#") {
    Some((_, name)) => pascal_case(name.to_owned())
    None => pascal_case(nsid_segment_of(wire_type))
  }
}

///|
/// The last meaningful NSID segment, skipping a trailing `defs` -- so
/// `app.bsky.feed.defs` gives `feed` rather than `defs`.
fn nsid_segment_of(wire_type : String) -> String {
  let nsid = match wire_type.split_once("#") {
    Some((id, _)) => id.to_owned()
    None => wire_type
  }
  let segments = nsid.split(".").collect()
  let mut last = segments.length() - 1
  if last > 0 && segments[last].to_owned() == "defs" {
    last = last - 1
  }
  segments[last].to_owned()
}

///|
/// Names and emits a string enum.
///
/// `open` is a `knownValues` set, which the protocol never enforces -- so the
/// generated type keeps an `Other(String)` case and round-trips a value added
/// after this code was written. A closed `enum` refuses one, because the schema
/// says the set is exhaustive.
fn Registry::declare_string_enum(
  self : Self,
  package_name : String,
  owner : String,
  field : String,
  values : Array[String],
  open : Bool,
) -> String raise GenError {
  let name = owner + pascal_case(field)
  let source = "\{owner}.\{field} (enum)"
  // `type_expr` is called once for the field list, once for the decoder and
  // once for the encoder, so without this the same enum is emitted three times.
  if self.claimed[package_name].get(name) is Some(first) && first == source {
    return name
  }
  self.claim(package_name, name, source)
  let seen : Map[String, String] = Map([])
  for value in values {
    let ident = variant_ident(value)
    if seen.get(ident) is Some(first) {
      raise GenError(
        "enum \{name}: `\{first}` and `\{value}` both become variant `\{ident}`",
      )
    }
    seen[ident] = value
  }
  let out = StringBuilder()
  out.write_string("///|\n")
  if open {
    out.write_string(
      "/// The values this field is DOCUMENTED to take. The protocol does not enforce\n/// the set, so `Other` carries anything else through unchanged.\n",
    )
  } else {
    out.write_string("/// A closed set; anything else fails to decode.\n")
  }
  out.write_string("pub(all) enum \{name} {\n")
  for value in values {
    out.write_string("  \{variant_ident(value)}\n")
  }
  if open {
    out.write_string("  Other(String)\n")
  }
  write_derive_eq_debug(out, name)

  // The wire spelling, which is the one in the schema and not the variant name.
  out.write_string("///|\n")
  out.write_string("pub fn \{name}::to_string(self : Self) -> String {\n")
  out.write_string("  match self {\n")
  for value in values {
    out.write_string("    \{variant_ident(value)} => \"\{value}\"\n")
  }
  if open {
    out.write_string("    Other(v) => v\n")
  }
  out.write_string("  }\n}\n\n")
  out.write_string("///|\n")
  out.write_string(
    "pub fn \{name}::from_lex(\n  value : @data.LexValue,\n  path : String,\n) -> \{name} raise @data.DecodeError {\n",
  )
  out.write_string("  match @data.expect_string(value, path) {\n")
  for value in values {
    out.write_string("    \"\{value}\" => \{variant_ident(value)}\n")
  }
  if open {
    out.write_string("    other => Other(other)\n")
  } else {
    out.write_string(
      "    other =>\n      raise @data.DecodeError(path~, reason=\"unexpected value: \\\\{other}\")\n",
    )
  }
  out.write_string("  }\n}\n\n")
  out.write_string("///|\n")
  out.write_string(
    "pub fn \{name}::to_lex(self : Self) -> @data.LexValue {\n  @data.LexValue::Str(self.to_string())\n}\n\n",
  )
  self.pending.push(out.to_string())
  name
}

///|
/// Emits a struct, its decoder and its encoder.
///
/// `wire_type` is the `$type` a record writes into itself. Plain objects pass
/// `None`: they are only tagged where a union needs to tell them apart, and the
/// union does that.
fn Registry::emit_struct(
  self : Self,
  out : StringBuilder,
  package_name : String,
  current : String,
  name : String,
  object : @lexicon.LexObject,
  wire_type : String?,
  description : String?,
  source : String,
) -> Unit raise GenError {
  self.claim(package_name, name, source)
  let fields = []
  for property in object.properties {
    let (key, type_) = property
    // `$type` is the tag, not data: a record writes its own and a union writes
    // its members'. Carrying it as a field too would let the two disagree.
    if key == "$type" {
      continue
    }
    let required = object.required.contains(key)
    let nullable = object.nullable.contains(key)
    let base = self.type_expr(package_name, current, type_, name, key)
    fields.push((key, snake_case(key), type_, base, required, nullable))
  }
  out.write_string("///|\n")
  if description is Some(text) {
    for line in wrap_comment(text) {
      out.write_string("/// \{line}\n")
    }
  }
  out.write_string("/// \n/// Generated from `\{source}`.\n")
  out.write_string("pub(all) struct \{name} {\n")
  for field in fields {
    let (key, mbt_name, type_, base, required, nullable) = field
    let doc = field_description(type_)
    if doc is Some(text) {
      for line in wrap_comment(text) {
        out.write_string("  /// \{line}\n")
      }
    }
    let spelled = if nullable {
      "@data.Nullable[\{base}]"
    } else if required {
      base
    } else {
      "\{base}?"
    }
    if mbt_name != key {
      out.write_string("  /// Wire name: `\{key}`.\n")
    }
    out.write_string("  \{mbt_name} : \{spelled}\n")
  }
  out.write_string(
    "  /// Fields this version does not model, kept so the value round-trips.\n",
  )
  out.write_string("  extra : Map[String, @data.LexValue]\n")
  write_derive_eq_debug(out, name)

  // Decode.
  out.write_string("///|\n")
  out.write_string(
    "pub fn \{name}::from_lex(\n  value : @data.LexValue,\n  path : String,\n) -> \{name} raise @data.DecodeError {\n",
  )
  out.write_string("  let rest = @data.object_fields(value, path~)\n")
  // Always, not only for records. A `$type` is a TAG, never data: a record
  // writes its own back and a union writes its members', so leaving it in
  // `extra` would mean a value pulled out of a union and encoded on its own
  // carried a tag it should not have.
  out.write_string("  rest.remove(\"$type\") |> ignore\n")
  for field in fields {
    let (key, mbt_name, type_, _, required, nullable) = field
    let reader = self.field_reader(
      package_name, current, type_, name, key, required, nullable,
    )
    out.write_string("  let \{mbt_name} = \{reader}\n")
  }
  out.write_string("  {\n")
  for field in fields {
    out.write_string("    \{field.1},\n")
  }
  out.write_string("    extra: rest,\n  }\n}\n\n")

  // Encode.
  out.write_string("///|\n")
  out.write_string("pub fn \{name}::to_lex(self : Self) -> @data.LexValue {\n")
  out.write_string("  let out : Map[String, @data.LexValue] = Map([])\n")
  if wire_type is Some(text) {
    out.write_string("  out[\"$type\"] = @data.LexValue::Str(\"\{text}\")\n")
  }
  for field in fields {
    let (key, mbt_name, type_, _, required, nullable) = field
    let writer = self.field_writer(
      package_name, current, type_, name, key, mbt_name, required, nullable,
    )
    out.write_string("  \{writer}\n")
  }
  out.write_string("  @data.merge_extra(out, self.extra)\n}\n\n")
}

///|
/// The right-hand side of `let <field> = ...` in a decoder.
fn Registry::field_reader(
  self : Self,
  package_name : String,
  current : String,
  type_ : @lexicon.LexType,
  owner : String,
  key : String,
  required : Bool,
  nullable : Bool,
) -> String raise GenError {
  let decoder = self.decoder_expr(package_name, current, type_, owner, key)
  if nullable {
    return "@data.take_nullable(rest, \"\{key}\", path~, \{decoder})"
  }
  // Primitives go through the specific `take_*`, which answers `None` for a
  // value of the wrong type and so leaves it in `extra`. Structured types
  // cannot do that -- there is nowhere to put a half-decoded object -- and
  // raise instead.
  let simple = match type_ {
    Boolean(_) => Some("take_bool")
    Integer(_) => Some("take_int")
    Bytes(_) => Some("take_bytes")
    CidLink => Some("take_link")
    Unknown => Some("take_lex")
    Str(spec) =>
      if spec.format is None &&
        (spec.known_values is None || spec.known_values.unwrap().length() == 0) &&
        (spec.enum_ is None || spec.enum_.unwrap().length() == 0) {
        Some("take_string")
      } else {
        None
      }
    _ => None
  }
  match simple {
    Some(taker) =>
      if required {
        let requirer = "require" + taker[4:].to_owned()
        "@data.\{requirer}(rest, \"\{key}\", path~)"
      } else {
        "@data.\{taker}(rest, \"\{key}\")"
      }
    None =>
      if required {
        "@data.require_object(rest, \"\{key}\", path~, \{decoder})"
      } else {
        "@data.take_object(rest, \"\{key}\", path~, \{decoder})"
      }
  }
}

///|
/// One statement in an encoder.
fn Registry::field_writer(
  self : Self,
  package_name : String,
  current : String,
  type_ : @lexicon.LexType,
  owner : String,
  key : String,
  mbt_name : String,
  required : Bool,
  nullable : Bool,
) -> String raise GenError {
  let encoder = self.encoder_expr(package_name, current, type_, owner, key, "v")
  if nullable {
    return "@data.put_nullable(out, \"\{key}\", self.\{mbt_name}, v => \{encoder})"
  }
  if required {
    let direct = self.encoder_expr(
      package_name,
      current,
      type_,
      owner,
      key,
      "self." + mbt_name,
    )
    "out[\"\{key}\"] = \{direct}"
  } else {
    "@data.put_object(out, \"\{key}\", self.\{mbt_name}, v => \{encoder})"
  }
}

///|
fn field_description(type_ : @lexicon.LexType) -> String? {
  match type_ {
    Boolean(spec) => spec.description
    Integer(spec) => spec.description
    Str(spec) => spec.description
    Bytes(spec) => spec.description
    Blob(spec) => spec.description
    Array_(spec) => spec.description
    Object(spec) => spec.description
    _ => None
  }
}

///|
/// Breaks a description into comment-width lines, and drops anything that would
/// end the comment or confuse the doc parser.
fn wrap_comment(text : String) -> Array[String] {
  let cleaned = text
    .replace_all(old="\n", new=" ")
    .replace_all(old="\r", new=" ")
  let words = cleaned.split(" ").collect()
  let lines = []
  let current = StringBuilder()
  let mut length = 0
  for word in words {
    let w = word.to_owned()
    if w == "" {
      continue
    }
    if length > 0 && length + w.length() + 1 > 74 {
      lines.push(current.to_string())
      current.reset()
      length = 0
    }
    if length > 0 {
      current.write_char(' ')
      length = length + 1
    }
    current.write_string(w)
    length = length + w.length()
  }
  if length > 0 {
    lines.push(current.to_string())
  }
  lines
}

///|
/// Close a generated type with `derive(Eq, Debug)` and the explicit, deprecated
/// `extend` declarations for the derived methods. moonc deprecated promoting
/// trait methods to regular methods implicitly; this keeps `x.equal(y)` and
/// `x.to_repr()` compiling for existing callers (with a deprecation warning),
/// the way moonbitlang/core does, until the next breaking release drops them.
fn write_derive_eq_debug(out : StringBuilder, name : String) -> Unit {
  out.write_string("} derive(Eq, Debug)\n\n")
  for trait_ in ["Eq::{not_equal, equal}", "Debug::{to_repr}"] {
    out.write_string(
      "///|\n#deprecated(skip_current_package=true)\n#doc(hidden)\npub extend \{name} with \{trait_}\n\n",
    )
  }
}
