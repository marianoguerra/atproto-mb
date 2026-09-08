// Turning a Lexicon def into MoonBit source.
//
// Every generated type gets the same four things, so that a caller who has
// learned one has learned all of them:
//
//   the struct or enum       fields in document order, `extra` last
//   `from_lex(value, path)`  take-and-remove, so unknown fields survive
//   `to_lex()`               absent fields omitted, `extra` merged back
//   a doc comment            the Lexicon's own `description`, and where it came from
//
// Names for things the schema does not name -- a union, an open string enum --
// are built from where they appear: the enclosing type plus the property.
// Identical unions are shared, so `parent` and `replies` on a thread view are
// one type rather than two that cannot be passed to each other.

///|
/// Everything the generator has read, and everything it has decided to call
/// things. One of these covers the whole run, because a name must be unique
/// across a package and a union must be shared across the documents that use
/// it.
pub struct Registry {
  /// nsid -> document.
  docs : Map[String, @lexicon.LexiconDoc]
  /// package name -> (refs-key -> generated union type name).
  unions : Map[String, Map[String, String]]
  /// package name -> type name -> where it was first claimed, for collisions.
  claimed : Map[String, Map[String, String]]
  /// Auxiliary types to append after the def that introduced them.
  mut pending : Array[String]
}

///|
pub fn Registry::new() -> Registry {
  let unions : Map[String, Map[String, String]] = Map([])
  let claimed : Map[String, Map[String, String]] = Map([])
  for ns in namespaces {
    unions[ns.package_name] = Map([])
    claimed[ns.package_name] = Map([])
  }
  { docs: Map([]), unions, claimed, pending: [], }
}

///|
pub(all) suberror GenError {
  GenError(String)
} derive(Eq, Debug)

///|
pub impl Show for GenError with fn output(self, logger) {
  match self {
    GenError(detail) => logger.write_string(detail)
  }
}

///|
/// Records a type name, failing loudly if something else already has it.
///
/// A suffix would compile and be wrong for whoever reads it, so this stops
/// instead -- the same rule `gen_methods` uses for snake-case collisions in the
/// sibling slack library.
fn Registry::claim(
  self : Self,
  package_name : String,
  name : String,
  owner : String,
) -> Unit raise GenError {
  let taken = self.claimed[package_name]
  if taken.get(name) is Some(first) && first != owner {
    raise GenError("name collision: `\{name}` claimed by \{first} and \{owner}")
  }
  taken[name] = owner
}

///|
/// Splits a ref into the document it names and the def within it.
///
/// The three spellings, all of which appear in the corpus:
///   `#name`      a def in this document
///   `nsid`       another document's `main`
///   `nsid#name`  a named def in another document
fn resolve_ref(current : String, target : String) -> (String, String) {
  if target.has_prefix("#") {
    (current, target[1:].to_owned())
  } else {
    match target.split_once("#") {
      Some((id, name)) => (id.to_owned(), name.to_owned())
      None => (target, "main")
    }
  }
}

///|
/// The `$type` a union member carries on the wire: the ref, fully qualified,
/// with `#main` normalized away.
fn wire_type_of(current : String, target : String) -> String {
  let (nsid, def_name) = resolve_ref(current, target)
  if def_name == "main" {
    nsid
  } else {
    "\{nsid}#\{def_name}"
  }
}

///|
/// How to spell a reference to another generated type from `package_name`.
/// Bare inside the same package, `@other.Name` across one.
fn type_reference(
  package_name : String,
  current : String,
  target : String,
) -> String raise GenError {
  let (nsid, def_name) = resolve_ref(current, target)
  guard namespace_of(nsid) is Some(ns) else {
    raise GenError(
      "ref `\{target}` from \{current} leaves the generated namespaces",
    )
  }
  let name = type_name(nsid, def_name)
  if ns.package_name == package_name {
    name
  } else {
    "@\{ns.package_name}.\{name}"
  }
}

///|
/// The `@syntax` type a string format maps to, and the parser for it.
fn format_type(format : @lexicon.StringFormat) -> (String, String) {
  match format {
    Datetime => ("@syntax.Datetime", "@syntax.Datetime::parse")
    Uri => ("@syntax.Uri", "@syntax.Uri::parse")
    AtUri => ("@syntax.AtUri", "@syntax.AtUri::parse")
    Did => ("@syntax.Did", "@syntax.Did::parse")
    Handle => ("@syntax.Handle", "@syntax.Handle::parse")
    AtIdentifier => ("@syntax.AtIdentifier", "@syntax.AtIdentifier::parse")
    Nsid => ("@syntax.Nsid", "@syntax.Nsid::parse")
    Cid => ("@syntax.Cid", "@syntax.Cid::parse")
    // The LENIENT reading, deliberately. The Lexicon `language` format is
    // well-formedness only, and being stricter than the protocol would mean
    // refusing records other clients legitimately wrote.
    Language => ("@syntax.Language", "@syntax.Language::parse_lenient")
    Tid => ("@syntax.Tid", "@syntax.Tid::parse")
    RecordKey => ("@syntax.RecordKey", "@syntax.RecordKey::parse")
  }
}

///|
/// The MoonBit type for a Lexicon type, registering any auxiliary type it needs
/// along the way.
///
/// `owner` is the enclosing generated type and `field` the property, which
/// together name anything the schema left anonymous.
fn Registry::type_expr(
  self : Self,
  package_name : String,
  current : String,
  type_ : @lexicon.LexType,
  owner : String,
  field : String,
) -> String raise GenError {
  match type_ {
    Boolean(_) => "Bool"
    Integer(_) => "Int64"
    Str(spec) =>
      match spec.format {
        Some(format) => format_type(format).0
        None =>
          // `knownValues` is an OPEN set and `enum` a closed one; both become a
          // named type, so a caller matches rather than compares strings.
          if spec.known_values is Some(values) && values.length() > 0 {
            self.declare_string_enum(package_name, owner, field, values, true)
          } else if spec.enum_ is Some(values) && values.length() > 0 {
            self.declare_string_enum(package_name, owner, field, values, false)
          } else {
            "String"
          }
      }
    Unknown => "@data.LexValue"
    Bytes(_) => "Bytes"
    CidLink => "@syntax.Cid"
    Blob(_) => "@data.BlobRef"
    Array_(array) =>
      "Array[" +
      self.type_expr(package_name, current, array.items, owner, field) +
      "]"
    Ref(target) => type_reference(package_name, current, target)
    Union(refs~, closed~) =>
      self.declare_union(package_name, current, owner, field, refs, closed)
    // An inline object inside another object is not legal Lexicon, so this only
    // happens at a payload's top level, where the caller names it directly.
    Object(_) => owner
    Token(..) => "String"
    _ => raise GenError("\{type_.kind()} has no value representation")
  }
}

///|
/// The decoder for a value of this type: an expression of type
/// `(@data.LexValue, String) -> T raise @data.DecodeError`.
fn Registry::decoder_expr(
  self : Self,
  package_name : String,
  current : String,
  type_ : @lexicon.LexType,
  owner : String,
  field : String,
) -> String raise GenError {
  match type_ {
    Boolean(_) => "@data.expect_bool"
    Integer(_) => "@data.expect_int"
    Str(spec) =>
      match spec.format {
        Some(format) => {
          let (_, parse) = format_type(format)
          "(v, p) => @data.expect_format(v, p, \{parse})"
        }
        None => {
          let named = self.type_expr(package_name, current, type_, owner, field)
          if named == "String" {
            "@data.expect_string"
          } else {
            "\{named}::from_lex"
          }
        }
      }
    Unknown => "(v, _p) => v"
    Bytes(_) => "@data.expect_bytes"
    CidLink => "@data.expect_link"
    Blob(_) => "(v, p) => @data.BlobRef::from_lex(v, path=p)"
    Array_(array) => {
      let inner = self.decoder_expr(
        package_name,
        current,
        array.items,
        owner,
        field,
      )
      "(v, p) => @data.expect_array(v, p, \{inner})"
    }
    Ref(target) => {
      let named = type_reference(package_name, current, target)
      if self.target_has_methods(current, target) {
        "\{named}::from_lex"
      } else {
        // An alias def -- see `emit_document`. `@pkg.Name` becomes
        // `@pkg.Name_from_lex`, which is the same split done to the last
        // segment.
        qualify_free_fn(named, "from_lex")
      }
    }
    _ => {
      let named = self.type_expr(package_name, current, type_, owner, field)
      "\{named}::from_lex"
    }
  }
}

///|
/// Whether a ref's target is a struct-shaped def, and so carries `from_lex` and
/// `to_lex` as methods. An array or a bare primitive does not.
fn Registry::target_has_methods(
  self : Self,
  current : String,
  target : String,
) -> Bool {
  let (nsid, def_name) = resolve_ref(current, target)
  guard self.docs.get(nsid) is Some(doc) else { return true }
  match doc.def_named(def_name) {
    Some(Object(_)) | Some(Record(..)) => true
    // A string with an enum becomes a real enum type, which does have methods.
    Some(Str(spec)) =>
      (spec.known_values is Some(v) && v.length() > 0) ||
      (spec.enum_ is Some(v) && v.length() > 0)
    _ => false
  }
}

///|
/// `@pkg.Name` + `from_lex` -> `@pkg.name_from_lex`.
///
/// Lower-cased, and not optional: MoonBit reads a top-level `fn` whose name
/// starts with a capital as a constructor for a type of that name, so
/// `ActorPreferences_from_lex` is a parse error rather than a function.
fn qualify_free_fn(type_ref : String, suffix : String) -> String {
  match type_ref.rev_find(".") {
    Some(at) => {
      let package_part = type_ref[:at + 1].to_owned()
      let name = type_ref[at + 1:].to_owned()
      package_part + snake_case(name) + "_" + suffix
    }
    None => snake_case(type_ref) + "_" + suffix
  }
}

///|
/// The encoder: an expression turning `v` into a `@data.LexValue`.
fn Registry::encoder_expr(
  self : Self,
  package_name : String,
  current : String,
  type_ : @lexicon.LexType,
  owner : String,
  field : String,
  value : String,
) -> String raise GenError {
  match type_ {
    Boolean(_) => "@data.LexValue::Bool(\{value})"
    Integer(_) => "@data.LexValue::Int(\{value})"
    Str(spec) =>
      match spec.format {
        Some(_) => "@data.LexValue::Str(\{value}.to_string())"
        None => {
          let named = self.type_expr(package_name, current, type_, owner, field)
          if named == "String" {
            "@data.LexValue::Str(\{value})"
          } else {
            "\{value}.to_lex()"
          }
        }
      }
    Unknown => value
    Bytes(_) => "@data.LexValue::Bytes(\{value})"
    CidLink => "@data.LexValue::Link(\{value})"
    Array_(array) => {
      let inner = self.encoder_expr(
        package_name,
        current,
        array.items,
        owner,
        field,
        "x",
      )
      "@data.LexValue::Arr(\{value}.map(x => \{inner}))"
    }
    Token(..) => "@data.LexValue::Str(\{value})"
    Ref(target) =>
      if self.target_has_methods(current, target) {
        "\{value}.to_lex()"
      } else {
        let named = type_reference(package_name, current, target)
        "\{qualify_free_fn(named, "to_lex")}(\{value})"
      }
    _ => "\{value}.to_lex()"
  }
}
