"""Build the Windows update manifest from a finished release ZIP."""
import argparse
import base64
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import stat
from urllib.parse import unquote, urlsplit
from zipfile import BadZipFile, ZipFile

VERSION = re.compile(r"([0-9]{1,9})\.([0-9]{1,9})(?:\.([0-9]{1,9}))?(?:[-+][0-9A-Za-z.-]+)?")
CLIENTS = {"TuanIsland.exe", "糰糰島.exe"}
LOCK_LIBRARY = "island_world_lock.dll"


def version_parts(version):
    match = VERSION.fullmatch(version)
    if not match:
        raise ValueError(f"Invalid game version: {version}")
    return tuple(int(component or 0) for component in match.groups())


def https_url(value):
    if any(ord(char) <= 32 or ord(char) == 127 for char in value) or any(char in value for char in "\\?#"):
        raise ValueError("Release URLs must be plain HTTPS URLs")
    url = urlsplit(value)
    if url.scheme != "https" or not url.hostname or url.username is not None or "%" in url.netloc:
        raise ValueError("Release URLs must be plain HTTPS URLs")
    return url


def packaged_version(release_metadata):
    version = release_metadata["version"]
    version_parts(version)
    build = release_metadata.get("build")
    if not version.endswith("-dev") or version.count(".") != 1 or build is None:
        return version
    if type(build) not in (int, float) or not 1 <= build <= 999999 or int(build) != build:
        raise ValueError("The development build must be a whole number between 1 and 999999")
    return f"{version.removesuffix('-dev')}.{int(build)}-dev"


INSTALLER_REPOSITORY = "/and910805/tuan-island/releases/download"
INSTALLER_MAX_BYTES = 512 * 1024 * 1024


def installer_metadata(installer, installer_url, release_metadata):
    version = release_metadata["version"]
    build = release_metadata.get("build")
    version_parts(version)
    if not version.endswith("-dev") or type(build) not in (int, float) or not 1 <= build <= 999999 or int(build) != build:
        raise ValueError("Installer metadata is only supported for development builds with a whole build number")
    tag = f"v{version}-r{int(build)}"
    name = f"TuanIslandSetup-{version}-r{int(build)}.exe"
    if installer_url != f"https://github.com{INSTALLER_REPOSITORY}/{tag}/{name}":
        raise ValueError("Installer URL must be the exact GitHub release asset for this development build")
    if installer.name != name:
        raise ValueError("Installer file must use the exact release asset name")
    with installer.open("rb") as stream:
        info = os.fstat(stream.fileno())
        if not stat.S_ISREG(info.st_mode) or not 1 <= info.st_size <= INSTALLER_MAX_BYTES:
            raise ValueError("Installer must be a regular file between 1 byte and 512 MiB")
        sha256 = hashlib.file_digest(stream, "sha256").hexdigest()
        if os.fstat(stream.fileno()).st_size != info.st_size:
            raise ValueError("Installer changed while it was being hashed")
    return {"url": installer_url, "bytes": info.st_size, "sha256": sha256}


def build_manifest(archive, release_metadata, minimum, download_url, archive_url, installer=None, installer_url=None):
    if (installer is None) != (installer_url is None):
        raise ValueError("--installer and --installer-url must be provided together")
    latest = packaged_version(release_metadata)
    if version_parts(minimum) > version_parts(latest):
        raise ValueError("The minimum version cannot be higher than the packaged release")
    https_url(download_url)
    file_url = https_url(archive_url)
    if unquote(PurePosixPath(file_url.path).name) != archive.name:
        raise ValueError("Archive URL must name the exact Windows package")
    with ZipFile(archive) as package:
        entries = [item.filename for item in package.infolist() if not item.is_dir()]
        if any("\\" in name or ":" in name or any(part in ("", ".", "..") for part in name.split("/")) for name in entries):
            raise ValueError("The ZIP contains an invalid Windows install path")
        if len({name.casefold() for name in entries}) != len(entries):
            raise ValueError("The ZIP repeats a Windows install path")
        files = {PurePosixPath(name) for name in entries}
        clients = [item for item in files if item.name in CLIENTS]
        if len(clients) != 1 or clients[0].with_name(LOCK_LIBRARY) not in files:
            raise ValueError("The ZIP must contain one game executable with its storage DLL beside it")
        damaged = package.testzip()
        if damaged is not None:
            raise ValueError(f"The ZIP failed integrity validation: {damaged}")
        binaries = {}
        for entry, output in ((clients[0], "TuanIsland.exe"), (clients[0].with_name(LOCK_LIBRARY), LOCK_LIBRARY)):
            with package.open(str(entry)) as stream:
                binaries[output] = hashlib.file_digest(stream, "sha256").hexdigest()
    with archive.open("rb") as stream:
        size = os.fstat(stream.fileno()).st_size
        sha256 = hashlib.file_digest(stream, "sha256").hexdigest()
    manifest = {
        "latest_version": latest,
        "minimum_version": minimum,
        "download_url": download_url,
        "windows_archive_url": archive_url,
        "windows_archive_bytes": size,
        "windows_archive_sha256": sha256,
        "windows_binary_sha256": binaries,
    }
    if installer is not None:
        manifest["windows_installer"] = installer_metadata(installer, installer_url, release_metadata)
    return manifest


def sign_manifest(payload, signing_key_path):
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import padding, rsa

    key = serialization.load_pem_private_key(signing_key_path.read_bytes(), password=None)
    if not isinstance(key, rsa.RSAPrivateKey) or key.key_size < 2048:
        raise ValueError("The release signing key must be RSA with at least 2048 bits")
    signature = key.sign(payload, padding.PKCS1v15(), hashes.SHA256())
    return {
        "algorithm": "rsa-sha256",
        "payload": base64.b64encode(payload).decode("ascii"),
        "signature": base64.b64encode(signature).decode("ascii"),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archive", type=Path, required=True)
    parser.add_argument("--release", type=Path, required=True, help="release.json used for the export")
    parser.add_argument("--minimum-version", required=True)
    parser.add_argument("--download-url", required=True)
    parser.add_argument("--archive-url", required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--signing-key", type=Path, help="Private release key in PEM format")
    parser.add_argument("--installer", type=Path, help="Windows installer EXE (requires --installer-url and --signing-key)")
    parser.add_argument("--installer-url", help="HTTPS GitHub release URL for the installer")
    args = parser.parse_args()
    if (args.installer is None) != (args.installer_url is None):
        parser.error("--installer and --installer-url must be provided together")
    if args.installer is not None and not args.signing_key:
        parser.error("Installer metadata requires --signing-key")
    try:
        metadata = json.loads(args.release.read_text(encoding="utf-8"))
        manifest = build_manifest(
            args.archive, metadata, args.minimum_version, args.download_url, args.archive_url,
            args.installer, args.installer_url,
        )
        if args.signing_key:
            payload = json.dumps(manifest, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
            manifest = sign_manifest(payload, args.signing_key)
        args.output.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    except (BadZipFile, ImportError, ValueError, OSError, KeyError, TypeError) as exc:
        parser.error(str(exc))


if __name__ == "__main__":
    main()
