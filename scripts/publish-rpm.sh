#!/usr/bin/env bash
set -euo pipefail
input=$(realpath "${1:?build artifacts directory}")
repo=$(realpath "${2:?rpm-builds checkout}")
channel=$(cat "$input/channel")
tag=$(cat "$input/release-tag")
source_url=$(cat "$input/source-url")
[[ "$channel" == stable || "$channel" == nightly ]]
[[ "$tag" =~ ^rpm-(stable|nightly)-[A-Za-z0-9.-]+$ ]]
[[ "$source_url" =~ ^https://github\.com/Kareadita/Kavita/tree/[A-Za-z0-9.-]+$ ]]
[[ "${GITHUB_REPOSITORY:?}" == earth4s/KavitaRPM ]]
[[ "${GITHUB_SHA:?}" =~ ^[0-9a-f]{40}$ ]]
[[ "${RPM_GPG_FINGERPRINT:?}" =~ ^[A-Fa-f0-9]{40}$ ]]
[[ -n "${RPM_GPG_PRIVATE_KEY:?Configure the RPM signing key first}" ]]
work=$(mktemp -d)
export GNUPGHOME="$work/gnupg"
mkdir -m 0700 "$GNUPGHOME"
trap 'gpgconf --kill all || :; rm -rf "$work"' EXIT
printf '%s\n' "$RPM_GPG_PRIVATE_KEY" | gpg --batch --import
unset RPM_GPG_PRIVATE_KEY
fingerprint=${RPM_GPG_FINGERPRINT^^}
gpg --batch --list-secret-keys "$fingerprint" >/dev/null
gpg --batch --armor --export "$fingerprint" > "$work/RPM-GPG-KEY-321st"
test -s "$work/RPM-GPG-KEY-321st"
mkdir -p "$work/rpmdb" "$work/rpms"
rpm --dbpath "$work/rpmdb" --import "$work/RPM-GPG-KEY-321st"
if gh release view "$tag" -R "$GITHUB_REPOSITORY" >/dev/null 2>&1; then
  # Never overwrite an existing signed release asset.
  gh release download "$tag" -R "$GITHUB_REPOSITORY" -p '*.rpm' -D "$work/rpms"
else
  cp "$input"/*.rpm "$work/rpms/"
  for rpmfile in "$work/rpms/"*.rpm; do
    rpmsign --define "_gpg_name $fingerprint" --define "__gpg /usr/bin/gpg" --addsign "$rpmfile"
  done
  for rpmfile in "$work/rpms/"*.rpm; do
    rpmkeys --dbpath "$work/rpmdb" --checksig "$rpmfile"
    rpmkeys --dbpath "$work/rpmdb" --checksig --verbose "$rpmfile" | grep -Ei 'Signature.*: OK'
  done
  flags=(--latest=false)
  if [[ "$channel" == nightly ]]; then flags+=(--prerelease); fi
  gh release create "$tag" "$work/rpms/"*.rpm -R "$GITHUB_REPOSITORY" --target "$GITHUB_SHA" "${flags[@]}" --title "Kavita RPM $tag" --notes "Unofficial signed RPMs. Upstream corresponding source: $source_url . Packaging source: https://github.com/$GITHUB_REPOSITORY/tree/$GITHUB_SHA ."
fi
for rpmfile in "$work/rpms/"*.rpm; do
  rpmkeys --dbpath "$work/rpmdb" --checksig "$rpmfile"
  # A digest-only result is insufficient: require a reported signature.
  rpmkeys --dbpath "$work/rpmdb" --checksig --verbose "$rpmfile" | grep -Ei 'Signature.*: OK'
done
mkdir -p "$repo/keys" "$repo/$channel"
# Do not silently replace the repository trust key.
if [[ -f "$repo/keys/RPM-GPG-KEY-321st" ]]; then
  cmp "$repo/keys/RPM-GPG-KEY-321st" "$work/RPM-GPG-KEY-321st"
fi
cp "$work/RPM-GPG-KEY-321st" "$repo/keys/"
printf '%s\n' "$fingerprint" > "$repo/keys/FINGERPRINT"

for arch in x86_64 aarch64; do
  mkdir -p "$work/$arch"
  mapfile -t files < <(find "$work/rpms" -maxdepth 1 -name "*.$arch.rpm")
  [[ ${#files[@]} -eq 1 ]]
  [[ $(rpm -qp --queryformat '%{NAME} %{ARCH}' "${files[0]}") == "kavita $arch" ]]
  cp "${files[0]}" "$work/$arch/"
  createrepo_c --compress-type gz --baseurl "https://github.com/$GITHUB_REPOSITORY/releases/download/$tag/" "$work/$arch"
  python3 - "$work/$arch/repodata" "https://github.com/$GITHUB_REPOSITORY/releases/download/$tag/" "$(basename "${files[0]}")" <<'PYMETA'
import gzip, pathlib, sys, xml.etree.ElementTree as ET
root = pathlib.Path(sys.argv[1])
ns = {'r': 'http://linux.duke.edu/metadata/repo', 'c': 'http://linux.duke.edu/metadata/common'}
repomd = ET.parse(root / 'repomd.xml')
loc = repomd.find(".//r:data[@type='primary']/r:location", ns)
assert loc is not None
primary = root / pathlib.Path(loc.attrib['href']).name
with gzip.open(primary, 'rb') as f:
    entry = ET.parse(f).find('.//c:location', ns)
assert entry is not None and entry.attrib.get('href') == sys.argv[3]
assert entry.attrib.get('{http://www.w3.org/XML/1998/namespace}base') == sys.argv[2]
PYMETA
  gpg --batch --yes --local-user "$fingerprint" --armor --detach-sign "$work/$arch/repodata/repomd.xml"
  mkdir -p "$repo/$channel/$arch"
  rm -rf "$repo/$channel/$arch/repodata"
  cp -a "$work/$arch/repodata" "$repo/$channel/$arch/"
done
printf '%s\n' "$tag" > "$repo/$channel/latest-release"
printf '%s\n' "$source_url" > "$repo/$channel/source-url"
enabled=0
[[ "$channel" == stable ]] && enabled=1
cat > "$repo/kavita-$channel.repo" <<REPO
[kavita-$channel]
name=321st Kavita $channel
baseurl=https://rpm.321st.dev/kavita/$channel/\$basearch/
enabled=$enabled
gpgcheck=1
repo_gpgcheck=1
gpgkey=https://rpm.321st.dev/kavita/keys/RPM-GPG-KEY-321st
sslverify=1
REPO
git -C "$repo" add -- keys "$channel" "kavita-$channel.repo"
if ! git -C "$repo" diff --cached --quiet; then
  git -C "$repo" -c user.name='github-actions[bot]' -c user.email='41898282+github-actions[bot]@users.noreply.github.com' commit -m "Publish $tag"
  git -C "$repo" push origin HEAD:rpm-builds
fi
