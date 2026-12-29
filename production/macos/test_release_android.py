"""Check the release signer and payload without an Android SDK or signing key."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch
import zipfile

import portable


def certificate(label, digest=portable.CERTIFICATE):
    return f"{label} certificate SHA-256 digest: {digest}\n"


class AndroidReleaseTest(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        sdk = Path(work.name)
        self.tools = sdk / "build-tools" / "37.0.0"
        self.tools.mkdir(parents=True)
        self.apk = sdk / portable.ANDROID
        with zipfile.ZipFile(self.apk, "w") as apk:
            apk.writestr("AndroidManifest.xml", b"manifest")
            apk.writestr("classes.dex", b"code")
        self.expected = portable.payload(self.apk)
        env = patch.dict(os.environ, ANDROID_HOME=str(sdk))
        env.start()
        self.addCleanup(env.stop)

    def verify(self, output):
        with patch.object(subprocess, "check_output", return_value=output) as check:
            portable.verify_android(self.apk, self.expected)
            check.assert_called_once_with(
                [self.tools / "apksigner", "verify", "--print-certs", self.apk], text=True)

    def test_build_tools_output(self):
        for label in ("Signer #1", "V3.0 Signer:",
                      "V3.0 Signer: (minSdkVersion=24, maxSdkVersion=2147483647)"):
            with self.subTest(label=label):
                self.verify(f"{label} certificate DN: CN=Naiwa Racing\n" + certificate(label))

    def test_require_one_pinned_signer(self):
        valid = certificate("V3.0 Signer:")
        for output in ("", certificate("Signer #2"), certificate("Source Stamp Signer:"),
                       certificate("V3.0 Signer:", "0" * 64), valid + valid,
                       valid + certificate("V3.1 Signer:", "0" * 64),
                       valid + certificate("Unknown Signer:"),
                       certificate("Signer #1") + certificate("Signer #2"),
                       valid.replace("certificate", "public key")):
            with self.subTest(output=output), self.assertRaisesRegex(ValueError, "certificate"):
                self.verify(output)

    def test_modified_payload(self):
        with zipfile.ZipFile(self.apk, "a") as apk:
            apk.writestr("extra", b"additional data")
        with self.assertRaisesRegex(ValueError, "unsigned build"):
            self.verify(certificate("V3.0 Signer:"))

    def test_failed_verification(self):
        error = subprocess.CalledProcessError(1, "apksigner")
        with patch.object(subprocess, "check_output", side_effect=error), \
                self.assertRaises(subprocess.CalledProcessError):
            portable.verify_android(self.apk, self.expected)
