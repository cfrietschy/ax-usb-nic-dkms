#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Copyright (C) 2026 ax-usb-nic-dkms contributors
# Verify that each installed kernel with headers has a DKMS-built vendor module.

set -Eeuo pipefail
IFS=$'\n\t'

command -v dkms >/dev/null 2>&1 || { printf 'error: dkms is not installed\n' >&2; exit 1; }

printf 'DKMS status:\n'
dkms status

checked=0
missing=0
for modules_directory in /lib/modules/*; do
    [[ -d "${modules_directory}" ]] || continue
    kernel_version="$(basename -- "${modules_directory}")"
    [[ -e "${modules_directory}/build" ]] || continue
    checked=1
    module_path="$(find "${modules_directory}" -type f -path '*/updates/dkms/ax_usb_nic.ko*' -print -quit 2>/dev/null || true)"
    if [[ -n "${module_path}" ]]; then
        printf 'ok:      %s -> %s\n' "${kernel_version}" "${module_path}"
    else
        printf 'missing: %s has headers but no ax_usb_nic DKMS module\n' "${kernel_version}" >&2
        missing=1
    fi
done

[[ "${checked}" == "1" ]] || { printf 'error: no installed kernel header trees found under /lib/modules\n' >&2; exit 1; }
if [[ "${missing}" == "1" ]]; then
    printf 'Run sudo dkms autoinstall and inspect /var/lib/dkms/ax-usb-nic/*/build/make.log.\n' >&2
    exit 1
fi

printf 'All installed kernels with headers have ax_usb_nic available.\n'
