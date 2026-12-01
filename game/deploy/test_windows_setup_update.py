import base64
import json
import os
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
import unittest
import uuid

from build_update_manifest import installer_metadata


@unittest.skipUnless(os.name == "nt", "Windows PowerShell 5.1 required")
class WindowsSetupUpdateTest(unittest.TestCase):
    def test_setup_can_continue_when_github_cannot_be_reached(self):
        script = """
        [Net.WebRequest]::DefaultWebProxy = [Net.WebProxy]::new('http://127.0.0.1:1')
        & $env:SETUP_UPDATE_SCRIPT -CurrentVersion '0.50-dev r28' -PublicKey $env:SETUP_UPDATE_KEY
        if ($LASTEXITCODE -ne 0) { throw 'Normal setup must continue after a connection failure.' }
        & $env:SETUP_UPDATE_SCRIPT -CurrentVersion '0.50-dev r28' -PublicKey $env:SETUP_UPDATE_KEY -CheckOnly 2>$null
        if ($LASTEXITCODE -ne 1) { throw 'CheckOnly did not report the simulated connection failure.' }
        exit 0
        """
        helper = Path(__file__).with_name("windows_setup_update.ps1").resolve()
        run = subprocess.run(
            ["powershell.exe", "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "RemoteSigned",
             "-EncodedCommand", base64.b64encode(script.encode("utf-16-le")).decode("ascii")],
            capture_output=True, text=True, timeout=25,
            env=os.environ | {"SETUP_UPDATE_SCRIPT": str(helper),
                              "SETUP_UPDATE_KEY": str(helper.parent.parent / "update-release-public.pem")},
        )
        self.assertEqual(run.returncode, 0, run.stderr or run.stdout)

    def test_registered_newer_build_blocks_offline_and_silent_fallback(self):
        import winreg

        product = "TuanIslandUpdaterTest-" + uuid.uuid4().hex
        registry_path = rf"Software\Microsoft\Windows\CurrentVersion\Uninstall\{product}"
        helper = Path(__file__).with_name("windows_setup_update.ps1").resolve()
        script = """
        [Net.WebRequest]::DefaultWebProxy = [Net.WebProxy]::new('http://127.0.0.1:1')
        $argsForSetup = @{ ProductId=$env:SETUP_TEST_PRODUCT; PublicKey=$env:SETUP_UPDATE_KEY }
        & $env:SETUP_UPDATE_SCRIPT @argsForSetup -CurrentVersion '0.50-dev r29'
        if ($LASTEXITCODE -ne 43) { throw 'Offline downgrade was not stopped.' }
        & $env:SETUP_UPDATE_SCRIPT @argsForSetup -CurrentVersion '0.50-dev r29' -SkipOnline
        if ($LASTEXITCODE -ne 43) { throw 'Silent downgrade was not stopped.' }
        foreach ($version in @('0.50-dev r32','0.50-dev r33')) {
            & $env:SETUP_UPDATE_SCRIPT @argsForSetup -CurrentVersion $version -SkipOnline
            if ($LASTEXITCODE -ne 0) { throw 'Repair or upgrade was stopped.' }
        }
        Remove-Item -LiteralPath (Join-Path $env:SETUP_TEST_INSTALL 'TuanIsland.exe')
        & $env:SETUP_UPDATE_SCRIPT @argsForSetup -CurrentVersion '0.50-dev r29' -SkipOnline
        if ($LASTEXITCODE -ne 0) { throw 'Stale registration blocked a fresh installation.' }
        exit 0
        """
        with TemporaryDirectory() as folder:
            (Path(folder) / "TuanIsland.exe").write_bytes(b"isolated test marker")
            try:
                with winreg.CreateKey(winreg.HKEY_CURRENT_USER, registry_path) as registration:
                    winreg.SetValueEx(registration, "DisplayVersion", 0, winreg.REG_SZ, "0.50-dev r32 local QA")
                    winreg.SetValueEx(registration, "InstallLocation", 0, winreg.REG_SZ, folder)
                run = subprocess.run(
                    ["powershell.exe", "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "RemoteSigned",
                     "-EncodedCommand", base64.b64encode(script.encode("utf-16-le")).decode("ascii")],
                    capture_output=True, text=True, timeout=30,
                    env=os.environ | {"SETUP_UPDATE_SCRIPT": str(helper),
                                      "SETUP_UPDATE_KEY": str(helper.parent.parent / "update-release-public.pem"),
                                      "SETUP_TEST_PRODUCT": product, "SETUP_TEST_INSTALL": folder},
                )
                self.assertEqual(run.returncode, 0, run.stderr or run.stdout)
            finally:
                winreg.DeleteKey(winreg.HKEY_CURRENT_USER, registry_path)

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

        function Copy-TrustedHttps($Address, $Destination, $Limit, $Hosts, $Seconds, $Progress) {
            [byte[]]$content = [Text.Encoding]::ASCII.GetBytes('abc')
            $Destination.Write($content, 0, 1)
            if ($Progress) { $null = & $Progress $Destination.Position $Limit $false }
            $Destination.Write($content, 1, 2)
            if ($Progress) { $null = & $Progress $Destination.Position $Limit $true }
        }
        $env:LOCALAPPDATA = Join-Path $root 'cancelled-update'
        $cancelled = $false
        try {
            $null = Receive-VerifiedInstaller $update.Installer {
                param($position)
                if ($position -gt 0) { throw [OperationCanceledException]::new() }
            }
        } catch [OperationCanceledException] { $cancelled = $true }
        if (-not $cancelled -or @(Get-ChildItem $env:LOCALAPPDATA -Recurse -File).Count -ne 0) {
            throw 'Cancelling must propagate and remove all partially downloaded files.'
        }
        $env:LOCALAPPDATA = Join-Path $root 'completed-update'
        $seen = [Collections.Generic.List[long]]::new()
        $download = Receive-VerifiedInstaller $update.Installer { param($position) $seen.Add($position) }
        if (-not (Test-InstallerFile $download $update.Installer) -or ($seen -join ',') -ne '0,1,3') {
            throw 'The progress callback must trace the download that was verified.'
        }
        $cached = Receive-VerifiedInstaller $update.Installer { throw 'A verified cache hit must not download again.' }
        if ($cached -ne $download) { throw 'Expected the same verified cache path.' }

        function Receive-InstallerWithProgress($Installer) { Receive-VerifiedInstaller $Installer }
        $script:attempts = 0
        $script:retries = 0
        $script:launches = 0
        function Copy-TrustedHttps($Address, $Destination, $Limit, $Hosts, $Seconds, $Progress) {
            $script:attempts++
            if ($script:attempts -eq 1) {
                $Destination.WriteByte(97)
                throw [IO.IOException]::new('Simulated disconnect.')
            }
            $data = [Text.Encoding]::ASCII.GetBytes($(if ($script:attempts -eq 2) { 'xyz' } else { 'abc' }))
            $Destination.Write($data, 0, $data.Length)
        }
        function Start-Process($FilePath) {
            if (-not (Test-InstallerFile $FilePath $update.Installer)) { throw 'Unverified installer reached launch.' }
            $script:launches++
        }
        $env:LOCALAPPDATA = Join-Path $root 'retried-update'
        $opened = Open-SetupUpdate $update.Installer {
            $script:retries++
            if (@(Get-ChildItem $env:LOCALAPPDATA -Recurse -File).Count -ne 0) {
                throw 'Failed attempt left unverified data in the cache.'
            }
            $script:retries -le 2
        }
        if (-not $opened -or $script:attempts -ne 3 -or $script:retries -ne 2 -or $script:launches -ne 1) {
            throw 'Setup did not recover from a disconnect and then a checksum mismatch.'
        }
        $env:LOCALAPPDATA = Join-Path $root 'declined-retry'
        $script:attempts = 0
        if ((Open-SetupUpdate $update.Installer { $false }) -or $script:attempts -ne 1 -or $script:launches -ne 1) {
            throw 'Declining a retry must return control without launching a newer installer.'
        }
        function Receive-InstallerWithProgress($Installer) { throw [OperationCanceledException]::new() }
        if (Open-SetupUpdate $update.Installer { throw 'User cancellation opened the retry prompt.' }) {
            throw 'Cancellation must return control without starting another installer.'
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
