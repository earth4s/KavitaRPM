#!/usr/bin/env bash
set +x
set -euo pipefail
umask 077
export LC_ALL=C
die() { echo "Publication stopped. $*" >&2; exit 1; }
[[ ${GITHUB_REPOSITORY:-} == earth4s/KavitaRPM && ${GITHUB_REF:-} == refs/heads/Main ]] ||
  die "Signing is restricted to earth4s/KavitaRPM Main"
[[ ${GITHUB_SHA:-} =~ ^[0-9a-f]{40}$ ]]
# Do not pass the Actions secrets through to git, gh, rpm or other child processes.
secret=${RPM_GPG_PRIVATE_KEY:-}
passphrase=${RPM_GPG_PASSPHRASE:-}
unset RPM_GPG_PRIVATE_KEY RPM_GPG_PASSPHRASE
primary=${RPM_GPG_FINGERPRINT^^}
signer=${RPM_GPG_SUBKEY_FINGERPRINT^^}
PREVIOUS_SIGNER=${PREVIOUS_SIGNER:-}
scripts=$(cd "$(dirname "$0")" && pwd)
source "$scripts/signing.sh"
incoming=$(realpath "${1:?build artifacts directory}")
repo=$(realpath "${2:?rpm-builds checkout}")
test_only=false
if (( $# > 2 )); then
  [[ $# == 3 && $3 == --test-signing ]] || die "Invalid signing option"
  test_only=true
fi
work=$(mktemp -d)
export GNUPGHOME="$work/gnupg"
trap 'gpgconf --kill all || :; rm -rf "$work"' EXIT

# download-artifact v5 extracts a single match directly into the destination.
# Normalize it without moving the original files or trusting an arbitrary path.
if [[ -f $incoming/channel ]]; then
  [[ ! -e $incoming/rpm-stable && ! -e $incoming/rpm-nightly ]] || die "Mixed artifact layouts"
  single=$(<"$incoming/channel")
  [[ $single == stable || $single == nightly ]] || die "Invalid artifact channel"
  mkdir "$work/incoming"
  ln -s "$incoming" "$work/incoming/rpm-$single"
  incoming="$work/incoming"
fi
[[ -d $incoming/rpm-stable || -d $incoming/rpm-nightly ]] || die "No completed build artifacts"
case "${REQUESTED_CHANNEL:?}" in
  stable) [[ ! -e $incoming/rpm-nightly ]] || die "Unexpected nightly artifact" ;;
  nightly) [[ ! -e $incoming/rpm-stable ]] || die "Unexpected stable artifact" ;;
  both) ;;
  *) die "Invalid channel" ;;
esac
if $test_only; then
  unset GH_TOKEN GITHUB_TOKEN
  if [[ $REQUESTED_CHANNEL == both ]]; then
    [[ -d $incoming/rpm-stable && -d $incoming/rpm-nightly ]] || die "Signing test requires both requested builds"
  fi
  # Preserve rotation checks while keeping the published checkout untouched.
  mkdir "$work/preview"
  for entry in keys stable nightly; do
    if [[ -e $repo/$entry ]]; then cp -a "$repo/$entry" "$work/preview/"; fi
  done
  repo="$work/preview"
elif [[ $GITHUB_EVENT_NAME == schedule && -z $primary$signer$secret$passphrase &&
      ! -e $repo/keys && ! -e $repo/stable && ! -e $repo/nightly ]]; then
  echo "::notice::Builds are available as artifacts. Configure rpm-signing to start publishing."
  exit 0
fi
prepare_signer "$repo/keys"

prepare_channel() {
  local channel=$1 input=$incoming/rpm-$1 dir=$work/$1
  local tag source_url arch rpmfile files
  [[ $(<"$input/channel") == "$channel" ]]
  tag=$(<"$input/release-tag")
  source_url=$(<"$input/source-url")
  [[ $tag =~ ^rpm-$channel-[A-Za-z0-9.-]+$ ]]
  [[ $source_url =~ ^https://github\.com/Kareadita/Kavita/tree/[A-Za-z0-9.-]+$ ]]
  # Keyed tags permit a new signature over the same version without replacing assets.
  tag="$tag-key-$signer"
  mkdir -p "$dir/rpms"
  if ! $test_only && gh release view "$tag" -R "$GITHUB_REPOSITORY" >/dev/null 2>&1; then
    gh release download "$tag" -R "$GITHUB_REPOSITORY" -p '*.rpm' -D "$dir/rpms"
  else
    cp "$input"/*.rpm "$dir/rpms/"
    touch "$dir/new-release"
  fi
  files=("$dir/rpms/"*.rpm)
  [[ ${#files[@]} == 2 ]] || die "Expected two RPMs for $channel"
  for arch in x86_64 aarch64; do
    files=("$dir/rpms/"*."$arch".rpm)
    [[ ${#files[@]} == 1 && -f ${files[0]} ]]
    rpmfile=${files[0]}
    [[ $(basename "$rpmfile") =~ ^kavita-[A-Za-z0-9._+-]+\.rpm$ ]]
    [[ $(rpm --dbpath "$work/rpmdb" -qp --queryformat '%{NAME} %{ARCH}' "$rpmfile") == "kavita $arch" ]]
    if [[ -f $dir/new-release ]]; then
      rpmsign --define "_gpg_name $signer!" --define "__gpg /usr/bin/gpg" --addsign "$rpmfile"
    fi
    verify_package "$rpmfile"
    mkdir -p "$dir/$arch"
    cp "$rpmfile" "$dir/$arch/"
    createrepo_c --general-compress-type gz --baseurl "https://github.com/$GITHUB_REPOSITORY/releases/download/$tag/" "$dir/$arch"
    python3 - "$dir/$arch/repodata" "https://github.com/$GITHUB_REPOSITORY/releases/download/$tag/" "$(basename "$rpmfile")" <<'PYMETA'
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
    sign_metadata "$dir/$arch/repodata/repomd.xml"
    echo "Verified $channel $arch RPM and repomd.xml signatures"
    mkdir -p "$repo/$channel/$arch"
    rm -rf "$repo/$channel/$arch/repodata"
    cp -a "$dir/$arch/repodata" "$repo/$channel/$arch/"
  done
  printf '%s\n' "$tag" > "$repo/$channel/latest-release"
  printf '%s\n' "$source_url" > "$repo/$channel/source-url"
  local enabled=0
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
  if ! $test_only; then git -C "$repo" add -- keys "$channel" "kavita-$channel.repo"; fi
}

# Verify every package and repository signature before creating any public Release.
channels=()
for channel in stable nightly; do
  if [[ -d $incoming/rpm-$channel ]]; then
    prepare_channel "$channel"
    channels+=("$channel")
  fi
done
gpgconf --kill all
rm -rf "$GNUPGHOME"
if $test_only; then
  echo "Signing test passed for ${channels[*]}. No release or repository update."
  exit 0
fi
for channel in "${channels[@]}"; do
  [[ -f $work/$channel/new-release ]] || continue
  tag=$(<"$repo/$channel/latest-release")
  source_url=$(<"$repo/$channel/source-url")
  flags=(--latest=false)
  if [[ "$channel" == nightly ]]; then flags+=(--prerelease); fi
  gh release create "$tag" "$work/$channel/rpms/"*.rpm -R "$GITHUB_REPOSITORY" --target "$GITHUB_SHA" "${flags[@]}" \
    --title "Kavita RPM $tag" --notes "Unofficial signed RPMs. Signing subkey $signer under $primary. Upstream source $source_url . Packaging source https://github.com/$GITHUB_REPOSITORY/tree/$GITHUB_SHA ."
done
if ! git -C "$repo" diff --cached --quiet; then
  git -C "$repo" -c user.name='github-actions[bot]' -c user.email='41898282+github-actions[bot]@users.noreply.github.com' commit -m "Publish ${channels[*]} RPM metadata signed by $signer"
  git -C "$repo" push origin HEAD:rpm-builds
fi
