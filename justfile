# Task runner for marianoguerra/atproto.
#
# `moon test` covers the whole workspace from any directory, but `moon check`
# does NOT recurse into every workspace member -- so each module is checked in
# its own directory. Checking only from the root would silently skip two thirds
# of the repository.

default: check test

# Everything CI runs, in the order CI runs it.
ci: fmt-check gen-check check backends test info-check

check:
    cd atproto && moon check --deny-warn
    cd http && moon check --deny-warn --target native
    cd ext && moon check --deny-warn --target native

# The library must build on every backend, and it can only do so for as long as
# it depends on nothing outside moonbitlang/core. This is the gate on that rule.
# `http` and `ext` are native-only by design and are not checked here.
backends:
    cd atproto && moon check --target wasm
    cd atproto && moon check --target wasm-gc
    cd atproto && moon check --target js
    cd atproto && moon check --target native

# wasm skips the native-only packages; the native run picks them up.
test:
    moon test
    moon test --target native

fmt:
    moon fmt
    moon info --target all

# Both of these compare the working tree against HEAD, so they can only be
# meaningful on a clean tree -- otherwise they report your own uncommitted work
# as drift. Saying so beats a mystifying `git diff --exit-code` failure.
fmt-check:
    @git diff --quiet || { echo "fmt-check needs a clean tree: it compares against HEAD"; exit 1; }
    moon fmt
    git diff --exit-code

# A stale .mbti is an unreviewed public-API change.
info-check:
    @git diff --quiet || { echo "info-check needs a clean tree: it compares against HEAD"; exit 1; }
    moon info --target all
    git diff --exit-code

# Regenerate atproto/lex/ from ext/lexicons/.
gen:
    ext/scripts/gen.sh

# A stale generated tree is an unreviewed schema change.
gen-check:
    ext/scripts/gen.sh --check

# Re-vendor the lexicons from a local clone of bluesky-social/atproto.
vendor clone:
    ext/scripts/vendor-lexicons.sh {{clone}}

clean:
    moon clean
