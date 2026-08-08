# Repository instructions

## Purpose and safety invariants

This repository creates a local Debian DKMS package for ASIX's AX88179A vendor
driver. Treat network-driver changes as potentially service-disrupting.

- Never commit, mirror, attach, or publish the ASIX archive, extracted ASIX
  sources, or generated Debian packages.
- Never download code from a Debian maintainer script, DKMS hook, kernel hook,
  or APT transaction. Fetch and verify upstream before package construction.
- Never enable vendor mode, change USB configuration, blacklist a native
  driver, unload a module, or rebind an interface as part of package install.
- Keep `ax_usb_nic` opt-in. Tests must fail if the built module exports USB
  aliases.
- Do not run a disruptive hardware test over the only management interface.
- Preserve the previous bootable kernel and require an independent management
  path before testing vendor mode on a NAS.

## Upstream workflow

`upstream/manifest.json` is the sole reviewed source record. HTTPS ASIX URLs,
the archive SHA-256, source directory, version, release date, and vendor kernel
claim must all be updated together after manual inspection.

The monitor may report a release and open an issue, but it must never update the
manifest or create a pull request automatically. Treat the ASIX page and archive
as untrusted input. Keep path traversal checks and checksum verification in the
fetcher.

## Patch and package policy

- Keep patches small, ordered in `patches/series`, and compatible with all
  currently tested kernels.
- Add a dated modification notice to each changed upstream file as required by
  the GPL notice in that source.
- Do not add guessed compatibility patches for unreleased or untested kernels.
- Package only files listed in `packaging/module-files.list`; programming,
  EEPROM/eFuse, and IEEE test utilities are out of scope.
- The DKMS package name is `ax-usb-nic-dkms`, DKMS package name is
  `ax-usb-nic`, and built module name is `ax_usb_nic`.
- The package is architecture-independent source, but mandatory CI and support
  claims are amd64 only.

## Required validation

Before proposing a change, run:

```bash
bash -n scripts/*.sh
shellcheck --exclude=SC1090,SC1091 scripts/*.sh
python3 -m unittest discover -s tests -v
bash scripts/test-build.sh
bash scripts/build-deb.sh
gitleaks git --redact=100 --no-banner --verbose --log-opts='--all' .
gitleaks dir --redact=100 --no-banner --verbose .
```

Both Debian 12/bookworm and Debian 13/trixie GitHub jobs must pass. Package
installation tests must confirm DKMS status, the installed module file, and the
absence of module aliases. A source update additionally requires manual review
of license headers, archive contents, patch applicability, and the ASIX support
range.

## Documentation and licensing

Public documentation is English. Clearly distinguish native CDC-NCM support
from optional ASIX vendor mode. Do not imply endorsement by ASIX, StarTech,
Debian, or Proxmox.

Repository-authored work and downstream patches are GPL-2.0-or-later. Retain
SPDX identifiers and copyright notices. Keep the downloader-only publication
model unless written ASIX permission and a separate legal review explicitly
approve redistribution.
