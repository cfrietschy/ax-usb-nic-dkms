#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Copyright (C) 2026 ax-usb-nic-dkms contributors
# Compile the patched module against one or more installed kernel header trees.

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)/_common.sh"

for command_name in cp find make mktemp modinfo sort; do
    require_command "${command_name}"
done
load_manifest

declare -a kernel_directories=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        --kernel-dir)
            [[ $# -ge 2 ]] || die "--kernel-dir requires a directory"
            kernel_directories+=("$2")
            shift 2
            ;;
        *) die "unknown argument: $1" ;;
    esac
done

if [[ ${#kernel_directories[@]} -eq 0 ]]; then
    while IFS= read -r candidate; do
        kernel_directories+=("${candidate}")
    done < <(
        {
            find /lib/modules -mindepth 2 -maxdepth 2 -type l -name build -print 2>/dev/null || true
            find /usr/src -mindepth 1 -maxdepth 1 -type d -name 'linux-headers-*-amd64' -print 2>/dev/null || true
        } | while IFS= read -r path; do realpath -e -- "${path}"; done | sort -uV
    )
fi
[[ ${#kernel_directories[@]} -gt 0 ]] || die "no kernel headers found; pass --kernel-dir"

upstream_source="$(bash "${REPO_ROOT}/scripts/fetch-upstream.sh")"
temporary_directory="$(mktemp -d "${TMPDIR:-/tmp}/ax-usb-nic-test.XXXXXX")"
cleanup() {
    rm -rf -- "${temporary_directory}"
}
trap cleanup EXIT

source_copy="${temporary_directory}/source"
mkdir -p -- "${source_copy}"
while IFS= read -r relative_file; do
    [[ -n "${relative_file}" ]] || continue
    [[ "${relative_file}" != \#* ]] || continue
    cp -- "${upstream_source}/${relative_file}" "${source_copy}/${relative_file}"
done < "${REPO_ROOT}/packaging/module-files.list"
bash "${REPO_ROOT}/scripts/apply-patches.sh" "${source_copy}"

for kernel_directory in "${kernel_directories[@]}"; do
    kernel_directory="$(realpath -e -- "${kernel_directory}")"
    [[ -f "${kernel_directory}/Makefile" ]] || die "not a kernel build tree: ${kernel_directory}"
    log "Compiling against ${kernel_directory}"
    make -C "${kernel_directory}" M="${source_copy}" modules
    module_path="${source_copy}/${UPSTREAM_MODULE_NAME}.ko"
    [[ -f "${module_path}" ]] || die "module was not produced for ${kernel_directory}"
    modinfo "${module_path}" | grep -E '^(filename|version|license|vermagic):'
    if modinfo -F alias "${module_path}" | grep -q .; then
        die "vendor module unexpectedly exports aliases and could autoload"
    fi
    make -C "${kernel_directory}" M="${source_copy}" clean
done

log "All module compilation tests passed."
