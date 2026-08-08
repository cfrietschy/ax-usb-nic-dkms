#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
# Copyright (C) 2026 ax-usb-nic-dkms contributors
"""Validate ASIX metadata and check the vendor page for a newer driver."""

from __future__ import annotations

import argparse
import html
import json
import os
import re
import shlex
import shutil
import sys
import tarfile
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path
from typing import Any


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_MANIFEST = ROOT / "upstream" / "manifest.json"
VERSION_RE = re.compile(r"^[0-9]+(?:\.[0-9]+){1,3}$")
SHA256_RE = re.compile(r"^[0-9a-f]{64}$")
ASIX_HOSTS = {"asix.com.tw", "www.asix.com.tw"}


class UpstreamError(RuntimeError):
    pass


def load_manifest(path: Path = DEFAULT_MANIFEST) -> dict[str, Any]:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise UpstreamError(f"cannot read manifest {path}: {exc}") from exc

    required = {
        "schema_version",
        "product",
        "driver_name",
        "driver_version",
        "package_revision",
        "release_date",
        "product_page",
        "download_url",
        "archive_filename",
        "archive_sha256",
        "source_directory",
        "vendor_supported_kernel",
        "module_name",
    }
    missing = sorted(required.difference(data))
    if missing:
        raise UpstreamError(f"manifest is missing fields: {', '.join(missing)}")
    if data["schema_version"] != 1:
        raise UpstreamError("unsupported manifest schema_version")
    if not VERSION_RE.fullmatch(data["driver_version"]):
        raise UpstreamError("invalid driver_version")
    if not re.fullmatch(r"[a-z0-9][a-z0-9.+~-]*", data["package_revision"]):
        raise UpstreamError("invalid package_revision")
    if not SHA256_RE.fullmatch(data["archive_sha256"]):
        raise UpstreamError("archive_sha256 must be 64 lowercase hexadecimal characters")
    if Path(data["archive_filename"]).name != data["archive_filename"]:
        raise UpstreamError("archive_filename must be a basename")
    if Path(data["source_directory"]).name != data["source_directory"]:
        raise UpstreamError("source_directory must be a basename")
    if data["module_name"] != "ax_usb_nic":
        raise UpstreamError("unexpected module_name")
    for field in ("product_page", "download_url"):
        parsed = urllib.parse.urlparse(data[field])
        if parsed.scheme != "https" or parsed.hostname not in ASIX_HOSTS:
            raise UpstreamError(f"{field} must be an HTTPS URL on asix.com.tw")
    return data


def manifest_shell(data: dict[str, Any]) -> str:
    package_version = f'{data["driver_version"]}+{data["package_revision"]}'
    values = {
        "UPSTREAM_VERSION": data["driver_version"],
        "PACKAGE_VERSION": package_version,
        "UPSTREAM_RELEASE_DATE": data["release_date"],
        "UPSTREAM_PRODUCT_PAGE": data["product_page"],
        "UPSTREAM_DOWNLOAD_URL": data["download_url"],
        "UPSTREAM_ARCHIVE_FILENAME": data["archive_filename"],
        "UPSTREAM_ARCHIVE_SHA256": data["archive_sha256"],
        "UPSTREAM_SOURCE_DIRECTORY": data["source_directory"],
        "UPSTREAM_MODULE_NAME": data["module_name"],
    }
    return "\n".join(f"{key}={shlex.quote(str(value))}" for key, value in values.items())


def fetch_page(url: str) -> str:
    request = urllib.request.Request(
        url,
        headers={"User-Agent": "ax-usb-nic-dkms-upstream-monitor/1.0"},
    )
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            content_type = response.headers.get_content_charset() or "utf-8"
            return response.read(2_000_000).decode(content_type, errors="replace")
    except (OSError, urllib.error.URLError) as exc:
        raise UpstreamError(f"cannot fetch ASIX product page: {exc}") from exc


def parse_driver_entry(page: str, product_page: str) -> dict[str, str]:
    marker = re.search(r"Linux\s+kernel\s+up\s+to\s+([^<]+?)\s+Driver", page, re.I)
    if not marker:
        raise UpstreamError("ASIX Linux driver entry was not found")
    fragment = page[marker.start() : marker.start() + 5000]

    version = re.search(r"Version\s*<br\s*/?>\s*([^<\s]+)", fragment, re.I)
    release_date = re.search(
        r"Release\s+Date\s*<br\s*/?>\s*([0-9]{4}-[0-9]{2}-[0-9]{2})",
        fragment,
        re.I,
    )
    download = re.search(r"data-href=[\"']([^\"']+/support/download/file/[0-9]+)[\"']", fragment, re.I)
    if not (version and release_date and download):
        raise UpstreamError("ASIX Linux driver entry has an unexpected layout")

    parsed_version = html.unescape(version.group(1)).strip()
    if not VERSION_RE.fullmatch(parsed_version):
        raise UpstreamError(f"ASIX returned an invalid version: {parsed_version!r}")
    return {
        "version": parsed_version,
        "release_date": release_date.group(1),
        "supported_kernel": html.unescape(marker.group(1)).strip(),
        "download_url": urllib.parse.urljoin(product_page, html.unescape(download.group(1))),
    }


def safe_extract_archive(archive: Path, destination: Path, expected_directory: str) -> None:
    """Extract a small source tarball without links, devices, or path traversal."""
    destination.mkdir(parents=True, exist_ok=True)
    destination = destination.resolve()
    total_size = 0
    try:
        source_tar = tarfile.open(archive, mode="r:bz2")
    except (OSError, tarfile.TarError) as exc:
        raise UpstreamError(f"cannot open ASIX archive: {exc}") from exc

    with source_tar:
        members = source_tar.getmembers()
        if len(members) > 1000:
            raise UpstreamError("ASIX archive contains too many entries")
        for member in members:
            path = Path(member.name)
            if path.is_absolute() or ".." in path.parts or "\\" in member.name:
                raise UpstreamError(f"unsafe path in ASIX archive: {member.name}")
            if not (member.isdir() or member.isreg()):
                raise UpstreamError(f"unsupported link/device entry in ASIX archive: {member.name}")
            total_size += member.size
            if member.size > 20_000_000 or total_size > 50_000_000:
                raise UpstreamError("ASIX archive exceeds the extraction size limit")
            target = (destination / path).resolve()
            if destination != target and destination not in target.parents:
                raise UpstreamError(f"unsafe extraction target: {member.name}")

        for member in members:
            target = destination / member.name
            if member.isdir():
                target.mkdir(parents=True, exist_ok=True)
                continue
            target.parent.mkdir(parents=True, exist_ok=True)
            source_file = source_tar.extractfile(member)
            if source_file is None:
                raise UpstreamError(f"cannot read archive member: {member.name}")
            try:
                try:
                    descriptor = os.open(target, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
                except OSError as exc:
                    raise UpstreamError(f"cannot create extracted file {member.name}: {exc}") from exc
                with os.fdopen(descriptor, "wb") as target_file:
                    shutil.copyfileobj(source_file, target_file)
            finally:
                source_file.close()
            os.chmod(target, 0o644 | (member.mode & 0o111))

    if not (destination / expected_directory).is_dir():
        raise UpstreamError(f"expected source directory is missing: {expected_directory}")


def check_upstream(args: argparse.Namespace) -> int:
    manifest = load_manifest(args.manifest)
    page = args.page_file.read_text(encoding="utf-8") if args.page_file else fetch_page(manifest["product_page"])
    latest = parse_driver_entry(page, manifest["product_page"])
    status = "current" if latest["version"] == manifest["driver_version"] else "update_available"
    result = {
        "status": status,
        "current_version": manifest["driver_version"],
        "latest_version": latest["version"],
        "latest_release_date": latest["release_date"],
        "latest_supported_kernel": latest["supported_kernel"],
        "latest_download_url": latest["download_url"],
        "product_page": manifest["product_page"],
    }
    if args.json:
        print(json.dumps(result, indent=2, sort_keys=True))
    else:
        print(f"status: {status}")
        print(f"current version: {result['current_version']}")
        print(f"latest version: {result['latest_version']}")
        print(f"latest supported kernel: {result['latest_supported_kernel']}")
        print(f"download: {result['latest_download_url']}")
    return 0 if status == "current" else 3


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser()
    subparsers = parser.add_subparsers(dest="command", required=True)

    shell_parser = subparsers.add_parser("manifest-shell")
    shell_parser.add_argument("--manifest", type=Path, default=DEFAULT_MANIFEST)

    check_parser = subparsers.add_parser("check")
    check_parser.add_argument("--manifest", type=Path, default=DEFAULT_MANIFEST)
    check_parser.add_argument("--page-file", type=Path)
    check_parser.add_argument("--json", action="store_true")

    extract_parser = subparsers.add_parser("extract")
    extract_parser.add_argument("archive", type=Path)
    extract_parser.add_argument("destination", type=Path)
    extract_parser.add_argument("--expected-directory", required=True)
    return parser


def main() -> int:
    args = build_parser().parse_args()
    try:
        if args.command == "manifest-shell":
            print(manifest_shell(load_manifest(args.manifest)))
            return 0
        if args.command == "check":
            return check_upstream(args)
        if args.command == "extract":
            safe_extract_archive(args.archive, args.destination, args.expected_directory)
            return 0
    except UpstreamError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
