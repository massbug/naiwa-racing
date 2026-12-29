import hashlib
from pathlib import Path
import struct
import tempfile
import unittest
import zipfile

import apk


def metadata(name, blob):
    path = name.encode("utf-8")
    n = (len(path) + 3) & ~3
    return struct.pack(f"<I{n}sQQ16sI", n, path, 0, len(blob), hashlib.md5(blob).digest(), 0)


class ApkTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        root = Path(folder.name)
        self.base = root / "original.apk"
        self.target = root / "baked.apk"
        self.lib = "lib/arm64-v8a/libgodot_android.so"
        self.key = f"SceneForwardMobileShaderRD/{'1' * 64}/{'a' * 40}.vulkan.cache"
        self.records = {self.key: b"shader", self.key.replace("SceneForwardMobile", "Sky"): b"sky"}
        self.header = struct.pack("<4s5IQQ64xI", b"GDPC", 4, 4, 7, 2, 6, 0, 104, 1)
        self.index = self.header + metadata("project.binary", b"settings")
        self.export()

    def export(self, extra=None):
        files = {"AndroidManifest.xml": b"manifest", "classes.dex": b"dex",
                 self.lib: b"native engine" * 200, "META-INF/example.version": b"1.0",
                 "assets/project.binary": b"settings", apk.INDEX: self.index,
                 "assets/_cl_": b"args"}
        files.update(extra or {})
        with zipfile.ZipFile(self.base, "w") as archive:
            for name, blob in files.items():
                archive.writestr(name, blob, zipfile.ZIP_DEFLATED if name == self.lib else zipfile.ZIP_STORED)

    def test_native_library_and_index(self):
        raw = self.base.read_bytes()
        apk.inject(self.base, self.target, self.records)
        self.assertEqual(raw, self.base.read_bytes())
        with zipfile.ZipFile(self.base) as source, zipfile.ZipFile(self.target) as baked:
            offset = source.getinfo(apk.INDEX).header_offset
            self.assertEqual(raw[:offset], self.target.read_bytes()[:offset])
            self.assertEqual(baked.getinfo(self.lib).compress_type, zipfile.ZIP_DEFLATED)
            self.assertEqual(baked.read("assets/_cl_"), b"args")
            expected = self.header[:104] + struct.pack("<I", 3) + self.index[108:]
            for name, blob in sorted(self.records.items()):
                expected += metadata(".godot/shader_cache/" + name, blob)
                entry = "assets/.godot/shader_cache/" + name
                self.assertEqual(baked.read(entry), blob)
                self.assertEqual(baked.getinfo(entry).compress_type, zipfile.ZIP_STORED)
            self.assertEqual(baked.read(apk.INDEX), expected)
        with self.assertRaises(ValueError):
            apk.inject(self.target, self.base, self.records)
        self.assertEqual(self.base.read_bytes(), raw)

    def test_damaged_indices_leave_target_unchanged(self):
        self.target.write_bytes(b"prior")
        for bad in (self.index[1:], self.index[:-1], self.index + b"x",
                    self.index.replace(b"GDPC", b"XXXX"),
                    self.header + metadata("project.binary", b"different")):
            self.export({apk.INDEX: bad})
            with self.assertRaises(ValueError):
                apk.inject(self.base, self.target, self.records)
            self.assertEqual(self.target.read_bytes(), b"prior")

    def test_reject_unknown_paths_and_in_place_writes(self):
        for records in ({}, {"../" + self.key: b"x"}, {self.key: b""},
                        {"pipelines.mobile.apple_m3.cache": b"driver-specific"},
                        {self.key.replace("vulkan", "metal"): b"metal"}):
            with self.assertRaises(ValueError):
                apk.inject(self.base, self.target, records)
            self.assertFalse(self.target.exists())
        with self.assertRaises(ValueError):
            apk.inject(self.base, self.base, self.records)

    def test_no_signed_apks(self):
        self.export({"META-INF/CERT.SF": b"sig"})
        with self.assertRaisesRegex(ValueError, "unsigned"):
            apk.inject(self.base, self.target, self.records)
        self.export()
        with zipfile.ZipFile(self.base) as archive:
            start = archive.start_dir
        data = bytearray(self.base.read_bytes())
        data[start - 16:start] = b"APK Sig Block 42"
        self.base.write_bytes(data)
        with self.assertRaisesRegex(ValueError, "unsigned"):
            apk.inject(self.base, self.target, self.records)

    def test_reject_changed_original_and_baked_data(self):
        apk.inject(self.base, self.target, self.records)
        alternate = self.target.with_name("tampered.apk")
        for change in ("assets/_cl_", apk.PREFIX + self.key, apk.INDEX):
            with zipfile.ZipFile(self.target) as baked, zipfile.ZipFile(alternate, "w") as out:
                for item in baked.infolist():
                    blob = baked.read(item)
                    out.writestr(item, b"x" * len(blob) if item.filename == change else blob)
            with self.assertRaises(ValueError):
                apk.verify(self.base, alternate, self.records)


if __name__ == "__main__":
    unittest.main()
