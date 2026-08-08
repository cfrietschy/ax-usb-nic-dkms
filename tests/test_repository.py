from __future__ import annotations

import json
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


class RepositoryPolicyTests(unittest.TestCase):
    def test_vendor_sources_are_not_committed(self) -> None:
        forbidden = {
            "ax_main.c",
            "ax_main.h",
            "ax88179a_772d.c",
            "ax88179_178a.c",
        }
        committed_candidates = {
            path.name
            for path in ROOT.rglob("*")
            if path.is_file() and ".git" not in path.parts and "build" not in path.parts
        }
        self.assertTrue(forbidden.isdisjoint(committed_candidates))

    def test_patch_series_is_complete(self) -> None:
        series = ROOT / "patches" / "series"
        names = [
            line.strip()
            for line in series.read_text(encoding="utf-8").splitlines()
            if line.strip() and not line.lstrip().startswith("#")
        ]
        self.assertGreaterEqual(len(names), 1)
        for name in names:
            self.assertEqual(name, Path(name).name)
            self.assertTrue((series.parent / name).is_file(), name)

    def test_required_module_header_is_packaged(self) -> None:
        module_files = {
            line.strip()
            for line in (ROOT / "packaging" / "module-files.list")
            .read_text(encoding="utf-8")
            .splitlines()
            if line.strip() and not line.lstrip().startswith("#")
        }
        self.assertIn("ax_ioctl.h", module_files)

    def test_debian_install_matches_module_allowlist(self) -> None:
        module_files = {
            line.strip()
            for line in (ROOT / "packaging" / "module-files.list")
            .read_text(encoding="utf-8")
            .splitlines()
            if line.strip() and not line.lstrip().startswith("#")
        }
        installed_files = {
            line.split()[0]
            for line in (ROOT / "packaging" / "debian" / "ax-usb-nic-dkms.install.in")
            .read_text(encoding="utf-8")
            .splitlines()
            if line.strip() and not line.lstrip().startswith("#")
        }
        self.assertEqual(module_files, installed_files)

    def test_dkms_version_is_rendered_by_our_builder(self) -> None:
        template = (
            ROOT / "packaging" / "debian" / "ax-usb-nic-dkms.dkms.in"
        ).read_text(encoding="utf-8")
        self.assertIn('PACKAGE_VERSION="@PACKAGE_VERSION@"', template)
        self.assertNotIn("#MODULE_VERSION#", template)

    def test_manifest_hash_is_lowercase(self) -> None:
        manifest = json.loads((ROOT / "upstream" / "manifest.json").read_text(encoding="utf-8"))
        digest = manifest["archive_sha256"]
        self.assertEqual(64, len(digest))
        self.assertEqual(digest, digest.lower())

    def test_ci_does_not_publish_generated_packages(self) -> None:
        workflow = (ROOT / ".github" / "workflows" / "build.yml").read_text(
            encoding="utf-8"
        )
        self.assertNotIn("upload-artifact", workflow)
        self.assertNotIn("dist/*.deb", workflow)


if __name__ == "__main__":
    unittest.main()
