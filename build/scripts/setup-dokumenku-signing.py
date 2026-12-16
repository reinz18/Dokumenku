#!/usr/bin/env python3
"""One-time signing setup. Run on a trusted computer; never add the output to Git."""
import argparse
import base64
import hashlib
import json
import os
from pathlib import Path
import secrets
import subprocess
import tempfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("backup", type=Path, help="Private backup filename, outside the Git checkout")
    parser.add_argument("--upload", action="store_true", help="Set the Actions secret using authenticated GitHub CLI")
    args = parser.parse_args()
    backup = args.backup.expanduser().resolve()
    if backup.exists():
        parser.error("Backup already exists. Never generate a replacement for an existing signing key.")
    if any((parent / ".git").exists() for parent in backup.parents):
        parser.error("Choose a private backup path outside any Git checkout.")
    if args.upload:
        # Refuse to replace an existing secret; losing a signing key breaks upgrades.
        existing = subprocess.check_output(
            ["gh", "secret", "list", "--repo", "reinz18/Dokumenku", "--json", "name"], text=True
        )
        if any(item["name"] == "DOKUMENKU_SIGNING_BUNDLE" for item in json.loads(existing)):
            parser.error("DOKUMENKU_SIGNING_BUNDLE already exists. Do not rotate it.")
    password = secrets.token_urlsafe(36)
    with tempfile.TemporaryDirectory() as folder:
        temp = Path(folder)
        password_file = temp / "password"
        password_file.write_text(password + "\n", encoding="utf-8")
        password_file.chmod(0o600)
        key = temp / "key.p12"
        subprocess.run([
            "keytool", "-genkeypair", "-noprompt", "-storetype", "PKCS12", "-keystore", str(key),
            "-storepass:file", str(password_file), "-alias", "dokumenku", "-keyalg", "RSA", "-keysize", "3072",
            "-validity", "10000", "-dname", "CN=DokumenKu Android Signing, O=DokumenKu"
        ], check=True)
        cert = subprocess.check_output([
            "keytool", "-exportcert", "-storetype", "PKCS12", "-keystore", str(key),
            "-storepass:file", str(password_file), "-alias", "dokumenku"
        ])
        with os.fdopen(os.open(backup, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "w", encoding="utf-8") as out:
            json.dump({"keystore": base64.b64encode(key.read_bytes()).decode("ascii"), "password": password}, out, separators=(",", ":"))
            out.write("\n")
        print("Private backup saved:", backup)
        print("Public certificate SHA-256:", hashlib.sha256(cert).hexdigest())
    if args.upload:
        with backup.open("rb") as source:
            subprocess.run(["gh", "secret", "set", "DOKUMENKU_SIGNING_BUNDLE", "--repo", "reinz18/Dokumenku"], stdin=source, check=True)
        print("Repository secret configured. Keep the original private backup offline.")
    else:
        print("Set the entire private backup content as DOKUMENKU_SIGNING_BUNDLE in Repository Actions secrets. Never disclose it.")


if __name__ == "__main__":
    main()
