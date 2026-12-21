#!/usr/bin/env bash
# Print the newer official Stable tag, or nothing if already published.
# A missing/invalid publication marker or an API error fails closed.
set -euo pipefail
source_url=$(<"${1:?published Stable source-url file}")
prefix=https://github.com/Kareadita/Kavita/tree/
tag_pattern='^v[0-9]+(\.[0-9]+){1,3}$'
published=${source_url#"$prefix"}
[[ $source_url == "$prefix"* && $published =~ $tag_pattern ]] || {
  echo 'Invalid published Stable source marker' >&2
  exit 1
}
latest=$(gh api repos/Kareadita/Kavita/releases/latest |
  jq -er 'select(.draft == false and .prerelease == false and (.published_at | type == "string")) | .tag_name')
[[ $latest =~ $tag_pattern ]] || {
  echo 'Invalid upstream Stable release tag' >&2
  exit 1
}
python3 - "$published" "$latest" <<'PY'
import sys

def version(tag):
    parts = tuple(map(int, tag[1:].split(".")))
    return parts + (0,) * (4 - len(parts))

published, latest = sys.argv[1:]
if version(latest) > version(published):
    print(latest)
else:
    print(f"Upstream {latest} does not advance published Stable {published}.", file=sys.stderr)
PY
