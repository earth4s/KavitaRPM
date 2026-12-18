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
sudo systemctl enable --now kavita.service
```

Verify the GPG fingerprint against the independently published trusted fingerprint before accepting the key. Do not disable package or metadata signature checks.

Open http://localhost:5000 (or the server's address on port 5000) and finish setup. Grant the dedicated `kavita` service account access to the library directories you choose; do not grant broad root access. The app files are under `/usr/lib/kavita` and persistent configuration, database and backups under `/var/lib/kavita/config`. Do not share the latter directory with another running Kavita instance.

To update, back up the configuration/database first, then run:

```bash
sudo systemctl stop kavita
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

### Maintainer setup (required before publishing)

1. Under Settings → Secrets and variables → Actions, create secret `RPM_GPG_PRIVATE_KEY` with an ASCII-armored, dedicated RPM signing secret key usable non-interactively (without a passphrase). Keep the primary key offline where possible, limit the signing credential to this purpose, and never commit private keys.
2. Create Actions variable `RPM_GPG_FINGERPRINT` with the full 40-character signing-key primary fingerprint. Verify and publish that fingerprint independently before asking clients to trust the key.
3. Enable the workflow if Actions is disabled in the fork. Verify that Actions can upload releases and write to the pre-created `rpm-builds` branch without bypassing protected development branches.
4. Run **Build and publish Kavita RPMs** manually in artifact-only mode. Test installation, start/stop, upgrade, data retention, and uninstall on the intended distributions and architectures before enabling publishing.
5. Run with Publish enabled after successful validation. The public website is updated on its own scheduled Pages deployment.

Never publish unverified or unsigned packages. A missing key or failing build/signature stops publication; an existing Release isn't overwritten. For a packaging revision increment the stable Release value in the build script (nightly tag policy may also need a revision) before rebuilding a published source version. Key rotation requires an intentional trust transition.

## License and attribution

Kavita is licensed under [GNU GPL v3](LICENSE). This project independently packages upstream Kavita; it is not an official release channel. Each Release links to the corresponding upstream source and packaging commit.
