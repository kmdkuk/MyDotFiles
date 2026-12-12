#!/usr/bin/env bash
# Verify that bin/install-tools pins aqua-installer to the commit of the release
# named in the trailing comment. Renovate updates both together.
set -euo pipefail

file="$(cd "$(dirname "$0")/.." && pwd)/bin/install-tools"
pattern='https://raw\.githubusercontent\.com/aquaproj/aqua-installer/[0-9a-f]{40}/aqua-installer # v[0-9]+\.[0-9]+\.[0-9]+$'
pin="$(grep -oE "$pattern" "$file" | head -1 || true)"

if [ -z "$pin" ]; then
    echo "ERROR: $file must pin aqua-installer as '.../<commit sha>/aqua-installer # vX.Y.Z'" >&2
    exit 1
fi

sha="$(echo "$pin" | grep -oE '[0-9a-f]{40}')"
tag="${pin##*# }"
# The peeled ref (^{}) sorts last and is the commit of an annotated tag.
commit="$(git ls-remote https://github.com/aquaproj/aqua-installer "refs/tags/$tag" "refs/tags/$tag^{}" | tail -1 | cut -f1)"

if [ "$sha" != "$commit" ]; then
    echo "ERROR: aqua-installer pin does not match the tag" >&2
    echo "  tag:    $tag" >&2
    echo "  pinned: $sha" >&2
    echo "  actual: ${commit:-tag not found}" >&2
    exit 1
fi
echo "OK: aqua-installer is pinned to the commit of $tag"
