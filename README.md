# Install Kavita with DNF

These are unofficial Kavita RPM packages that target Red Hat Enterprise Linux, Fedora, Rocky Linux, and other RPM-based distributions on x86_64 and aarch64 (ARM64).

## Choose a repository

Use **stable** for a fresh installation. For experimental builds, follow the [nightly installation instructions](https://rpm.321st.dev/#nightly) instead. Keep only one Kavita repository enabled.

## Install stable

```bash
curl --fail --location -o kavita-stable.repo https://rpm.321st.dev/kavita/kavita-stable.repo &&
sudo install -m 0644 kavita-stable.repo /etc/yum.repos.d/kavita-stable.repo
```

DNF fetches the signing key automatically. If prompted to import it, accept only if the fingerprint matches the [published fingerprint](https://github.com/earth4s/KavitaRPM/blob/rpm-builds/keys/FINGERPRINT).

```bash
sudo dnf --refresh install kavita
```

## Verify the installation

```bash
rpm -q kavita
systemctl is-enabled kavita.service
systemctl is-active kavita.service
```

If the service is disabled or inactive after installation, enable and start it with `sudo systemctl enable --now kavita.service`.
