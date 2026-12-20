# KavitaRPM

Install [Kavita](https://github.com/Kareadita/Kavita) as a native systemd service with DNF. These unofficial RPMs include the .NET runtime and web interface. No container runtime is required.

[Installation guide](https://rpm.321st.dev/) · [Available packages](https://rpm.321st.dev/packages/) · [Signing keys](https://rpm.321st.dev/kavita/keys/)

The packages target Fedora and Enterprise Linux on x86_64 and aarch64 (ARM64). Compatibility with individual distribution releases has not been certified.

## Install stable

Use these commands for a fresh installation. If you already run Kavita, see [Upgrade Kavita](#upgrade-kavita). To change release channels, follow the [channel instructions](#choose-a-release-channel) first.

Before installing, restrict access to TCP port 5000 until you finish setup. When DNF prompts you to import a key, compare its fingerprint with a trusted, independently obtained copy. Keep both package and repository metadata signature checks enabled.

```bash
curl --fail --location -o kavita-stable.repo https://rpm.321st.dev/kavita/kavita-stable.repo &&
sudo install -m 0644 kavita-stable.repo /etc/yum.repos.d/kavita-stable.repo &&
sudo dnf --refresh --disablerepo='kavita-nightly*' --enablerepo=kavita-stable install kavita
```

### Check the service

Starting with packaging revision 2, a fresh install runs `systemctl enable --now kavita.service` on a running systemd host. An offline installation enables the service for the next boot. Check the installed package and service state with these commands.

```bash
rpm -q kavita
systemctl is-enabled kavita.service
systemctl is-active kavita.service
```

If you installed an earlier RPM and want Kavita to start now and at boot, run the following once.

```bash
sudo systemctl enable --now kavita.service
```

Open [http://localhost:5000](http://localhost:5000) on the server or use its address on port 5000 from a trusted network. Finish initial setup and grant the `kavita` service account access to the library directories you select.

If startup fails, inspect the service status and recent logs.

```bash
sudo systemctl status kavita.service --no-pager
sudo journalctl -u kavita.service -b -n 100 --no-pager
```

## Configuration and persistent data

| Path | Purpose |
| --- | --- |
| `/usr/lib/kavita` | Application files replaced by RPM upgrades |
| `/usr/lib/kavita/config` | Symbolic link to the persistent data directory |
| `/var/lib/kavita/config` | Settings, database, backups and other Kavita state |
| `/var/lib/kavita/config/appsettings.json` | Local application settings |

The RPM leaves existing files under `/var/lib/kavita/config` untouched. At service startup, the helper creates `appsettings.json` from the packaged template only when the file is missing. It preserves existing files and symbolic links. Kavita itself may update settings or migrate its database when it starts.

Keep a separate backup of your media libraries. Never run two Kavita instances against the same data directory.

## Upgrade Kavita

An RPM upgrade leaves the service's current running and enabled states unchanged. A stopped service stays stopped, and a disabled service stays disabled. A running process needs a restart to load the new version.

For a **running server** with one Kavita channel enabled, this sequence stops Kavita, backs up the entire configuration directory, upgrades the RPM and starts Kavita again.

```bash
sudo systemctl stop kavita.service &&
sudo install -d -m 0700 /var/backups/kavita &&
sudo tar -C /var/lib/kavita -czf "/var/backups/kavita/config-$(date -u +%Y%m%dT%H%M%SZ).tar.gz" config &&
sudo dnf --refresh upgrade kavita &&
sudo systemctl start kavita.service &&
systemctl is-active kavita.service
```

If the backup or upgrade fails, the sequence stops and Kavita stays offline. Resolve the error before starting the service. If Kavita is already stopped and should stay stopped, back up the directory and run only `sudo dnf --refresh upgrade kavita` after the backup succeeds.

## Choose a release channel

- **[Stable](https://rpm.321st.dev/#stable)** uses official upstream release archives and is recommended for regular use.
- **[Nightly](https://rpm.321st.dev/#nightly)** builds from `develop` and is intended for testing. The downloadable nightly repository file is disabled by default.

Use the linked installation commands to save your channel choice for future DNF upgrades. They replace both local Kavita repository files and disable the other channel. Both channels use the same package name and data directory. Back up your data before switching. If a newer build has migrated the database, use a compatible backup or a fresh configuration before returning to an older build.

## Remove Kavita

```bash
sudo dnf remove kavita
```

Removal stops and disables the service and retains `/var/lib/kavita/config`. A later fresh installation can reuse that data. Check database compatibility before reinstalling an older version.

## Build and publishing architecture

| Location | Purpose |
| --- | --- |
| [Main](https://github.com/earth4s/KavitaRPM/tree/Main) | RPM spec, systemd unit, build scripts, tests and documentation |
| [develop](https://github.com/earth4s/KavitaRPM/tree/develop) | Upstream development mirror synchronized by fast-forward only |
| [rpm-builds](https://github.com/earth4s/KavitaRPM/tree/rpm-builds) | Signed DNF metadata, public keys and repository files |
| [GitHub Releases](https://github.com/earth4s/KavitaRPM/releases) | Versioned RPM downloads referenced by the signed metadata |
| [rpm.321st.dev](https://github.com/earth4s/rpm.321st.dev) | Distribution website that publishes the repository metadata |

The [validation workflow](.github/workflows/validate.yml) tests installation and upgrade with a disposable RPM in a temporary root. It checks that configuration files survive upgrades and records service commands with a simulated `systemctl`. Signing and rotation tests use disposable keys and a local test remote.

The [build workflow](.github/workflows/rpm.yml) runs daily at 05:17 UTC. Stable builds verify upstream archives against their SHA-256 digests. Nightly builds compile the UI and self-contained .NET application from the exact `develop` commit and run upstream tests. Both channels produce x86_64 and aarch64 RPMs.

Manual runs can build stable, nightly or both. By default they save unsigned artifacts. The publish job signs and verifies packages and metadata, creates versioned release assets and updates only `rpm-builds`. A separate website workflow synchronizes the public metadata.

### Configure signing

The test-signing and publish jobs on `Main` use the [rpm-signing environment](https://github.com/earth4s/KavitaRPM/settings/environments/31250739339/edit). Keep its deployment policy set to the single branch `Main` with no tags. Keep the private certification key and its revocation certificate offline. Use a dedicated, passphrase-protected RSA signing subkey with only the `S` capability.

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
