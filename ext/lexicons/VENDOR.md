# Vendored Lexicons

The input to `ext/tools/gen_lex`. Copied unmodified; do not edit them here.

| | |
| --- | --- |
| Upstream | https://github.com/bluesky-social/atproto |
| Path | `lexicons/` |
| Commit | `bd32a32d7103258cdcfd470e9434611ac8f6349b` |
| Dated | 2026-08-10 |
| Licence | MIT / Apache-2.0 (dual) |
| Files | 253 |

## What is here, and what is not

`com.atproto.*` and `app.bsky.*`, which is the surface a normal client needs.
Deliberately absent:

- `tools.ozone.*` — the moderation console's API. A different product.
- `chat.bsky.*` — direct messages.
- `site.standard.*`, `internal.bsky.*`, `com.germnetwork.*` — third-party and
  internal namespaces that happen to live in the same directory upstream.

Adding a namespace is a matter of copying it in and re-running `just gen`; the
generator has no list of its own.

## Re-vendoring

```sh
ext/scripts/vendor-lexicons.sh /path/to/bluesky-social/atproto
```

The script refreshes the files and the commit line above together, so this table
cannot drift from what is actually in the directory.
