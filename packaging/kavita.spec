%global debug_package %{nil}
%global __os_install_post %{nil}
Name:           kavita
Version:        %{kavita_version}
Release:        %{kavita_release}
Summary:        Self-hosted digital library and reading server
License:        GPL-3.0-only
URL:            https://github.com/Kareadita/Kavita
Source0:        kavita-payload.tar.gz
Source1:        kavita.service
Source2:        kavita-prepare
Source3:        LICENSE
ExclusiveArch:  x86_64 aarch64
AutoReqProv:    no
Requires:       glibc, libgcc, libstdc++, openssl-libs, libicu, zlib, krb5-libs, libatomic
Requires:       systemd
Requires(pre):  shadow-utils
Requires(post): systemd
Requires(preun): systemd

%description
Native RPM distribution of Kavita, a self-hosted reading server.
The package contains a self-contained .NET application and web interface.

%prep
%setup -q -c

%build

%install
install -d %{buildroot}/usr/lib/kavita
cp -a . %{buildroot}/usr/lib/kavita/
# Never install an upstream config directory or overwrite actual user data.
rm -rf %{buildroot}/usr/lib/kavita/config
ln -s /var/lib/kavita/config %{buildroot}/usr/lib/kavita/config
chmod 0755 %{buildroot}/usr/lib/kavita/Kavita %{buildroot}/usr/lib/kavita/kepubify
install -D -m 0644 %{SOURCE1} %{buildroot}/usr/lib/systemd/system/kavita.service
install -D -m 0755 %{SOURCE2} %{buildroot}/usr/lib/kavita/kavita-prepare
install -D -m 0644 %{SOURCE3} %{buildroot}%{_licensedir}/%{name}/LICENSE

%pre
getent group kavita >/dev/null || groupadd -r kavita
getent passwd kavita >/dev/null || useradd -r -g kavita -d /var/lib/kavita -s /sbin/nologin -c "Kavita service" kavita

%post
if [ -d /run/systemd/system ]; then
    systemctl daemon-reload || :
    if [ "$1" -eq 1 ]; then
        systemctl enable --now kavita.service ||
            echo "Kavita installed. Check systemctl status kavita.service before use." >&2
    fi
elif [ "$1" -eq 1 ]; then
    # Offline installs can enable the unit for the next boot.
    systemctl --root=/ enable kavita.service ||
        echo "Could not enable Kavita. Run systemctl enable --now kavita.service after boot." >&2
fi

%preun
if [ "$1" -eq 0 ]; then
    systemctl disable --now kavita.service >/dev/null 2>&1 || :
fi

%postun
systemctl daemon-reload >/dev/null 2>&1 || :

%files
%license %{_licensedir}/%{name}/LICENSE
/usr/lib/kavita
/usr/lib/systemd/system/kavita.service
