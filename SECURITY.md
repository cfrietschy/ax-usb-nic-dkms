# Security policy

This project builds code that runs in the Linux kernel. Review every upstream
update and patch as privileged code.

Report suspected vulnerabilities through **Security → Advisories → Report a
vulnerability** on GitHub. Do not include exploit details or sensitive
proof-of-concept material in a public issue. If private vulnerability reporting
is not available, open a public issue containing no vulnerability details and
ask the maintainers to enable a private reporting channel.

Only the driver version recorded in `upstream/manifest.json` is supported. A
new ASIX release is not trusted merely because the scheduled monitor finds it.
Checksum changes, download endpoint changes, parser failures, newly added binary
blobs, or changed license notices require manual investigation.

Never enable vendor mode remotely over the only management interface. Package
installation is intentionally non-activating; `configure-driver-mode.sh`
requires explicit acknowledgement and defers the change until reboot.
