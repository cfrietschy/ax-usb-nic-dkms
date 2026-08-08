#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Copyright (C) 2026 ax-usb-nic-dkms contributors
# Read-only diagnostics for AX88179A devices and their active Linux drivers.

set -u
set -o pipefail

section() {
    printf '\n== %s ==\n' "$1"
}

run_if_present() {
    local command_name="$1"
    shift
    if command -v "${command_name}" >/dev/null 2>&1; then
        "$@" 2>&1 || true
    else
        printf '%s is not installed\n' "${command_name}"
    fi
}

section "System"
uname -a
if [[ -r /etc/os-release ]]; then
    grep -E '^(PRETTY_NAME|VERSION_CODENAME)=' /etc/os-release || true
fi

section "Relevant packages"
# The dollar-prefixed fields are dpkg-query placeholders, not shell variables.
# shellcheck disable=SC2016
run_if_present dpkg-query dpkg-query -W \
    -f='${binary:Package}\t${Version}\t${db:Status-Abbrev}\n' \
    'linux-image-*' 'linux-headers-*' dkms ax-usb-nic-dkms proxmox-backup-server

section "DKMS"
run_if_present dkms dkms status

section "USB devices"
run_if_present lsusb lsusb
found=0
for vendor_file in /sys/bus/usb/devices/*/idVendor; do
    [[ -r "${vendor_file}" ]] || continue
    device_directory="${vendor_file%/idVendor}"
    [[ "$(<"${vendor_file}")" == "0b95" ]] || continue
    [[ -r "${device_directory}/idProduct" ]] || continue
    [[ "$(<"${device_directory}/idProduct")" == "1790" ]] || continue
    found=1
    printf '\nDevice: %s\n' "${device_directory}"
    for attribute in product manufacturer serial bcdDevice bConfigurationValue speed; do
        if [[ -r "${device_directory}/${attribute}" ]]; then
            printf '  %-22s %s\n' "${attribute}:" "$(<"${device_directory}/${attribute}")"
        fi
    done
    while IFS= read -r net_directory; do
        interface="$(basename -- "${net_directory}")"
        printf '  interface:             %s\n' "${interface}"
        driver_link="$(readlink -f -- "/sys/class/net/${interface}/device/driver" 2>/dev/null || true)"
        printf '  driver:                %s\n' "${driver_link:-unknown}"
        if command -v ethtool >/dev/null 2>&1; then
            ethtool -i "${interface}" 2>&1 | sed 's/^/    /' || true
        fi
    done < <(find "${device_directory}" -type d -path '*/net/*' -print 2>/dev/null)
done
[[ "${found}" == "1" ]] || printf 'No 0b95:1790 device found in sysfs.\n'

section "Relevant modules"
for module in cdc_ncm ax88179_178a ax_usb_nic; do
    printf '\n-- %s --\n' "${module}"
    run_if_present modinfo modinfo "${module}"
done

section "Network links"
run_if_present ip ip -details link show

section "Kernel messages from this boot"
if command -v journalctl >/dev/null 2>&1; then
    journalctl --dmesg --boot --no-pager 2>/dev/null \
        | grep -Ei 'ax88179|ax_usb_nic|cdc_ncm|0b95|usb.*1790' \
        | tail -n 200 || true
else
    dmesg 2>/dev/null | grep -Ei 'ax88179|ax_usb_nic|cdc_ncm|0b95|usb.*1790' | tail -n 200 || true
fi
