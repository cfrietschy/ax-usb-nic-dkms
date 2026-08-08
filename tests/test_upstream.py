from __future__ import annotations

import importlib.util
import io
import json
import tarfile
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("upstream", ROOT / "scripts" / "upstream.py")
assert SPEC and SPEC.loader
UPSTREAM = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(UPSTREAM)


class ManifestTests(unittest.TestCase):
    def test_repository_manifest_is_valid(self) -> None:
        manifest = UPSTREAM.load_manifest()
        self.assertEqual("4.1.0", manifest["driver_version"])
        self.assertEqual("ax_usb_nic", manifest["module_name"])

    def test_manifest_rejects_non_asix_download(self) -> None:
        manifest = UPSTREAM.load_manifest().copy()
        manifest["download_url"] = "https://example.invalid/driver.tar.bz2"
        with tempfile.TemporaryDirectory() as temporary_directory:
            path = Path(temporary_directory) / "manifest.json"
            path.write_text(json.dumps(manifest), encoding="utf-8")
            with self.assertRaises(UPSTREAM.UpstreamError):
                UPSTREAM.load_manifest(path)

    def test_shell_output_contains_package_revision(self) -> None:
        output = UPSTREAM.manifest_shell(UPSTREAM.load_manifest())
        self.assertIn("PACKAGE_VERSION=4.1.0+asix1", output)


class ParserTests(unittest.TestCase):
    PAGE = """
    <div class="table_item">
      <div class="left"><p>Linux kernel up to 6.14.x Driver</p></div>
      <div class="right">
        <p>Version<br>4.1.0</p>
        <p>Release Date<br>2026-04-24</p>
        <a data-href="https://www.asix.com.tw/en/support/download/file/2150"></a>
      </div>
    </div>
    """

    def test_parse_current_driver_entry(self) -> None:
        parsed = UPSTREAM.parse_driver_entry(self.PAGE, "https://www.asix.com.tw/en/product/example")
        self.assertEqual(
            {
                "version": "4.1.0",
                "release_date": "2026-04-24",
                "supported_kernel": "6.14.x",
                "download_url": "https://www.asix.com.tw/en/support/download/file/2150",
            },
            parsed,
        )

    def test_parse_rejects_missing_download(self) -> None:
        with self.assertRaises(UPSTREAM.UpstreamError):
            UPSTREAM.parse_driver_entry(
                self.PAGE.replace("data-href", "href"),
                "https://www.asix.com.tw/en/product/example",
            )


class ExtractionTests(unittest.TestCase):
    def _archive_with_member(self, root: Path, name: str, *, symlink: bool = False) -> Path:
        archive = root / "test.tar.bz2"
        with tarfile.open(archive, "w:bz2") as output:
            member = tarfile.TarInfo(name)
            if symlink:
                member.type = tarfile.SYMTYPE
                member.linkname = "/etc/passwd"
                output.addfile(member)
            else:
                content = b"test\n"
                member.size = len(content)
                output.addfile(member, io.BytesIO(content))
        return archive

    def test_safe_extract_regular_file(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_directory:
            root = Path(temporary_directory)
            archive = self._archive_with_member(root, "source/Makefile")
            destination = root / "out"
            UPSTREAM.safe_extract_archive(archive, destination, "source")
            self.assertEqual("test\n", (destination / "source" / "Makefile").read_text())

    def test_safe_extract_rejects_traversal(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_directory:
            root = Path(temporary_directory)
            archive = self._archive_with_member(root, "../escape")
            with self.assertRaises(UPSTREAM.UpstreamError):
                UPSTREAM.safe_extract_archive(archive, root / "out", "source")

    def test_safe_extract_rejects_symlink(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_directory:
            root = Path(temporary_directory)
            archive = self._archive_with_member(root, "source/link", symlink=True)
            with self.assertRaises(UPSTREAM.UpstreamError):
                UPSTREAM.safe_extract_archive(archive, root / "out", "source")


if __name__ == "__main__":
    unittest.main()
