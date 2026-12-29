"""Exercise PCK assembly and failure handling without executing the game."""
import hashlib
import json
from pathlib import Path
import struct
import tempfile
import unittest
from unittest.mock import patch

import bake


def shader(compressed=False):
    # One empty set, one uniform in the second, one specialization and one stage.
    header = bytearray(96 + 2 * 16)
    struct.pack_into("<4s4I", header, 0, b"GRSC", 2, 0x43443344, 1, 1)
    struct.pack_into("<I", header, 32, 1)
    struct.pack_into("<I", header, 60, 2)
    struct.pack_into("<II", header, 72, 1, 3)
    header += b"abc\0" + struct.pack("<II", 0, 1) + bytes(44 + 40 + 4)
    raw = b"DXBC" + bytes(128) + b"DXIL"
    code = raw
    if compressed:
        from compression import zstd
        code = zstd.compress(raw)
    header += struct.pack("<4I", 0, len(code), int(compressed), len(raw))
    return header + code + bytes(-len(code) % 4) + struct.pack("<II", 4, 0) + b"DXBC"


def group():
    blob = shader()
    return struct.pack("<4s4I", b"GDSC", 4, 2, 0, len(blob)) + blob


class BakingTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.exe = Path(temp.name) / "NaiwaRacing.exe"
        self.exe.write_bytes(b"release template")
        self.pack = self.exe.with_suffix(".pck")
        data = b"game"
        head = struct.pack("<4s5IQQ", b"GDPC", 4, 4, 7, 2, 2, 112, 128)
        entry = struct.pack("<II4sQQ16sI", 1, 4, b"test", 0, len(data),
                            hashlib.md5(data).digest(), 0)
        self.pack.write_bytes(head.ljust(112, b"\0") + data.ljust(16, b"\0") + entry)
        self.original = self.pack.read_bytes()

    def render(self, args, env, timeout):
        self.assertNotIn("--headless", args)
        self.assertNotIn("--main-pack", args)
        self.assertEqual(Path(args[0]).read_bytes(), self.exe.read_bytes())
        self.assertIn("--startup-check", args)
        root = Path(env["APPDATA"])
        self.assertFalse(list(root.iterdir()))
        Path(env["NAIWA_STARTUP"]).write_text(json.dumps(dict(
            driver="d3d12", renderer="forward_plus", gpu="test", display="Windows",
            resolution="(1440, 810)", taa=True, scale=0.8,
            tutorial=True, draws=8, quality=1, first_3d_ms=10, total_ms=20, visible_ms=70)))
        log = Path(args[args.index("--log-file") + 1])
        if root.name == "base":
            folder = root / "Godot/app_userdata/奶蛙飞车/shader_cache" / bake.SCENE / ("1" * 64)
            folder.mkdir(parents=True)
            (folder / ("2" * 40 + ".d3d12.cache")).write_bytes(group())
            (folder / "pipeline.bin").write_bytes(b"adapter-specific data")
            log.write_text("")
        else:
            self.assertEqual(self.original, self.pack.read_bytes())
            self.assertNotEqual(Path(args[0]).with_suffix(".pck").read_bytes(), self.original)
            log.write_text(f"Loading cache for shader {bake.SCENE}, variant 1")

    def test_only_verified_dxil_is_added(self):
        with patch.object(bake.offscreen, "run", self.render):
            report = bake.bake(self.exe)
        self.assertEqual((1, 1), (report["groups"], report["variants"]))
        entries, _, _ = bake.catalog(self.pack)
        self.assertEqual(len(entries), 2)
        with self.pack.open("rb") as stream:
            self.assertEqual(bake.load(stream, entries["test"]), b"game")
        with self.assertRaisesRegex(ValueError, "unbaked"):
            bake.bake(self.exe)

    def test_no_cache_hit_keeps_original(self):
        def miss(args, env, timeout):
            self.render(args, env, timeout)
            Path(args[args.index("--log-file") + 1]).write_text("")
        with patch.object(bake.offscreen, "run", miss):
            with self.assertRaisesRegex(ValueError, "did not load"):
                bake.bake(self.exe)
        self.assertEqual(self.pack.read_bytes(), self.original)

    def test_dummy_renderer_stops_before_packaging(self):
        def dummy(args, env, timeout):
            self.render(args, env, timeout)
            result = Path(env["NAIWA_STARTUP"])
            result.write_text(result.read_text().replace("d3d12", "dummy"))
        with patch.object(bake.offscreen, "run", dummy):
            with self.assertRaisesRegex(ValueError, "D3D12 startup failed"):
                bake.bake(self.exe)
        self.assertEqual(self.pack.read_bytes(), self.original)

    def test_malformed_nonempty_variant_rejected(self):
        empty = shader()
        struct.pack_into("<I", empty, 16, 0)
        for blob in [empty, shader()[:-1], shader().replace(b"DXIL", b"MTLB")]:
            with self.assertRaises(ValueError):
                bake.valid(blob)

    @unittest.skipUnless(bake.sys.version_info >= (3, 14), "Zstandard stdlib")
    def test_zstd(self):
        self.assertTrue(bake.valid(shader(compressed=True)))


if __name__ == "__main__":
    unittest.main()
