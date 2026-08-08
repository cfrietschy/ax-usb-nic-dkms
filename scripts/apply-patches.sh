#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Copyright (C) 2026 ax-usb-nic-dkms contributors

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)/_common.sh"

require_command patch
require_command sed
[[ $# -eq 1 ]] || die "usage: $0 SOURCE_DIRECTORY"
source_directory="$(realpath -m -- "$1")"
[[ -d "${source_directory}" ]] || die "source directory not found: ${source_directory}"

while IFS= read -r patch_name; do
    [[ -n "${patch_name}" ]] || continue
    [[ "${patch_name}" != \#* ]] || continue
    [[ "${patch_name}" == "$(basename -- "${patch_name}")" ]] || die "invalid patch name: ${patch_name}"
    patch_file="${REPO_ROOT}/patches/${patch_name}"
    [[ -f "${patch_file}" ]] || die "patch listed in series is missing: ${patch_name}"
    log "Applying ${patch_name}"
    # ASIX ships a mixture of CRLF and LF files. Normalize only files changed
    # by this patch; each such file also receives the required change notice.
    while IFS= read -r patched_file; do
        [[ -n "${patched_file}" ]] || continue
        [[ "${patched_file}" == "$(basename -- "${patched_file}")" ]] || \
            die "patch target must be a top-level file: ${patched_file}"
        [[ -f "${source_directory}/${patched_file}" ]] || \
            die "patch target is missing: ${patched_file}"
        sed -i 's/\r$//' "${source_directory}/${patched_file}"
    done < <(sed -n 's|^+++ b/||p' "${patch_file}")
    patch --batch --forward --fuzz=0 \
        --directory "${source_directory}" --strip 1 < "${patch_file}"
done < "${REPO_ROOT}/patches/series"
