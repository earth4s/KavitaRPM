#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export PATH="$tmp:$PATH"
cat > "$tmp/gh" <<'SH'
#!/usr/bin/env bash
set -eu
[[ $# == 2 && $1 == api && $2 == repos/Kareadita/Kavita/releases/latest ]]
[[ ${API_FAIL:-0} == 0 ]] || exit 17
printf '%s\n' "$RELEASE"
SH
chmod +x "$tmp/gh"
echo https://github.com/Kareadita/Kavita/tree/v0.9.2 > "$tmp/source-url"
check() { bash "$root/scripts/check-upstream-release.sh" "$tmp/source-url"; }
release() {
  export RELEASE="{\"tag_name\":\"$1\",\"draft\":false,\"prerelease\":${2:-false},\"published_at\":\"2026-12-21T12:00:00Z\"}"
}
reject() {
  if check; then echo 'Unexpected success' >&2; exit 1; fi
}
for tag in v0.9.2 v0.9.2.0 v0.9.1.10; do
  release "$tag"
  result=$(check)
  [[ -z $result ]]
done
release v0.9.10
[[ $(check) == v0.9.10 ]]
API_FAIL=1 reject
release v0.9.3 true
reject
release v0.9.3-rc.1
reject
release v0.9.3
echo https://example.invalid/tree/v0.9.2 > "$tmp/source-url"
reject
rm "$tmp/source-url"
reject
echo 'Upstream Stable release gate checks passed'
