#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Copyright (C) 2026 ax-usb-nic-dkms contributors

set -Eeuo pipefail
IFS=$'\n\t'

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd -P)"
PYTHON_BIN="${PYTHON_BIN:-python3}"

die() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

log() {
    printf '%s\n' "$*" >&2
}

require_command() {
    command -v "$1" >/dev/null 2>&1 || die "required command not found: $1"
}

load_manifest() {
    local assignments
    require_command "${PYTHON_BIN}"
    # upstream.py emits a fixed set of shell-quoted assignments after validating
    # every manifest field. Do not replace it with ad-hoc JSON parsing.
    assignments="$("${PYTHON_BIN}" "${REPO_ROOT}/scripts/upstream.py" manifest-shell)" \
        || die "manifest validation failed"
    eval "${assignments}"
}
