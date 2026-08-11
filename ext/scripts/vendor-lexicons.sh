#!/usr/bin/env bash
#
# Re-vendor ext/lexicons/ from a local clone of bluesky-social/atproto.
#
#   ext/scripts/vendor-lexicons.sh ~/src/bluesky-social/atproto
#
# Copies com.atproto and app.bsky, and rewrites the provenance table in
# VENDOR.md from the clone's actual HEAD -- so the recorded commit cannot drift
# from the files beside it, which is the whole point of doing this in a script
# rather than by hand.
set -euo pipefail

if [ $# -ne 1 ]; then
    echo "usage: $0 <path-to-atproto-clone>" >&2
    exit 2
fi

UPSTREAM=$(cd "$1" && pwd)
HERE=$(cd "$(dirname "$0")/.." && pwd)
DEST="$HERE/lexicons"

if [ ! -d "$UPSTREAM/lexicons/com/atproto" ]; then
    echo "$UPSTREAM does not look like a bluesky-social/atproto clone" >&2
    exit 1
fi

SHA=$(cd "$UPSTREAM" && git rev-parse HEAD)
DATE=$(cd "$UPSTREAM" && git log -1 --format=%cs)

# Removed rather than merged: a lexicon deleted upstream must disappear here
# too, or the generator keeps emitting a type for a schema that no longer
# exists.
rm -rf "$DEST/com" "$DEST/app"
(cd "$UPSTREAM/lexicons" && tar cf - com/atproto app/bsky) | (cd "$DEST" && tar xf -)

COUNT=$(find "$DEST" -name '*.json' | wc -l | tr -d ' ')

# Rewrite just the four rows that can go stale, leaving the prose alone.
tmp=$(mktemp)
sed -e "s#^| Commit |.*#| Commit | \`$SHA\` |#" \
    -e "s#^| Dated |.*#| Dated | $DATE |#" \
    -e "s#^| Files |.*#| Files | $COUNT |#" \
    "$DEST/VENDOR.md" > "$tmp"
mv "$tmp" "$DEST/VENDOR.md"

echo "vendored $COUNT lexicons from $SHA ($DATE)"
echo "now run: just gen"
