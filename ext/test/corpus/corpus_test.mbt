// Every vendored Lexicon, parsed.
//
// This is the test that decides whether `@lexicon` is finished. A parser that
// handles two documents I chose is a parser that handles the shapes I thought
// of; 253 that somebody else wrote is a different claim, and it is the one the
// generator depends on -- a document this cannot read is a type that cannot be
// generated.
//
// It also counts what it found. The counts are asserted rather than printed,
// because a re-vendor that silently halved the corpus would otherwise still
// pass.

///|
/// `moon test` may be invoked from anywhere in the workspace, so the fixtures
/// are probed for rather than assumed. Aborting names the fix, which beats a
/// file-not-found on a path the reader has to reconstruct.
fn lexicons_root() -> String {
  for
    prefix in ["ext/lexicons/", "lexicons/", "../lexicons/", "../../lexicons/"] {
    if @fs.path_exists(prefix + "VENDOR.md") {
      return prefix
    }
  }
  abort(
    "could not find ext/lexicons/VENDOR.md; run ext/scripts/vendor-lexicons.sh",
  )
}

///|
/// Every `.json` under the root, depth-first, sorted so a failure names the
/// same file on every machine.
fn all_lexicon_paths() -> Array[String] raise Error {
  let out = []
  let stack = [lexicons_root()]
  while stack.pop() is Some(dir) {
    let names = @fs.read_dir(dir).to_owned()
    names.sort()
    for name in names {
      let path = dir + name
      if @fs.is_dir(path) {
        stack.push(path + "/")
      } else if name.has_suffix(".json") {
        out.push(path)
      }
    }
  }
  out.sort()
  out
}

///|
test "every vendored lexicon parses" {
  let paths = all_lexicon_paths()
  // If this ever reads zero, the probe found an empty directory and every
  // assertion below would vacuously pass.
  assert_eq(paths.length(), 253)
  for path in paths {
    let text = @fs.read_file_to_string(path)
    let _ = @lexicon.parse_document(text) catch { e => fail("\{path}: \{e}") }
  }
}

///|
/// The document's `id` must match where it sits on disk, because that is how
/// the generator will resolve a cross-document `ref` -- `app.bsky.feed.post`
/// has to be findable at `app/bsky/feed/post.json` without opening it.
test "every lexicon's id matches its path" {
  let root = lexicons_root()
  for path in all_lexicon_paths() {
    let doc = @lexicon.parse_document(@fs.read_file_to_string(path))
    let relative = path[root.length():].to_owned()
    let expected = relative[:relative.length() - 5]
      .to_owned()
      .replace_all(old="/", new=".")
    assert_eq(doc.id.to_string(), expected, msg=path)
  }
}

///|
/// The shape of the corpus, asserted so a re-vendor that changed it says so.
/// These numbers are what the plan's scope estimates were built on.
test "the corpus is the shape the generator expects" {
  let mut records = 0
  let mut queries = 0
  let mut procedures = 0
  let mut subscriptions = 0
  let mut tokens = 0
  let mut objects = 0
  let mut permission_sets = 0
  let mut defs = 0
  for path in all_lexicon_paths() {
    let doc = @lexicon.parse_document(@fs.read_file_to_string(path))
    for entry in doc.defs {
      defs = defs + 1
      match entry.1 {
        Record(..) => records = records + 1
        Query(_) => queries = queries + 1
        Procedure(_) => procedures = procedures + 1
        Subscription(..) => subscriptions = subscriptions + 1
        Token(..) => tokens = tokens + 1
        Object(_) => objects = objects + 1
        PermissionSet(_) => permission_sets = permission_sets + 1
        _ => ()
      }
    }
  }
  assert_eq(defs, 466)
  assert_eq(records, 18)
  assert_eq(queries, 123)
  assert_eq(procedures, 74)
  assert_eq(subscriptions, 2)
  assert_eq(tokens, 25)
  assert_eq(objects, 205)
  assert_eq(permission_sets, 9)
  // 199 endpoints is the client surface the generator has to cover.
  assert_eq(queries + procedures + subscriptions, 199)
}

///|
/// Every `ref` and every union member must resolve to a def that exists. This
/// is the check that would catch a partial vendor -- copying `app.bsky` without
/// `com.atproto` leaves 100-odd dangling refs, and the generator would fail far
/// less legibly.
test "every ref resolves" {
  let docs : Map[String, @lexicon.LexiconDoc] = Map([])
  for path in all_lexicon_paths() {
    let doc = @lexicon.parse_document(@fs.read_file_to_string(path))
    docs[doc.id.to_string()] = doc
  }
  let dangling = []
  for id, doc in docs {
    for entry in doc.defs {
      check_refs(docs, id, entry.1, "\{id}#\{entry.0}", dangling)
    }
  }
  if dangling.length() > 0 {
    fail("\{dangling.length()} unresolved refs, first: \{dangling[0]}")
  }
}

///|
/// Walks a def and records any ref that names nothing.
///
/// The three spellings, all of which appear in the corpus: `#name` is local,
/// `nsid` is another document's `main`, and `nsid#name` is a named def in
/// another document.
fn check_refs(
  docs : Map[String, @lexicon.LexiconDoc],
  current : String,
  type_ : @lexicon.LexType,
  where_ : String,
  dangling : Array[String],
) -> Unit {
  match type_ {
    Ref(target) => note_missing(docs, current, target, where_, dangling)
    Union(refs~, ..) =>
      for target in refs {
        note_missing(docs, current, target, where_, dangling)
      }
    Object(object) =>
      for property in object.properties {
        check_refs(
          docs,
          current,
          property.1,
          "\{where_}.\{property.0}",
          dangling,
        )
      }
    Array_(array) =>
      check_refs(docs, current, array.items, "\{where_}[]", dangling)
    Record(record~, ..) =>
      for property in record.properties {
        check_refs(
          docs,
          current,
          property.1,
          "\{where_}.\{property.0}",
          dangling,
        )
      }
    Query(proc) | Procedure(proc) => {
      if proc.parameters is Some(params) {
        check_refs(
          docs,
          current,
          Object(params),
          "\{where_}.parameters",
          dangling,
        )
      }
      if proc.input is Some(input) && input.schema is Some(schema) {
        check_refs(docs, current, schema, "\{where_}.input", dangling)
      }
      if proc.output is Some(output) && output.schema is Some(schema) {
        check_refs(docs, current, schema, "\{where_}.output", dangling)
      }
    }
    Subscription(parameters~, message~, ..) => {
      if parameters is Some(params) {
        check_refs(
          docs,
          current,
          Object(params),
          "\{where_}.parameters",
          dangling,
        )
      }
      if message is Some(schema) {
        check_refs(docs, current, schema, "\{where_}.message", dangling)
      }
    }
    _ => ()
  }
}

///|
fn note_missing(
  docs : Map[String, @lexicon.LexiconDoc],
  current : String,
  target : String,
  where_ : String,
  dangling : Array[String],
) -> Unit {
  let (document_id, def_name) = if target.has_prefix("#") {
    (current, target[1:].to_owned())
  } else {
    match target.split_once("#") {
      Some((id, name)) => (id.to_owned(), name.to_owned())
      None => (target, "main")
    }
  }
  match docs.get(document_id) {
    Some(doc) =>
      if doc.def_named(def_name) is None {
        dangling.push("\{where_} -> \{target} (no def `\{def_name}`)")
      }
    None =>
      dangling.push("\{where_} -> \{target} (no document `\{document_id}`)")
  }
}
