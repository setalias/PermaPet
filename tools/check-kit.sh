#!/bin/sh
# For addons that ship the kit: copy this file into the addon's tools/ and run it in CI. It checks
# that Libs/LibStub and Libs/ForeverKit are an exact copy of setalias/ForeverKit at the commit
# named in Libs/ForeverKit/SOURCE. The kit is never edited in an addon: change it in ForeverKit,
# then run its tools/sync-to.sh.
# Usage (from the addon): tools/check-kit.sh
set -eu
cd "$(dirname "$0")/.."
SHA=$(cat Libs/ForeverKit/SOURCE)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
git init -q "$TMP"
git -C "$TMP" fetch -q --depth 1 https://github.com/setalias/ForeverKit.git "$SHA"
git -C "$TMP" checkout -q FETCH_HEAD
status=0
diff -r "$TMP/LibStub" Libs/LibStub || status=1
diff -r "$TMP/media" Libs/ForeverKit/media || status=1
for f in "$TMP"/*.lua; do
  cmp "$f" "Libs/ForeverKit/$(basename "$f")" || status=1
done
for f in Libs/ForeverKit/*.lua; do
  [ -f "$TMP/$(basename "$f")" ] || { echo "$f is not in ForeverKit $SHA" >&2; status=1; }
done
if [ "$status" -ne 0 ]; then
  echo "Libs/ForeverKit differs from ForeverKit $SHA: run tools/sync-to.sh in ForeverKit" >&2
  exit 1
fi
echo "check-kit: Libs/ForeverKit matches ForeverKit ${SHA}"
