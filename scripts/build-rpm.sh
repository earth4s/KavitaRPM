#!/usr/bin/env bash
set -euo pipefail
channel=${1:?stable or nightly}
root=$(cd "$(dirname "$0")/.." && pwd)
out="${2:-$root/out}"
mkdir -p "$out"
out=$(realpath "$out")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
[[ "$channel" == stable || "$channel" == nightly ]]
export GH_TOKEN="${GH_TOKEN:?}"
packaging_release=2
if [[ "$channel" == stable ]]; then
  requested_tag=${3:-}
  if [[ -n $requested_tag ]]; then
    [[ $requested_tag =~ ^v[0-9]+(\.[0-9]+){1,3}$ ]]
    endpoint="repos/Kareadita/Kavita/releases/tags/$requested_tag"
  else
    endpoint=repos/Kareadita/Kavita/releases/latest
  fi
  gh api "$endpoint" > "$work/release.json"
  jq -e '.draft == false and .prerelease == false and (.published_at | type == "string")' "$work/release.json" >/dev/null
  upstream_tag=$(jq -er '.tag_name | select(test("^v[0-9]+(\\.[0-9]+){1,3}$"))' "$work/release.json")
  [[ -z $requested_tag || $upstream_tag == "$requested_tag" ]]
  version=${upstream_tag#v}
  source_url="https://github.com/Kareadita/Kavita/tree/$upstream_tag"
  release=$packaging_release
  release_tag="rpm-stable-$upstream_tag-$release"
else
  source_dir=$(realpath "${3:?nightly source checkout}")
  source_sha=$(git -C "$source_dir" rev-parse HEAD)
  version=$(python3 - "$source_dir/Kavita.Common/Kavita.Common.csproj" <<'PY'
import re, sys, xml.etree.ElementTree as ET
v = ET.parse(sys.argv[1]).findtext('.//AssemblyVersion')
assert v and re.fullmatch(r'[0-9]+(?:\.[0-9]+){1,3}', v)
print(v)
PY
)
  source_url="https://github.com/Kareadita/Kavita/tree/$source_sha"
  # RPM release sorts below the stable release for the same version.
  release="0.nightly.$(git -C "$source_dir" show -s --format=%ct HEAD).g${source_sha:0:12}.$packaging_release"
  release_tag="rpm-nightly-$source_sha-$packaging_release"
  (cd "$source_dir/UI/Web" && npm ci --legacy-peer-deps && npm run prod)
  rm -rf "$source_dir/Kavita.Server/wwwroot"
  mkdir -p "$source_dir/Kavita.Server/wwwroot"
  cp -a "$source_dir/UI/Web/dist/browser/." "$source_dir/Kavita.Server/wwwroot/"
  (cd "$source_dir" && dotnet test --verbosity minimal --filter 'Category!=Integration')
fi
# Normalize versions to four numeric components for consistent stable/nightly ordering.
while [[ $(awk -F. '{print NF}' <<< "$version") -lt 4 ]]; do version="$version.0"; done
printf '%s\n' "$release_tag" > "$out/release-tag"
printf '%s\n' "$source_url" > "$out/source-url"
printf '%s\n' "$channel" > "$out/channel"
for arch in x86_64 aarch64; do
  case "$arch" in
    x86_64) rid=linux-x64; kepub=kepubify-linux-64bit; kepub_hash=cb77fe364f780feea8de4586600f7160c7516586c21d9a80b1504c6630389069 ;;
    aarch64) rid=linux-arm64; kepub=kepubify-linux-arm64; kepub_hash=6d6b44725f3161f3fa9f364c3c7cabd810a67e90420e18c84fe9f366c80d6782 ;;
  esac
  top="$work/$arch"
  mkdir -p "$top"/{BUILD,BUILDROOT,RPMS,SOURCES,SPECS,SRPMS,payload}
  if [[ "$channel" == stable ]]; then
    asset="kavita-$rid.tar.gz"
    digest=$(jq -er --arg asset "$asset" '.assets[] | select(.name == $asset) | .digest | select(test("^sha256:[a-f0-9]{64}$"))' "$work/release.json")
    gh release download "$upstream_tag" -R Kareadita/Kavita -p "$asset" -D "$top"
    echo "${digest#sha256:}  $top/$asset" | sha256sum -c -
    python3 - "$top/$asset" "$top/extracted" <<'PY'
import sys, tarfile, pathlib
dest = pathlib.Path(sys.argv[2]); dest.mkdir()
with tarfile.open(sys.argv[1]) as archive:
    archive.extractall(dest, filter='data')
PY
    mapfile -d '' executables < <(find "$top/extracted" -type f -name Kavita -print0)
    [[ ${#executables[@]} -eq 1 ]]
    cp -a "$(dirname "${executables[0]}")/." "$top/payload/"
  else
    (cd "$source_dir" && dotnet publish Kavita.Server/Kavita.Server.csproj -c Release -r "$rid" --self-contained true -o "$top/payload")
    mv "$top/payload/Kavita.Server" "$top/payload/Kavita"
    cp "$source_dir/Kavita.Server/config/appsettings.json" "$top/payload/appsettings-init.json"
    cp "$source_dir/LICENSE" "$top/payload/LICENSE.txt"
    curl --fail --location --retry 3 --proto '=https' -o "$top/payload/kepubify" "https://github.com/pgaskin/kepubify/releases/download/v5.0.0/$kepub"
    echo "$kepub_hash  $top/payload/kepubify" | sha256sum -c -
    chmod +x "$top/payload/kepubify"
    rm -rf "$top/payload"/{BuildHost-net472,BuildHost-netcore,bin}
  fi
  test -f "$top/payload/appsettings-init.json"
  test -f "$top/payload/kepubify"
  test -d "$top/payload/wwwroot"
  case "$arch" in
    x86_64) readelf -h "$top/payload/Kavita" | grep -Eq 'Machine:.*X86-64' ;;
    aarch64) readelf -h "$top/payload/Kavita" | grep -Eq 'Machine:.*AArch64' ;;
  esac
  rm -rf "$top/payload/config"
  tar -czf "$top/SOURCES/kavita-payload.tar.gz" -C "$top/payload" .
  cp "$root/packaging/"{kavita.service,kavita-prepare} "$top/SOURCES/"
  cp "$root/LICENSE" "$top/SOURCES/LICENSE"
  rpmbuild -bb --target "$arch" --define "_topdir $top" --define "kavita_version $version" --define "kavita_release $release" "$root/packaging/kavita.spec"
  mapfile -t rpms < <(find "$top/RPMS" -type f -name '*.rpm')
  [[ ${#rpms[@]} -eq 1 ]]
  rpm -qp --queryformat '%{NAME} %{VERSION} %{RELEASE} %{ARCH}\n' "${rpms[0]}" | grep -Fx "kavita $version $release $arch"
  rpm -qpl "${rpms[0]}" > "$top/file-list"
  grep -Fx /usr/lib/kavita/Kavita "$top/file-list"
  grep -Fx /usr/lib/systemd/system/kavita.service "$top/file-list"
  if grep -Eq '^/var/lib/kavita(/|$)|^/usr/lib/kavita/config/' "$top/file-list"; then
    echo "Refusing to package persistent Kavita data" >&2
    exit 1
  fi
  cp "${rpms[0]}" "$out/"
done
