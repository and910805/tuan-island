import base64
import json
import os
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
import unittest

from build_update_manifest import installer_metadata


@unittest.skipUnless(os.name == "nt", "Windows PowerShell 5.1 required")
class WindowsSetupUpdateTest(unittest.TestCase):
    def test_installer_requires_a_newer_authenticated_release(self):
        from cryptography.hazmat.primitives import hashes, serialization
        from cryptography.hazmat.primitives.asymmetric import padding, rsa

        key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
        repo = "https://github.com/and910805/tuan-island"
        manifest = {
            "latest_version": "0.50.29-dev", "minimum_version": "0.50.21-dev",
            "download_url": f"{repo}/releases/tag/v0.50-dev-r29",
        }
        installer = {
            "url": f"{repo}/releases/download/v0.50-dev-r29/TuanIslandSetup-0.50-dev-r29.exe",
            "bytes": 3, "sha256": "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
        }

        def write_manifest(path, data, invalid_signature=False):
            payload = json.dumps(data).encode()
            signature = key.sign(payload, padding.PKCS1v15(), hashes.SHA256())
            if invalid_signature:
                payload = payload.replace(b"0.50.29", b"0.50.99")
            path.write_text(json.dumps({
                "algorithm": "rsa-sha256",
                "payload": base64.b64encode(payload).decode(),
                "signature": base64.b64encode(signature).decode(),
            }), encoding="utf-8")

        with TemporaryDirectory() as work:
            folder = Path(work)
            candidate = folder / "TuanIslandSetup-0.50-dev-r29.exe"
            candidate.write_bytes(b"abc")
            release = {"version": "0.50-dev", "build": 29}
            self.assertEqual(installer_metadata(candidate, installer["url"], release), installer)
            with self.assertRaises(ValueError):
                installer_metadata(candidate, installer["url"] + "?download=1", release)
            (folder / "key.pem").write_bytes(key.public_key().public_bytes(
                serialization.Encoding.PEM, serialization.PublicFormat.SubjectPublicKeyInfo))
            write_manifest(folder / "legacy.json", manifest)
            signed = manifest | {"windows_installer": installer}
            write_manifest(folder / "valid.json", signed)
            write_manifest(folder / "tampered.json", signed, invalid_signature=True)
            write_manifest(folder / "wrong-host.json", manifest | {
                "windows_installer": installer | {"url": "https://example.invalid/TuanIslandSetup.exe"}
            })
            write_manifest(folder / "wrong-size.json", manifest | {
                "windows_installer": installer | {"bytes": 513 * 1024 * 1024}
            })
            (folder / "wrong.exe").write_bytes(b"xyz")
            script = """
        . $env:SETUP_UPDATE_SCRIPT
        $root = $env:SETUP_UPDATE_FIXTURE
        function Read-Fixture($name, $version) {
            Get-VerifiedUpdate ([IO.File]::ReadAllBytes((Join-Path $root "$name.json"))) (Join-Path $root 'key.pem') (Convert-ReleaseVersion $version)
        }
        $update = Read-Fixture 'valid' '0.50-dev r28'
        if ($update.Version -ne '0.50.29-dev') { throw 'newer release missing' }
        if (-not (Test-InstallerFile (Join-Path $root 'TuanIslandSetup-0.50-dev-r29.exe') $update.Installer)) { throw 'matching checksum refused' }
        if (Test-InstallerFile (Join-Path $root 'wrong.exe') $update.Installer) { throw 'wrong checksum accepted' }
        if ($null -ne (Read-Fixture 'valid' '0.50.29-dev')) { throw 'reinstalled same build' }
        if ($null -ne (Read-Fixture 'valid' '0.50.30-dev')) { throw 'offered downgrade' }
        $legacy = Read-Fixture 'legacy' '0.50.28-dev'
        if ($null -ne $legacy.Installer -or -not $legacy.Page) { throw 'legacy download page unavailable' }
        foreach ($bad in @('tampered','wrong-host','wrong-size')) {
            $rejected = $false
            try { $null = Read-Fixture $bad '0.50.28-dev' } catch { $rejected = $true }
            if (-not $rejected) { throw "accepted invalid fixture $bad" }
        }
        """
            check = folder / "check.ps1"
            check.write_text(script, encoding="utf-8-sig")
            run = subprocess.run(
                ["powershell.exe", "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "RemoteSigned",
                 "-File", str(check)], capture_output=True, text=True, timeout=25,
                env=os.environ | {"SETUP_UPDATE_FIXTURE": str(folder),
                                  "SETUP_UPDATE_SCRIPT": str(Path(__file__).with_name("windows_setup_update.ps1").resolve())},
            )
            self.assertEqual(run.returncode, 0, run.stderr or run.stdout)


if __name__ == "__main__":
    unittest.main()
