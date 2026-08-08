#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Copyright (C) 2026 ax-usb-nic-dkms contributors
# Configure the next boot for the ASIX vendor mode or restore native mode.
# This script never unloads a live network driver or triggers a USB rebind.

set -Eeuo pipefail
IFS=$'\n\t'

MARKER="# Managed by ax-usb-nic-dkms configure-driver-mode.sh"
UDEV_FILE="/etc/udev/rules.d/50-ax-usb-nic-vendor-mode.rules"
MODPROBE_FILE="/etc/modprobe.d/ax-usb-nic-vendor-mode.conf"
MODULES_LOAD_FILE="/etc/modules-load.d/ax-usb-nic-vendor-mode.conf"

usage() {
    cat <<'EOF'
Usage:
  configure-driver-mode.sh status
  sudo configure-driver-mode.sh vendor --acknowledge-network-disruption [--allow-active-uplink]
  sudo configure-driver-mode.sh native --acknowledge-network-disruption

Changes only persistent configuration for the next reboot. It never unbinds a
live interface. Keep console or out-of-band access available before selecting
vendor mode.
EOF
}

is_managed_file() {
    [[ -f "$1" ]] && IFS= read -r first_line < "$1" && [[ "${first_line}" == "${MARKER}" ]]
}

write_managed_file() {
    local target="$1"
    local content="$2"
    local temporary
    if [[ -e "${target}" ]] && ! is_managed_file "${target}"; then
        printf 'error: refusing to overwrite unmanaged file: %s\n' "${target}" >&2
        exit 1
    fi
    temporary="$(mktemp "${target}.tmp.XXXXXX")"
    printf '%s\n%s\n' "${MARKER}" "${content}" > "${temporary}"
    chmod 0644 "${temporary}"
    chown root:root "${temporary}"
    mv -- "${temporary}" "${target}"
}

remove_managed_file() {
    local target="$1"
    if [[ -e "${target}" ]]; then
        if ! is_managed_file "${target}"; then
            printf 'error: refusing to remove unmanaged file: %s\n' "${target}" >&2
            exit 1
        fi
        rm -- "${target}"
    fi
}

target_interfaces() {
    local interface device_path current
    for interface_path in /sys/class/net/*; do
        [[ -e "${interface_path}/device" ]] || continue
        interface="$(basename -- "${interface_path}")"
        device_path="$(readlink -f -- "${interface_path}/device")"
        current="${device_path}"
        while [[ "${current}" != "/" ]]; do
            if [[ -r "${current}/idVendor" && -r "${current}/idProduct" ]] \
                && [[ "$(<"${current}/idVendor")" == "0b95" ]] \
                && [[ "$(<"${current}/idProduct")" == "1790" ]]; then
                printf '%s\n' "${interface}"
                break
            fi
            current="$(dirname -- "${current}")"
        done
    done
}

show_status() {
    printf 'Vendor udev rule:       %s\n' "$([[ -f "${UDEV_FILE}" ]] && echo configured || echo absent)"
    printf 'Native-driver blacklist: %s\n' "$([[ -f "${MODPROBE_FILE}" ]] && echo configured || echo absent)"
    printf 'Vendor module autoload:  %s\n' "$([[ -f "${MODULES_LOAD_FILE}" ]] && echo configured || echo absent)"
    printf 'AX88179A interfaces:      %s\n' "$(target_interfaces | paste -sd, - || true)"
    if command -v lsmod >/dev/null 2>&1; then
        lsmod | grep -E '^(ax_usb_nic|ax88179_178a|cdc_ncm)[[:space:]]' || true
    fi
}

[[ $# -ge 1 ]] || { usage; exit 2; }
mode="$1"
shift
if [[ "${mode}" == "status" ]]; then
    [[ $# -eq 0 ]] || { usage; exit 2; }
    show_status
    exit 0
fi
[[ "${mode}" == "vendor" || "${mode}" == "native" ]] || { usage; exit 2; }

acknowledged=0
allow_active_uplink=0
while [[ $# -gt 0 ]]; do
    case "$1" in
        --acknowledge-network-disruption) acknowledged=1 ;;
        --allow-active-uplink) allow_active_uplink=1 ;;
        *) usage; exit 2 ;;
    esac
    shift
done
[[ "${acknowledged}" == "1" ]] || { printf 'error: explicit network-disruption acknowledgement is required\n' >&2; exit 1; }
[[ "$(id -u)" == "0" ]] || { printf 'error: vendor/native changes require root\n' >&2; exit 1; }

if [[ "${mode}" == "vendor" ]]; then
    command -v modinfo >/dev/null 2>&1 || { printf 'error: modinfo is required\n' >&2; exit 1; }
    modinfo ax_usb_nic >/dev/null 2>&1 || { printf 'error: ax_usb_nic is not installed; install the DKMS package first\n' >&2; exit 1; }
    inbox_filename="$(modinfo -F filename ax88179_178a 2>/dev/null || true)"
    if [[ "${inbox_filename}" == "(builtin)" ]]; then
        printf 'error: ax88179_178a is built into this kernel and cannot be blacklisted safely\n' >&2
        exit 1
    fi

    mapfile -t active_target_interfaces < <(
        target_interfaces | while IFS= read -r interface; do
            if ip route show default 2>/dev/null | grep -Eq "(^|[[:space:]])dev[[:space:]]+${interface}([[:space:]]|$)"; then
                printf '%s\n' "${interface}"
            fi
        done
    )
    if [[ ${#active_target_interfaces[@]} -gt 0 && "${allow_active_uplink}" != "1" ]]; then
        printf 'error: AX88179A interface is a default-route uplink: %s\n' "${active_target_interfaces[*]}" >&2
        printf 'Use console access and add --allow-active-uplink only after accepting loss of connectivity.\n' >&2
        exit 1
    fi

    write_managed_file "${UDEV_FILE}" 'ACTION=="add", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="0b95", ATTR{idProduct}=="1790", ATTR{bConfigurationValue}!="1", ATTR{bConfigurationValue}="1"'
    write_managed_file "${MODPROBE_FILE}" 'blacklist ax88179_178a'
    write_managed_file "${MODULES_LOAD_FILE}" 'ax_usb_nic'
    command -v udevadm >/dev/null 2>&1 && udevadm control --reload-rules
    printf 'Vendor mode is configured for the next reboot. Do not reboot without fallback access.\n'
else
    remove_managed_file "${UDEV_FILE}"
    remove_managed_file "${MODPROBE_FILE}"
    remove_managed_file "${MODULES_LOAD_FILE}"
    command -v udevadm >/dev/null 2>&1 && udevadm control --reload-rules
    printf 'Native mode is configured for the next reboot.\n'
fi
