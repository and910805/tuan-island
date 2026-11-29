from configparser import ConfigParser
import hashlib
import json
from pathlib import Path
import struct
import tempfile
import unittest

from audit_release_assets import GAME, NOTICES, SOFT_CUES, audit, is_forbidden
from build_update_manifest import version_parts


class AssetIntegrityTest(unittest.TestCase):
    def test_windows_export_version_matches_release_metadata(self):
        release = json.loads((GAME / "release.json").read_text(encoding="utf-8"))
        parts = (*version_parts(release["version"]), release["build"])
        expected = '"' + ".".join(map(str, parts)) + '"'
        presets = ConfigParser(interpolation=None)
        presets.read(GAME / "export_presets.cfg", encoding="utf-8")
        windows = presets["preset.0.options"]
        self.assertEqual(windows["application/file_version"], expected)
        self.assertEqual(windows["application/product_version"], expected)

    def test_only_the_generated_footstep_source_is_packaged(self):
        self.assertTrue(is_forbidden("assets/audio/footsteps/grass_1.wav.import"))
        self.assertFalse(is_forbidden(SOFT_CUES))

    def test_changes_to_asset_content_are_detected(self):
        asset = "assets/fixture/payload.png"
        original = b"synthetic asset payload"
        files = {name: (GAME / name).read_bytes() for name in NOTICES}
        files["release.json"] = b'{"build":24,"protocol":53}'
        files[asset] = original
        body = bytearray()
        records = bytearray()
        for name, payload in files.items():
            encoded_name = name.encode("utf-8")
            records.extend(struct.pack("<I", len(encoded_name)))
            records.extend(encoded_name)
            digest = hashlib.md5(payload).digest()
            records.extend(struct.pack("<QQ16sI", len(body), len(payload), digest, 0))
            body.extend(payload)
        directory = struct.pack("<I", len(files)) + records
        header_size = struct.calcsize("<4s5I2Q")
        header = struct.pack("<4s5I2Q", b"GDPC", 4, 4, 7, 2, 2, header_size, header_size + len(body))
        pack = header + body + directory
        footer = struct.pack("<Q4s", len(pack), b"GDPC")
        with tempfile.TemporaryDirectory() as temporary:
            binary = Path(temporary) / "fixture.bin"
            binary.write_bytes(pack + footer)
            self.assertTrue(audit(binary)["passed_pack_checks"])
            offset = header_size + body.rfind(original)
            damaged = bytearray(pack)
            damaged[offset] ^= 1
            binary.write_bytes(damaged + footer)
            report = audit(binary)
            self.assertFalse(report["passed_pack_checks"])
            self.assertEqual(report["corrupted_asset_payloads"], [asset])
            self.assertEqual(report["missing_asset_payloads"], [])


if __name__ == "__main__":
    unittest.main()
