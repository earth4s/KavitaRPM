# KavitaRPM

KavitaRPM is an unofficial community project dedicated to automating the building and distribution of RPM packages for [Kavita](https://github.com/Kareadita/Kavita), a self-hosted reading server for comics, manga, ebooks, and more.

The goal is to make Kavita easy to install and update natively on RPM-based Linux systems, without requiring Docker or another container runtime. The automated RPM build and publication process is being developed independently of the upstream Kavita project.

**RPM repository:** [rpm.321st.dev](https://rpm.321st.dev/)

## Installation on RPM-based Linux

The intended distribution channel is the [321st RPM Repository](https://rpm.321st.dev/), for supported Fedora, Red Hat Enterprise Linux (RHEL), Rocky Linux, AlmaLinux, and other compatible systems. Supported distribution releases and CPU architectures will be listed with the published packages.

> **Availability:** The RPM repository is currently being prepared. No Kavita RPM packages, DNF/YUM repository metadata, or signing keys are published in the repository website's source yet. The following describes the intended installation process once packages are available.

### Option 1: Install a downloadable RPM

1. Open the [package listing](https://rpm.321st.dev/packages/).
2. Select the Kavita RPM matching your Linux distribution, release, and CPU architecture.
3. Download the RPM and verify its published signature or checksum.
4. Open a terminal in the download directory and install the downloaded file:

   ```bash
   sudo dnf install ./<downloaded-kavita-package>.rpm
   ```

   Replace `<downloaded-kavita-package>.rpm` with the actual filename. DNF resolves package dependencies from your enabled repositories.

### Option 2: Configure the DNF repository (planned)

Once a signed DNF repository is published:

1. Visit [rpm.321st.dev](https://rpm.321st.dev/) and download the repository configuration (`.repo`) file for your distribution and release.
2. Review the repository URL and verify the published GPG signing key fingerprint through a trusted source. Keep RPM signature verification enabled.
3. Copy the downloaded repository configuration to `/etc/yum.repos.d/`. Replace the example filename below with the actual downloaded filename.

   ```bash
   sudo install -m 0644 ./321st.repo /etc/yum.repos.d/321st.repo
   sudo dnf makecache --refresh
   sudo dnf install kavita
   ```

4. Follow the package-specific service and configuration instructions published with the RPM, then complete Kavita's initial setup in its web interface. See the [official Kavita documentation](https://wiki.kavitareader.com/) for library configuration and user management.

The DNF commands assume the published package is named `kavita`. Repository configuration filenames, package names, signing details, and service instructions will be confirmed when the RPM repository is operational.

### Updating and removing Kavita

Once installed from the configured RPM repository, use DNF to manage the package:

```bash
sudo dnf upgrade --refresh kavita
sudo dnf remove kavita
```

Back up your Kavita configuration and database before upgrades or removal. Review the package's documentation for data retention and migration instructions.

## Source and branches

- `Main`: KavitaRPM packaging and distribution branch.
- `develop`: Tracks the [upstream Kavita development branch](https://github.com/Kareadita/Kavita/tree/develop).
- Other branches may contain experimental features and are not necessarily part of the standard RPM distribution.

RPM packaging and publication are maintained separately from upstream. KavitaRPM is not an official Kavita release channel.

## Links

- [321st RPM Repository](https://rpm.321st.dev/)
- [Available RPM packages](https://rpm.321st.dev/packages/)
- [Upstream Kavita project](https://github.com/Kareadita/Kavita)
- [Official Kavita documentation](https://wiki.kavitareader.com/)
- [Official Kavita releases](https://github.com/Kareadita/Kavita/releases)

## License

Kavita is licensed under the [GNU General Public License v3.0](LICENSE). All credit for the underlying application goes to the upstream Kavita developers and contributors.
