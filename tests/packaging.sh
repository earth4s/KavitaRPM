#!/usr/bin/env bash
# Run locally for the helper and service checks. CI also runs isolated RPM transactions.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
root=$tmp/root
app=$root/usr/lib/kavita
config=$root/var/lib/kavita/config
spec=packaging/kavita.spec
mkdir -p "$root" "$tmp/bin"

if [[ ${1:-} == --rpm ]]; then
  # RPM creates root-owned directories inside the temporary install root.
  trap 'sudo rm -rf -- "$root"; rm -rf -- "$tmp"' EXIT
  top=$tmp/build
  mkdir -p "$top"/{SOURCES,payload/config}
  cp packaging/{kavita.service,kavita-prepare} LICENSE "$top/SOURCES/"
  touch "$top/payload/"{Kavita,kepubify}
  echo upstream > "$top/payload/config/appsettings.json"
  install_fixture() {
    echo "defaults $1" > "$top/payload/appsettings-init.json"
    tar -czf "$top/SOURCES/kavita-payload.tar.gz" -C "$top/payload" .
    rpmbuild --quiet -bb --define "_topdir $top" --define "kavita_version 1.0" \
      --define "kavita_release $1" "$spec"
    # The service scriptlets are exercised separately with a recording systemctl.
    sudo rpm --root "$root" --nodeps --noscripts -U "$top"/RPMS/*/kavita-1.0-"$1".*.rpm
    [[ $(readlink "$app/config") == /var/lib/kavita/config ]]
    [[ $(<"$app/appsettings-init.json") == "defaults $1" ]]
    rpm -qp --qf '%{POSTIN}\n' "$top"/RPMS/*/kavita-1.0-"$1".*.rpm > "$tmp/post"
  }
  # The service's StateDirectory is created by systemd on a real host.
  mkdir -p "$root/var/lib/kavita"
  install_fixture 1
else
  mkdir -p "$app"
  cp packaging/kavita-prepare "$app/"
  echo 'defaults 1' > "$app/appsettings-init.json"
  sed -n '/^%post$/,/^%preun$/{ /^%/!p; }' "$spec" > "$tmp/post"
fi

prepare() {
  sed "s|/var/lib/kavita|$root&|g; s|/usr/lib/kavita|$root&|g" "$app/kavita-prepare" | bash
}
prepare
settings=$config/appsettings.json
[[ $(<"$settings") == "defaults 1" && $(stat -c %a "$settings") == 600 ]]
echo custom > "$settings"
mkdir "$config/backups"
echo database > "$config/kavita.db"
echo backup > "$config/backups/snapshot"
chmod 0700 "$config"
cp -a "$config" "$tmp/before"
if [[ ${1:-} == --rpm ]]; then
  install_fixture 2
  diff -r "$tmp/before" "$config"
else
  echo 'defaults 2' > "$app/appsettings-init.json"
fi
prepare
diff -r "$tmp/before" "$config"
[[ $(stat -c %a "$config") == 700 ]]
rm "$settings"
ln -s missing "$settings"
prepare
[[ $(readlink "$settings") == missing && ! -e $settings ]]
rm "$settings"
prepare
[[ $(<"$settings") == "defaults 2" ]]
echo 'Configuration preservation checks passed'

cat > "$tmp/bin/systemctl" <<'STUB'
#!/bin/sh
echo "$*" >> "$CALLS"
STUB
chmod +x "$tmp/bin/systemctl"
export CALLS=$tmp/calls
sed -i "s|/run/systemd/system|$tmp/live|g" "$tmp/post"
check_post() {
  : > "$CALLS"
  PATH="$tmp/bin:$PATH" sh "$tmp/post" "$1"
  [[ $(<"$CALLS") == "$2" ]]
}
check_post 1 '--root=/ enable kavita.service'
check_post 2 ''
mkdir "$tmp/live"
check_post 1 $'daemon-reload\nenable --now kavita.service'
check_post 2 'daemon-reload'
echo 'Fresh install and upgrade service checks passed'
