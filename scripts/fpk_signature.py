"""Verify an fnpack v1 signature and its complete inventory against the imported certificate."""
import base64
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys
import tarfile
import tempfile


def imported_fingerprint():
    status = subprocess.check_output(["fnpack", "cert", "status"], text=True)
    match = re.search(r"^\s*SHA256:\s*((?:[0-9a-f]{2}:){31}[0-9a-f]{2})\s*$", status, re.I | re.M)
    if not match:
        raise ValueError("fnpack has no imported developer certificate fingerprint")
    return match[1].replace(":", "").lower()


def verify_signature(package):
    expected = imported_fingerprint()
    with tarfile.open(package, "r:gz") as archive:
        files = {}
        for member in archive:
            if member.isdir():
                continue
            if not member.isfile() or member.name in files:
                raise ValueError(f"Unexpected archive member: {member.name}")
            files[member.name] = member

        def metadata(name):
            member = files.pop("META-INF/" + name, None)
            if not member or member.size > 1024 * 1024:
                raise ValueError(f"Missing or oversized signature metadata: {name}")
            return archive.extractfile(member).read()

        index = metadata("checksums.json")
        cert = metadata("developer.crt")
        signature = json.loads(metadata("signature.json"))
        der = subprocess.check_output(["openssl", "x509", "-outform", "DER"], input=cert)
        fingerprint = hashlib.sha256(der).hexdigest()
        if fingerprint != expected or signature["certificate_sha256"] != fingerprint:
            raise ValueError("FPK signer differs from the imported developer certificate")
        if signature["version"] != 1 or signature["algorithm"] != "RSA-SHA256":
            raise ValueError("Unsupported FPK signature format")

        with tempfile.TemporaryDirectory() as work:
            key = Path(work) / "public.pem"
            key.write_bytes(subprocess.check_output(["openssl", "x509", "-pubkey", "-noout"], input=cert))
            sig = Path(work) / "signature.bin"
            sig.write_bytes(base64.b64decode(signature["signature"], validate=True))
            signed_data = b"FNPACK-SIGNATURE-V1\n" + fingerprint.encode("ascii") + b"\n" + index
            subprocess.run(["openssl", "dgst", "-sha256", "-verify", key, "-signature", sig],
                           input=signed_data, stdout=subprocess.DEVNULL, check=True)

        checksums = json.loads(index)
        if checksums["version"] != 1 or checksums["hash"] != "sha256":
            raise ValueError("Unsupported FPK checksum format")
        for entry in checksums["files"]:
            member = files.pop(entry["path"], None)
            if not member or hashlib.file_digest(archive.extractfile(member), "sha256").hexdigest() != entry["sha256"]:
                raise ValueError(f"Signed file mismatch: {entry['path']}")
        if files:
            raise ValueError(f"Unsigned files in FPK: {sorted(files)}")
    return fingerprint


if __name__ == "__main__":
    print("Verified developer signature:", verify_signature(Path(sys.argv[1])))
