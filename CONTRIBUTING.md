# Contributing

Contributions are welcome when they preserve the project's downloader-only and
opt-in safety model.

## Before opening a pull request

- Do not commit or attach ASIX archives, extracted ASIX sources, generated
  Debian packages, build logs containing private host data, or diagnostic files.
- Do not make package installation select USB configuration 1, blacklist a
  native driver, load `ax_usb_nic`, or rebind a network interface.
- Keep source updates separate from unrelated changes. An upstream update must
  include the complete reviewed metadata change in `upstream/manifest.json`.
- Do not add compatibility patches for a kernel that was not actually tested.
- Preserve license, copyright, and dated modification notices.

Run the validation described in `AGENTS.md`. Pull requests that affect the
driver or packaging must pass Debian 12, Debian 13, Proxmox kernel 7.0, package
installation, module-alias, and secret-scanning jobs.

## Reporting results

Include the kernel release, header package version, architecture, and whether
the result came from direct compilation, DKMS installation, or real hardware.
Never test vendor mode through the only management interface. Redact hostnames,
usernames, addresses, serial numbers, tokens, and local paths from logs.

## Licensing

By submitting a contribution, you agree that repository-authored work and
downstream patches are provided under `GPL-2.0-or-later`. Do not submit material
that you do not have the right to license on those terms.
