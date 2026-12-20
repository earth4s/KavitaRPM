# Install Kavita with DNF

These are unofficial Kavita RPM packages that target Red Hat Enterprise Linux, Fedora, Rocky Linux, and other RPM-based distributions on x86_64 and aarch64 (ARM64).

## Configure the stable repository

```bash
curl --fail --location -o kavita-stable.repo https://rpm.321st.dev/kavita/kavita-stable.repo &&
sudo install -m 0644 kavita-stable.repo /etc/yum.repos.d/kavita-stable.repo
```

## Install Kavita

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

## Grant read-only library access

For a local library with POSIX ACLs, replace `/mnt/library` with your media directory. Keep the media owned by a separate account and make sure `kavita` can traverse each parent directory. Review any existing ACLs first, as `setfacl` can recalculate their permission masks.

```bash
library=/mnt/library
sudo dnf install acl
sudo find "$library" -type d -exec setfacl -m u:kavita:r-x,d:u:kavita:r-x {} +
sudo find "$library" -type f -exec setfacl -m u:kavita:r-- {} +
sudo -u kavita ls "$library"
```

These rules let `kavita` browse directories and read files. Newly created items inherit the default ACL, subject to their creation permissions. Files moved into the library may need the rules reapplied.
