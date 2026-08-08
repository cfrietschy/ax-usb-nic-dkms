# Third-party source and publication assessment

## Reviewed material

The reviewed upstream artifact is ASIX USB NIC Linux Driver Source 4.1.0,
released 2026-04-24 from the AX88179A product page. The direct ASIX endpoint is
recorded in `upstream/manifest.json`; the downloaded bzip2-compressed tar archive
has SHA-256:

```text
fd650b715ee41d2a871e7a1c5ab5c42e01aa5a252cc9a4b4fcdb89f1287482b6
```

The archive was inspected as part of the initial project design. It contains
the kernel module sources, a Makefile, a readme, udev/blacklist examples, and
several device programming/test utilities. Only the kernel-module files listed
in `packaging/module-files.list` are copied into the local DKMS package.

## License signals

The reviewed C and header files state an ASIX copyright, carry GPL version 2
SPDX tags, and include prose permitting redistribution and modification under
GPL version 2 or, at the recipient's option, a later version. The module also
declares `MODULE_LICENSE("GPL")`.

There are two ambiguities:

1. `GPL-2.0` is a deprecated SPDX shorthand; the prose in the same files says
   "either version 2 ... or any later version" and is therefore the clearer
   license signal.
2. ASIX's website terms say that materials hosted there may not be distributed
   or mirrored without prior written permission. Some ancillary archive files,
   including the readme and Makefile, do not carry their own license header.

GPL version 2 grants source redistribution when its copyright notices, warranty
notices, license, modification notices, and corresponding-source obligations are
preserved. The website terms create avoidable uncertainty about mirroring the
downloaded artifact, especially for files without explicit per-file terms.

## Project policy

This repository therefore does not redistribute ASIX material. It distributes
only independently written tooling, packaging metadata, documentation, and
small GPL-compatible patches. The user's machine downloads the exact reviewed
archive from ASIX and verifies it before constructing a local package.

Generated `.deb` files contain ASIX source so they are for local use and are
excluded from Git and CI release publication. Obtain written ASIX permission
and legal advice before publishing the archive, extracted source, or generated
package.

The names ASIX, AX88179A, StarTech, USB32000SPT, Debian, Proxmox, and Linux are
used only to identify compatibility. No affiliation or endorsement is claimed.

This assessment is informational and is not legal advice.

## References

- https://www.asix.com.tw/en/product/USBEthernet/Super-Speed_USB_Ethernet/AX88179A
- https://www.asix.com.tw/en/useterm
- https://spdx.org/licenses/GPL-2.0-or-later.html
- https://www.gnu.org/licenses/old-licenses/gpl-2.0.html
