# KavitaRPM

Unofficial automated RPM packaging for [Kavita](https://github.com/Kareadita/Kavita), a self-hosted reading server. No container runtime is required to install the RPM.

## Install (after signed packages are published)

Visit [rpm.321st.dev](https://rpm.321st.dev/) for availability, the signing key fingerprint, and the repository files. Intended platforms are supported Fedora and Enterprise Linux releases on x86_64 and aarch64; compatibility is not yet certified.

Download the stable repository configuration:

```bash
curl --fail --location -o kavita-stable.repo https://rpm.321st.dev/kavita/kavita-stable.repo
sudo install -m 0644 kavita-stable.repo /etc/yum.repos.d/kavita-stable.repo
sudo dnf makecache --refresh
sudo dnf install kavita
systemctl status kavita.service
```

A fresh install enables and starts `kavita.service` automatically on a running systemd host. Offline installs enable it for the next boot. Restrict access to port 5000 until you finish initial setup.

Verify the GPG fingerprint against the independently published trusted fingerprint before accepting the key. Do not disable package or metadata signature checks.

Open http://localhost:5000 (or the server's address on port 5000) and finish setup. Grant the dedicated `kavita` service account access to the library directories you choose; do not grant broad root access. The app files are under `/usr/lib/kavita` and persistent configuration, database and backups under `/var/lib/kavita/config`. Do not share the latter directory with another running Kavita instance.

The RPM leaves existing files under `/var/lib/kavita/config` in place. The startup helper creates `appsettings.json` only if missing. Kavita itself can update settings and migrate its database when it starts.

Upgrades leave the service's enabled and running states unchanged. For a running server, stop Kavita and back up `/var/lib/kavita/config` before upgrading. Start it again to load the new version.

```bash
sudo systemctl stop kavita
# Back up /var/lib/kavita/config before continuing.
sudo dnf upgrade --refresh kavita
sudo systemctl start kavita
```

Remove with `sudo dnf remove kavita`. Persistent data is intentionally retained; back it up before any manual removal.

Nightly is opt-in: download `https://rpm.321st.dev/kavita/kavita-nightly.repo` and enable that repository only when you intend to run experimental builds. Stable and nightly share the package name and data directory; do not downgrade a migrated database.

## Build and publishing architecture

- `Main`: default branch; RPM spec, systemd packaging, CI and documentation only.
- `develop`: upstream development mirror synchronized by fast-forward only.
- `rpm-builds`: generated DNF metadata, public verification key, repository files and links; no large RPM binaries in Git history.
- GitHub Releases: immutable versioned RPM downloads referenced by the signed repository metadata.
- [rpm.321st.dev](https://github.com/earth4s/rpm.321st.dev): distribution website, which deploys the public `rpm-builds` metadata.

The stable job repackages official upstream release archives after SHA-256 verification against release asset digests. The nightly job builds the UI and self-contained .NET application from the exact `develop` commit, runs upstream tests, and packages x86_64/aarch64 binaries. These are unofficial RPMs, not upstream Kavita releases.

The build workflow runs daily (05:17 UTC) and supports manual stable/nightly/both runs. Manual builds default to artifact-only; enable Publish only after signing setup. The publish job signs and verifies both packages, publishes non-overwriting versioned Release assets, generates signed DNF metadata, and fast-forwards only `rpm-builds`. A separate website workflow synchronizes the public metadata. The workflow never pushes to upstream or updates `develop`.

### Configure signing

Only the publish job on `Main` uses the [rpm-signing environment](https://github.com/earth4s/KavitaRPM/settings/environments/31250739339/edit). Keep its deployment policy set to the single branch `Main` with no tags. Keep the private certification key and its revocation certificate offline. Use a dedicated, passphrase-protected RSA signing subkey with only the `S` capability. The validation workflow uses disposable keys and a local test remote.

On the offline host, identify both full fingerprints. Export exactly one signing subkey with the trailing `!` and keep the armored export private.

```bash
gpg --list-secret-keys --with-subkey-fingerprint
# Set PRIMARY and SIGNER to the two full fingerprints from the listing.
umask 077
gpg --armor --export-secret-subkeys "${SIGNER}!" > signing-subkey.asc
gpg --armor --export "${PRIMARY}" > RPM-GPG-KEY-321st
```

Use the **environment** settings for all four values. Remove any old repository-level copies after migrating them. Never commit the private export or passphrase, or enter them as workflow inputs.

| Type | Name | Value |
| --- | --- | --- |
| Secret | `RPM_GPG_PRIVATE_KEY` | Entire ASCII-armored secret subkey export |
| Secret | `RPM_GPG_PASSPHRASE` | Single-line passphrase protecting this subkey |
| Variable | `RPM_GPG_FINGERPRINT` | 40 hexadecimal characters of the offline primary fingerprint |
| Variable | `RPM_GPG_SUBKEY_FINGERPRINT` | 40 hexadecimal characters of the signing subkey fingerprint |

Verify the primary fingerprint through an independent channel before trusting the key. Test the artifact-only build and installation on the target systems.

To test the configured key, run **Build and publish Kavita RPMs** on `Main`, choose the desired channel, select **Test signing** and leave **Publish** unchecked. The read-only signing job signs fresh RPMs and DNF metadata for both architectures, verifies each signature and discards the signed copies. Only the original unsigned build artifacts remain. A test for both channels requires both builds to succeed. Selecting both signing options fails before the build.

For first publication run the workflow with **Publish** enabled, **Test signing** unchecked and `previous_signer` empty. Before setup, scheduled builds remain artifact-only. Once signing is configured, scheduled runs can publish any successfully built channel even if the other build failed. Incomplete or invalid credentials block publication. The website synchronizes hourly. Check the [public key directory](https://rpm.321st.dev/kavita/keys/) and compare both fingerprints.

### Rotate a signing key

1. Record the live `keys/SIGNING-FINGERPRINT` from `rpm-builds`. For a legacy publication with only `FINGERPRINT`, use that primary fingerprint. Create a replacement signing subkey offline before the old one expires. Retain earlier public subkeys in the certificate.
2. Export the new public certificate and communicate its fingerprints independently. To distribute the certificate in advance, use the website's `kavita/keys/staged/` folder. Clients may need to refresh their trusted certificate for both RPM and DNF metadata. Verify the new certificate before importing it and keep both signature checks enabled.
3. Update the environment subkey secret, passphrase and subkey fingerprint. For a new primary also update the primary fingerprint. Scheduled runs cannot authorize a change of signer.
4. Run **Build and publish Kavita RPMs** manually on `Main` with **Publish** enabled. Enter the old signing fingerprint in `previous_signer`. Select **both** if both channels are live. Changing the primary requires a successful build for every live channel in that run.
5. Verify the new fingerprints and both channels on the website. Remove any staged copy when finished. Previous public certificates remain under `keys/archive/` for historical verification. Clients continue using `keys/RPM-GPG-KEY-321st`. Treat a compromised key as a revocation incident and distribute the revocation separately.

The workflow pins the exact signer for RPMs and `repomd.xml`, verifies signatures before release, and publishes the keys and metadata together on `rpm-builds`. Release tags include the signing fingerprint so a rotation never overwrites a signed asset. Re-signing does not change RPM version ordering. Increment `packaging_release` in `scripts/build-rpm.sh` for packaging changes to both channels.

## License and attribution

Kavita is licensed under [GNU GPL v3](LICENSE). This project independently packages upstream Kavita; it is not an official release channel. Each Release links to the corresponding upstream source and packaging commit.
