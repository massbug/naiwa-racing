import io
import lzma
from pathlib import Path
import struct
import tempfile
import unittest
from unittest.mock import patch
import zipfile

import bake


class ProfileTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.ready = lzma.decompress(bake.PROFILE.read_bytes())
        with zipfile.ZipFile(io.BytesIO(cls.ready)) as profile:
            cls.records = {key: profile.read(key) for key in profile.namelist()}

    def test_release_profile(self):
        self.assertEqual(bake.digest(self.ready), bake.PREPARED_HASH)
        self.assertEqual(bake.inspect(self.records), {
            "records": 131, "variants": 1128, "scenes": {"fp16": 49, "fp32": 49}})
        for data in self.records.values():
            self.assertEqual(bake.canonical(data), data)

    def test_finish_preload_is_required_even_when_counts_match(self):
        records = self.records.copy()
        for group in bake.GROUPS.values():
            prefix = f"{bake.SCENE}/{group}/"
            data = records.pop(prefix + bake.FINISH)
            self.assertEqual(sum(bool(v) for v in bake.variants(data)), 10)
            records[prefix + "0" * 40 + ".vulkan.cache"] = data
        with self.assertRaisesRegex(ValueError, "finish banner"):
            bake.inspect(records)

    def test_offline_miss_hit_and_repair(self):
        with tempfile.TemporaryDirectory() as root:
            cache = Path(root) / "cached.zip"
            expected, report = bake.prepare(bake.PROFILE, cache)
            self.assertEqual(report["cache"], "miss")
            with patch.object(lzma, "decompress", side_effect=AssertionError):
                actual, report = bake.prepare(bake.PROFILE, cache)
                self.assertEqual(actual, expected)
                self.assertEqual(report["cache"], "hit")
            cache.write_bytes(b"corrupt")
            self.assertEqual(bake.prepare(bake.PROFILE, cache)[1]["cache"], "miss")
            self.assertEqual(cache.read_bytes(), self.ready)
            with self.assertRaisesRegex(ValueError, "Incorrect Android shader profile"):
                bake.prepare(cache, cache)

    def test_reject_incomplete_or_foreign_profiles(self):
        missing = dict(self.records)
        del missing[next(key for key in missing if key.startswith(bake.SCENE + "/"))]
        with self.assertRaisesRegex(ValueError, "FP16 and FP32"):
            bake.inspect(missing)
        with self.assertRaisesRegex(ValueError, "Only Vulkan"):
            bake.inspect({"vulkan/pipelines.mobile.apple_m3.cache": b"driver"})
        with self.assertRaisesRegex(ValueError, "Vulkan reflection"):
            bake.check_shader(bytes(84))

    def test_reflection_padding_only(self):
        data = next(blob for blob in self.records.values() if struct.unpack_from("<I", blob, 12)[0])
        changed = data[:96] + b"ABCD" + data[100:]
        self.assertEqual(bake.canonical(changed), data)
        # The shader count is not padding. Never accept a zero-stage container.
        with self.assertRaisesRegex(ValueError, "stage count"):
            bake.canonical(data[:32] + bytes(4) + data[36:])

    def test_unknown_template_is_not_patched(self):
        with tempfile.TemporaryDirectory() as root:
            base = Path(root) / "base.apk"
            with zipfile.ZipFile(base, "w") as archive:
                archive.writestr("lib/arm64-v8a/libgodot_android.so", b"another engine")
            target = base.with_name("baked.apk")
            with self.assertRaisesRegex(ValueError, "template"):
                bake.bake(base, target, Path(root))
            self.assertFalse(target.exists())
