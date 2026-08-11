#!/usr/bin/env bash
#
# Regenerate atproto/lex/ from ext/lexicons/.
#
#   ext/scripts/gen.sh           rewrite the generated tree
#   ext/scripts/gen.sh --check   fail if the tree is not what the generator
#                                would produce right now
#
# Both paths run `moon fmt` afterwards, so the comparison is between formatted
# files and a change to moon's formatting conventions is not reported as
# generator drift.
set -euo pipefail

HERE=$(cd "$(dirname "$0")/../.." && pwd)
LEXICONS="$HERE/ext/lexicons"
TARGET="$HERE/atproto/lex"
CLIENT="$HERE/atproto/client"

regenerate() {
    # Into a temp directory, then swapped into place.
    #
    # Not `rm -rf "$TARGET"` first, tempting as that is: `ext/test/generated`
    # imports the generated packages, so deleting them makes the `ext` module
    # unresolvable and `moon run` cannot start. The generator would be unable to
    # rebuild the tree it had just removed.
    #
    # The swap still deletes: a lexicon dropped upstream must take its generated
    # file with it, or the tree keeps a type for a schema that no longer exists
    # and the next `--check` passes while being wrong.
    local staging
    staging=$(mktemp -d)
    trap 'rm -rf "$staging"' RETURN
    # The generated call files sit ALONGSIDE hand-written ones in
    # atproto/client, so they are removed by name rather than by directory.
    rm -f "$CLIENT"/generated_*.mbt
    (cd "$HERE/ext" && moon run --target native tools/gen_lex -- "$LEXICONS" "$staging" "$CLIENT")
    rm -rf "$TARGET"
    mv "$staging" "$TARGET"
    # Format AND regenerate the interfaces. `moon info` writes a
    # `pkg.generated.mbti` per package, and the swap above deleted the generated
    # packages' along with everything else -- so without this, `just gen` leaves
    # a tree that `just info-check` then reports as drift.
    (cd "$HERE" && moon fmt >/dev/null && moon info --target all >/dev/null)
}

if [ "${1-}" = "--check" ]; then
    if ! git -C "$HERE" diff --quiet -- "$TARGET" "$CLIENT"; then
        echo "gen-check needs a clean generated tree: it compares against HEAD" >&2
        exit 1
    fi
    regenerate
    if git -C "$HERE" diff --exit-code --stat -- "$TARGET" "$CLIENT"; then
        echo "atproto/lex is current"
    else
        echo "" >&2
        echo "atproto/lex is stale. Run: just gen" >&2
        exit 1
    fi
else
    regenerate
    echo "wrote $TARGET"
fi
