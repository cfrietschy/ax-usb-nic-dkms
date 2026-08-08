#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Copyright (C) 2026 ax-usb-nic-dkms contributors
# Download and verify the exact ASIX archive recorded in upstream/manifest.json.

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)/_common.sh"

require_command curl
require_command sha256sum
require_command mktemp
load_manifest

destination_parent="${1:-${REPO_ROOT}/build/upstream}"
mkdir -p -- "${destination_parent}"
destination_parent="$(realpath -m -- "${destination_parent}")"
archive_path="${destination_parent}/${UPSTREAM_ARCHIVE_FILENAME}"
source_path="${destination_parent}/${UPSTREAM_SOURCE_DIRECTORY}"
marker_path="${source_path}/.ax-usb-nic-verified-sha256"

if [[ -f "${marker_path}" ]] && [[ "$(<"${marker_path}")" == "${UPSTREAM_ARCHIVE_SHA256}" ]]; then
    printf '%s\n' "${source_path}"
    exit 0
fi

temporary_directory="$(mktemp -d "${destination_parent}/.fetch.XXXXXX")"
cleanup() {
    rm -rf -- "${temporary_directory}"
}
trap cleanup EXIT

temporary_archive="${temporary_directory}/${UPSTREAM_ARCHIVE_FILENAME}"
log "Downloading ASIX driver ${UPSTREAM_VERSION} from the vendor site..."
curl --fail --location --silent --show-error \
    --proto '=https' --tlsv1.2 --retry 3 --retry-delay 2 \
    --output "${temporary_archive}" "${UPSTREAM_DOWNLOAD_URL}"

printf '%s  %s\n' "${UPSTREAM_ARCHIVE_SHA256}" "${temporary_archive}" | sha256sum --check --status \
    || die "ASIX archive checksum mismatch; refusing to extract"

"${PYTHON_BIN}" "${REPO_ROOT}/scripts/upstream.py" extract \
    "${temporary_archive}" "${temporary_directory}" \
    --expected-directory "${UPSTREAM_SOURCE_DIRECTORY}" \
    || die "ASIX archive extraction failed"
extracted="${temporary_directory}/${UPSTREAM_SOURCE_DIRECTORY}"
[[ -d "${extracted}" ]] || die "expected source directory is missing from ASIX archive"

for required in Makefile ax_main.c ax_main.h ax_config.h; do
    [[ -f "${extracted}/${required}" ]] || die "required upstream file is missing: ${required}"
done

printf '%s\n' "${UPSTREAM_ARCHIVE_SHA256}" > "${extracted}/.ax-usb-nic-verified-sha256"
mv -- "${temporary_archive}" "${archive_path}"
if [[ -e "${source_path}" ]]; then
    die "unverified destination already exists: ${source_path}"
fi
mv -- "${extracted}" "${source_path}"

log "Verified SHA-256 ${UPSTREAM_ARCHIVE_SHA256}"
printf '%s\n' "${source_path}"
