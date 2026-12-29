"""Check the build cache without signing, rendering, or opening a game."""
import io
import os
from pathlib import Path
import tarfile
import tempfile
import unittest
from unittest.mock import patch
import zipfile

import metal_profile as profile


class MetalProfileCacheTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.source = self.root / "test.tar.xz"
        # A disabled slot exercises the real archive path without libzstd.
        name = "SceneShaderRD/" + "a" * 64 + "/" + "b" * 40 + ".metal.cache"
        self.key = profile.DIRECTORY + name
        self.group = b"GDSC" + profile.u(4) + profile.u(1) + profile.u(0)
        with tarfile.open(self.source, mode="w:xz", preset=0) as archive:
            item = tarfile.TarInfo(name)
            item.size = len(self.group)
            archive.addfile(item, io.BytesIO(self.group))
        self.expected = profile.packed_profile({self.key: self.group})
        digest = profile.sha(self.source.read_bytes()).hex()
        self.cache = self.root / "metal" / (digest + ".zip")
        for change in (patch.multiple(profile, PROFILE=self.source, PROFILE_HASH=digest,
                                      PREPARED_HASH=profile.sha(self.expected).hex(), GROUPS=1, COUNT=1),
                       patch.object(profile, "Zstd"),
                       patch.dict(os.environ, NAIWA_SHADER_CACHE=str(self.root))):
            change.start()
            self.addCleanup(change.stop)

    def test_miss_then_hit_skips_conversion(self):
        self.assertEqual(profile.prepared_profile(), self.expected)
        self.assertEqual(self.cache.read_bytes(), self.expected)
        with patch.object(profile, "prepare", side_effect=AssertionError("Cache missed")):
            self.assertEqual(profile.prepared_profile(), self.expected)

    def test_truncation_and_substitution_rebuild(self):
        self.cache.parent.mkdir()
        for bad in (self.expected[:-1], profile.packed_profile({self.key: self.group + b"!"})):
            self.cache.write_bytes(bad)
            self.assertEqual(profile.prepared_profile(), self.expected)
            self.assertEqual(self.cache.read_bytes(), self.expected)

    def test_hit_cannot_mask_a_changed_source(self):
        profile.prepared_profile()
        self.source.write_bytes(b"untrusted")
        with self.assertRaisesRegex(ValueError, "Unexpected M3 profile"):
            profile.prepared_profile()

    def test_failed_atomic_publish_preserves_previous_file(self):
        self.cache.parent.mkdir()
        self.cache.write_bytes(b"old")
        with patch.object(profile.os, "replace", side_effect=OSError("No space")):
            self.assertEqual(profile.prepared_profile(), self.expected)
        self.assertEqual(self.cache.read_bytes(), b"old")
        self.assertEqual(list(self.cache.parent.iterdir()), [self.cache])

    def test_both_bundles_get_the_same_records(self):
        profile.prepared_profile()
        for name in ("portable", "m3"):
            resources = self.root / name / "Contents/Resources"
            resources.mkdir(parents=True)
            (resources / "game.pck").touch()
        info = dict(CFBundleIdentifier="com.naiwa.racing", LSMinimumSystemVersionByArchitecture={})
        (self.root / "m3/Contents/Info.plist").write_bytes(profile.plistlib.dumps(info))
        with patch.object(profile, "assemble") as assemble:
            profile.apply_profile(self.root / "m3", self.root / "portable")
        portable, m3 = assemble.call_args_list
        self.assertEqual(portable.args[1], {profile.OPTIONAL: self.expected})
        with zipfile.ZipFile(io.BytesIO(self.expected)) as archive:
            self.assertEqual(m3.args[1], {self.key: archive.read(self.key)})


if __name__ == "__main__":
    unittest.main()
