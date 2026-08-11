// Turning Lexicon names into MoonBit names.
//
// Two namespaces become two packages, so every def in each has to get a unique
// name inside a flat namespace. The rule:
//
//   drop the module prefix   app.bsky.feed.defs#postView  ->  feed.defs#postView
//   drop a trailing `defs`                                ->  feed#postView
//   pascal-case and concatenate                           ->  FeedPostView
//
// Dropping `defs` is what keeps the common case readable, and dropping only a
// TRAILING one is what keeps it unambiguous. The two `#viewerState` defs --
// `app.bsky.actor.defs` and `app.bsky.feed.defs`, entirely different shapes --
// become `ActorViewerState` and `FeedViewerState`, which is exactly the
// collision rsky walked into by reusing one Rust type for both.
//
// Collisions are a hard failure rather than a suffix. A generated name that
// silently became `FeedPostView2` would compile and be wrong for whoever reads
// it.

///|
/// Which generated package a Lexicon belongs to, and what a reference to it
/// looks like from elsewhere.
pub(all) struct Namespace {
  /// `app.bsky`
  prefix : String
  /// `app_bsky` -- the package directory and its `@alias`.
  package_name : String
} derive(Eq, Debug)

///|
pub let namespaces : Array[Namespace] = [
  // com.atproto first: it references nothing in app.bsky, so it can be
  // generated and checked on its own.
  { prefix: "com.atproto", package_name: "com_atproto" },
  { prefix: "app.bsky", package_name: "app_bsky" },
]

///|
pub fn namespace_of(nsid : String) -> Namespace? {
  for ns in namespaces {
    if nsid.has_prefix(ns.prefix + ".") {
      return Some(ns)
    }
  }
  None
}

///|
/// The MoonBit type name for a def.
///
/// `main` contributes nothing, so `com.atproto.repo.strongRef#main` is
/// `RepoStrongRef` rather than `RepoStrongRefMain`.
pub fn type_name(nsid : String, def_name : String) -> String {
  let segments = nsid.split(".").collect()
  let out = StringBuilder::new()
  // Skip the two-segment module prefix.
  let mut i = 2
  while i < segments.length() {
    let segment = segments[i].to_owned()
    // Only a TRAILING `defs` is dropped: `com.atproto.repo.defs` loses it,
    // and a hypothetical `x.y.defs.thing` would not.
    let is_trailing_defs = segment == "defs" && i == segments.length() - 1
    if !is_trailing_defs {
      out.write_string(pascal_case(segment))
    }
    i = i + 1
  }
  if def_name != "main" {
    out.write_string(pascal_case(def_name))
  }
  out.to_string()
}

///|
/// `getTimeline` -> `GetTimeline`, `strong_ref` -> `StrongRef`,
/// `record-key` -> `RecordKey`.
///
/// Only the FIRST character is forced upper; the rest is left alone, so
/// `fooBarV2` keeps its capitals and does not become `Foobarv2`.
pub fn pascal_case(text : String) -> String {
  let out = StringBuilder::new(size_hint=text.length())
  let mut upper_next = true
  for c in text.iter() {
    if c == '-' || c == '_' || c == '.' {
      upper_next = true
    } else if upper_next {
      out.write_char(to_upper(c))
      upper_next = false
    } else {
      out.write_char(c)
    }
  }
  out.to_string()
}

///|
/// A Lexicon enum value as a MoonBit variant name.
///
/// Enum values are wire strings, not identifiers: `com.atproto.label.defs`
/// alone has `!hide`, `!warn`, `!no-unauthenticated` and `graphic-media`. Every
/// run of non-alphanumerics is a word boundary, and a name that would start
/// with a digit gets a `V`.
///
/// The wire spelling is kept separately, so nothing about this is lossy -- the
/// generated `to_string` returns the original.
pub fn variant_ident(value : String) -> String {
  let out = StringBuilder::new(size_hint=value.length())
  let mut upper_next = true
  for c in value.iter() {
    let alnum = (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9')
    if !alnum {
      upper_next = true
    } else if upper_next {
      out.write_char(to_upper(c))
      upper_next = false
    } else {
      out.write_char(c)
    }
  }
  let text = out.to_string()
  if text.length() == 0 {
    "Empty"
  } else if text[0].to_int() >= '0'.to_int() && text[0].to_int() <= '9'.to_int() {
    "V" + text
  } else {
    text
  }
}

///|
/// `createdAt` -> `created_at`, `didDoc` -> `did_doc`.
///
/// Runs of capitals stay together, so `getUploadURLExternal` becomes
/// `get_upload_url_external` rather than `get_upload_u_r_l_external`.
pub fn snake_case(text : String) -> String {
  let chars = text.iter().collect()
  let out = StringBuilder::new(size_hint=text.length() + 4)
  for i = 0; i < chars.length(); i = i + 1 {
    let c = chars[i]
    if c == '-' || c == '.' {
      out.write_char('_')
      continue
    }
    if is_upper(c) {
      // A boundary before a capital, unless it is the first character or part
      // of a run -- and a boundary at the END of a run, where the next
      // character is lower-case and so starts a new word.
      let previous_was_lower = i > 0 &&
        !is_upper(chars[i - 1]) &&
        chars[i - 1] != '_'
      let ends_a_run = i > 0 &&
        is_upper(chars[i - 1]) &&
        i + 1 < chars.length() &&
        !is_upper(chars[i + 1])
      if previous_was_lower || ends_a_run {
        out.write_char('_')
      }
      out.write_char(to_lower(c))
    } else {
      out.write_char(c)
    }
  }
  let result = out.to_string()
  if is_reserved(result) {
    result + "_"
  } else {
    result
  }
}

///|
/// `com.atproto.repo.createRecord` -> `repo_create_record`, the method name on
/// `Client`. The module prefix goes, because a client is not going to have two
/// `createRecord`s.
pub fn method_name(nsid : String) -> String {
  let segments = nsid.split(".").collect()
  let out = StringBuilder::new()
  let mut i = 2
  while i < segments.length() {
    if i > 2 {
      out.write_char('_')
    }
    out.write_string(snake_case(segments[i].to_owned()))
    i = i + 1
  }
  out.to_string()
}

///|
/// Words MoonBit reserves, or warns about reserving. Anything here gets a
/// trailing underscore, the same convention the hand-written code uses for
/// `http_method` and `type_`.
pub fn is_reserved(word : String) -> Bool {
  match word {
    "type"
    | "method"
    | "local"
    | "match"
    | "if"
    | "else"
    | "while"
    | "for"
    | "in"
    | "let"
    | "mut"
    | "fn"
    | "struct"
    | "enum"
    | "trait"
    | "impl"
    | "return"
    | "break"
    | "continue"
    | "as"
    | "is"
    | "pub"
    | "priv"
    | "test"
    | "raise"
    | "try"
    | "catch"
    | "guard"
    | "loop"
    | "async"
    | "const"
    | "with"
    | "using"
    | "import"
    | "true"
    | "false"
    | "self"
    | "and"
    | "or"
    | "not"
    | "extern"
    | "typealias"
    | "traitalias"
    | "fnalias"
    | "defer"
    | "unsafe"
    | "ref"
    | "include"
    | "init"
    | "main"
    | "derive"
    | "then"
    | "when"
    | "where" => true
    _ => false
  }
}

///|
fn is_upper(c : Char) -> Bool {
  c >= 'A' && c <= 'Z'
}

///|
fn to_lower(c : Char) -> Char {
  if is_upper(c) {
    (c.to_int() + 32).unsafe_to_char()
  } else {
    c
  }
}

///|
fn to_upper(c : Char) -> Char {
  if c >= 'a' && c <= 'z' {
    (c.to_int() - 32).unsafe_to_char()
  } else {
    c
  }
}

///|
/// The file a def's code goes in: `app/bsky/feed/defs.json` becomes
/// `feed_defs.mbt`, so the generated tree still mirrors the NSID tree and a
/// reader can find the schema a type came from.
pub fn file_name(nsid : String) -> String {
  let segments = nsid.split(".").collect()
  let out = StringBuilder::new()
  let mut i = 2
  while i < segments.length() {
    if i > 2 {
      out.write_char('_')
    }
    out.write_string(snake_case(segments[i].to_owned()))
    i = i + 1
  }
  out.to_string() + ".mbt"
}
