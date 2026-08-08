#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Copyright (C) 2026 ax-usb-nic-dkms contributors
# Assemble a local, architecture-independent DKMS Debian package.

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)/_common.sh"

for command_name in cp date dpkg-buildpackage find mktemp patch sed; do
    require_command "${command_name}"
done
load_manifest

output_directory="${REPO_ROOT}/dist"
source_directory=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --output)
            [[ $# -ge 2 ]] || die "--output requires a directory"
            output_directory="$2"
            shift 2
            ;;
        --source-dir)
            [[ $# -ge 2 ]] || die "--source-dir requires a directory"
            source_directory="$2"
            shift 2
            ;;
        *) die "unknown argument: $1" ;;
    esac
done

if [[ -z "${source_directory}" ]]; then
    source_directory="$(bash "${REPO_ROOT}/scripts/fetch-upstream.sh")"
fi
source_directory="$(realpath -m -- "${source_directory}")"
[[ -d "${source_directory}" ]] || die "upstream source directory not found: ${source_directory}"

mkdir -p -- "${output_directory}"
work_directory="$(mktemp -d "${TMPDIR:-/tmp}/ax-usb-nic-package.XXXXXX")"
cleanup() {
    if [[ "${KEEP_BUILD:-0}" == "1" ]]; then
        log "Keeping build directory: ${work_directory}"
    else
        rm -rf -- "${work_directory}"
    fi
}
trap cleanup EXIT

package_root="${work_directory}/ax-usb-nic-dkms-${PACKAGE_VERSION}"
mkdir -p -- "${package_root}"

while IFS= read -r relative_file; do
    [[ -n "${relative_file}" ]] || continue
    [[ "${relative_file}" != \#* ]] || continue
    [[ "${relative_file}" == "$(basename -- "${relative_file}")" ]] || die "invalid module file entry: ${relative_file}"
    [[ -f "${source_directory}/${relative_file}" ]] || die "upstream file is missing: ${relative_file}"
    cp -- "${source_directory}/${relative_file}" "${package_root}/${relative_file}"
done < "${REPO_ROOT}/packaging/module-files.list"
cp -- "${source_directory}/Readme" "${package_root}/Readme"

bash "${REPO_ROOT}/scripts/apply-patches.sh" "${package_root}"
{
    printf '# Downstream patches applied\n\n'
    printf 'The following GPL-2.0-or-later patches from ax-usb-nic-dkms were applied to ASIX driver %s:\n\n' "${UPSTREAM_VERSION}"
    sed -e '/^[[:space:]]*#/d' -e '/^[[:space:]]*$/d' -e 's/^/- `/' -e 's/$/`/' "${REPO_ROOT}/patches/series"
    printf '\nSource page: %s\n\n' "${UPSTREAM_PRODUCT_PAGE}"
    # The backticks are intentional Markdown, not shell command substitution.
    # shellcheck disable=SC2016
    printf 'Reviewed archive SHA-256: `%s`\n' "${UPSTREAM_ARCHIVE_SHA256}"
} > "${package_root}/PATCHES.md"

cp -a -- "${REPO_ROOT}/packaging/debian" "${package_root}/debian"
while IFS= read -r template; do
    rendered="${template%.in}"
    sed \
        -e "s/@UPSTREAM_VERSION@/${UPSTREAM_VERSION}/g" \
        -e "s/@PACKAGE_VERSION@/${PACKAGE_VERSION}/g" \
        "${template}" > "${rendered}"
    rm -- "${template}"
done < <(find "${package_root}/debian" -type f -name '*.in' -print)
find "${package_root}/debian" -type f -exec chmod 0644 {} +
chmod 0755 "${package_root}/debian/rules"

export SOURCE_DATE_EPOCH
SOURCE_DATE_EPOCH="$(date --utc --date="${UPSTREAM_RELEASE_DATE}" +%s)"
log "Building ax-usb-nic-dkms ${PACKAGE_VERSION}..."
(
    cd -- "${package_root}" || exit 1
    dpkg-buildpackage --build=binary --no-sign
)

found_package=0
while IFS= read -r artifact; do
    cp -- "${artifact}" "${output_directory}/"
    log "Created ${output_directory}/$(basename -- "${artifact}")"
    found_package=1
done < <(find "${work_directory}" -maxdepth 1 -type f \( -name '*.deb' -o -name '*.buildinfo' -o -name '*.changes' \) -print)
[[ "${found_package}" == "1" ]] || die "dpkg-buildpackage did not produce a Debian package"
