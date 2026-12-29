"""Exercise PCK assembly and failure handling without executing the game."""
import hashlib
import json
from pathlib import Path
import struct
import tempfile
import time
import unittest
from unittest.mock import patch
import zlib

import bake
import summary


def container(tag):
    return struct.pack("<4s16x4I4sI", b"DXBC", 1, 172, 1, 36, tag, 128) + bytes(128)


def shader(compressed=False):
    # One empty set, one uniform in the second, one specialization and one stage.
    header = bytearray(96 + 2 * 16)
    struct.pack_into("<4s4I", header, 0, b"GRSC", 2, 0x43443344, 1, 1)
    struct.pack_into("<I", header, 32, 1)
    struct.pack_into("<I", header, 60, 2)
    struct.pack_into("<II", header, 72, 1, 3)
    header += b"abc\0" + struct.pack("<II", 0, 1) + bytes(44 + 40 + 4)
    raw = container(b"DXIL")
    code = raw
    if compressed:
        from compression import zstd
        code = zstd.compress(raw)
    header += struct.pack("<4I", 0, len(code), int(compressed), len(raw))
    signature = container(b"RTS0")
    return (header + code + bytes(-len(code) % 4)
            + struct.pack("<II", len(signature), zlib.crc32(signature)) + signature)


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
        started = time.time_ns()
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
            self.assertNotEqual(Path(args[0]).with_suffix(".pck").read_bytes(), self.original)
            log.write_text(f"Loading cache for shader {bake.SCENE}, variant 1")
        return started

    def test_only_verified_dxil_is_added(self):
        with patch.object(bake.offscreen, "run", self.render):
            report = bake.bake(self.exe)
        self.assertEqual((1, 1), (report["groups"], report["variants"]))
        self.assertEqual(report["base"]["scene_cache_writes"], 1)
        self.assertEqual(report["baked"]["scene_cache_writes"], 0)
        entries, _, _ = bake.catalog(self.pack)
        self.assertEqual(len(entries), 2)
        with self.pack.open("rb") as stream:
            self.assertEqual(bake.load(stream, entries["test"]), b"game")
        with self.assertRaisesRegex(ValueError, "unbaked"):
            bake.bake(self.exe)

    def test_no_cache_hit_keeps_original(self):
        def miss(args, env, timeout):
            started = self.render(args, env, timeout)
            Path(args[args.index("--log-file") + 1]).write_text("")
            return started
        with patch.object(bake.offscreen, "run", miss):
            with self.assertRaisesRegex(ValueError, "did not load"):
                bake.bake(self.exe)
        self.assertEqual(self.pack.read_bytes(), self.original)

    def test_warm_build_is_identical_without_rendering(self):
        cache = self.exe.parent / "cache"
        with patch.object(bake.offscreen, "run", self.render):
            cold = bake.bake(self.exe, cache)
        self.pack.write_bytes(self.original)
        with patch.object(bake.offscreen, "run", side_effect=AssertionError("unexpected launch")):
            warm = bake.bake(self.exe, cache)
        self.assertEqual((cold["cache"], cold["launches"]), ("miss", 2))
        self.assertEqual((warm["cache"], warm["launches"]), ("hit", 0))
        for field in ("key", "pack_sha256", "shader_sha256"):
            self.assertEqual(cold[field], warm[field])
        self.assertNotIn("baked", warm)
        self.assertEqual(warm["prior_base"], cold["base"])

    def test_corruption_and_template_change_rebake(self):
        cache = self.exe.parent / "cache"
        with patch.object(bake.offscreen, "run", self.render):
            cold = bake.bake(self.exe, cache)
            self.pack.write_bytes(self.original)
            (cache / cold["key"] / "capture.zip").write_bytes(b"truncated")
            repaired = bake.bake(self.exe, cache)
            self.assertEqual(repaired["cache"], "miss")
            self.assertEqual(cold["pack_sha256"], repaired["pack_sha256"])
            self.pack.write_bytes(self.original)
            self.exe.write_bytes(b"changed template")
            changed = bake.bake(self.exe, cache)
            self.assertNotEqual(cold["key"], changed["key"])
            self.assertEqual(changed["cache"], "miss")

    def test_no_cache_published_after_failed_render(self):
        cache = self.exe.parent / "cache"
        with patch.object(bake.offscreen, "run", self.render), \
                patch.object(bake, "verify_hits", side_effect=ValueError("failed verification")):
            with self.assertRaisesRegex(ValueError, "failed verification"):
                bake.bake(self.exe, cache)
        self.assertFalse(cache.exists())
        self.assertEqual(self.pack.read_bytes(), self.original)

    def test_resource_stamp_ignored_but_engine_code_matters(self):
        def stamp(text, version):
            data = bytearray(176)
            data[:2] = b"MZ"
            struct.pack_into("<I", data, 60, 64)
            struct.pack_into("<4sHH", data, 64, b"PE\0\0", 0x8664, 2)
            struct.pack_into("<8s4I", data, 88, b".text", 4, 4096, 4, 176)
            struct.pack_into("<8s4I", data, 128, b".rsrc", 4, 8192, 4, 180)
            self.exe.write_bytes(data + text + version)
            return bake.cache_key(self.exe)
        key = stamp(b"code", b"v1.0")
        self.assertEqual(key, stamp(b"code", b"v2.0"))
        self.assertNotEqual(key, stamp(b"edit", b"v2.0"))

    def test_scene_and_dynamic_materials_invalidate_the_key(self):
        def fingerprint(name, contents):
            entry = (112, len(contents), hashlib.md5(contents).digest())
            with patch.object(bake, "catalog", return_value=({name: entry}, 112, 128)):
                return bake.cache_key(self.exe)
        for name in ["ui/effects.gdc", "project.binary", "vehicle.scn",
                     ".godot/imported/shutter.res", "lighting.gdshaderinc", "pine.gdshader"]:
            self.assertNotEqual(fingerprint(name, b"old"), fingerprint(name, b"new"))
        self.assertEqual(fingerprint("vroom.sample", b"old"), fingerprint("vroom.sample", b"new"))

    def test_scene_cache_ignores_only_generated_ids(self):
        def scene(local, nodes):
            return (b"RSRC local://PackedScene_" + local + b"\0material"
                    + struct.pack("<II", 5, 9) + b"node_ids\0"
                    + struct.pack("<II", 32, len(nodes)) + nodes * 4
                    + struct.pack("<II", 5, 11) + b"conn_count\0")
        a = scene(b"5qawn", b"ab")
        b = scene(b"wxb48", b"cd")
        self.assertEqual(bake.stable_scene(a), bake.stable_scene(b))
        for other in [b.replace(b"material", b"modified"), scene(b"wxb48", b"cde"), b[:-1]]:
            self.assertNotEqual(bake.stable_scene(a), bake.stable_scene(other))
        self.assertEqual(bake.stable_scene(a[:-1]), a[:-1])
        def fingerprint(name, data):
            entry = (112, len(data), hashlib.md5(data).digest())
            with patch.object(bake, "catalog", return_value=({name: entry}, 112, 128)), \
                    patch.object(bake, "load", return_value=data):
                return bake.cache_key(self.exe)
        for scene_name in ["launch", "rally"]:
            name = ".godot/exported/133200997/export-" + "0"*32 + "-" + scene_name + ".scn"
            self.assertEqual(fingerprint(name, a), fingerprint(name, b))
            self.assertNotEqual(fingerprint(name, a), fingerprint(name, b.replace(b"material", b"modified")))
        self.assertNotEqual(fingerprint("vehicle.scn", a), fingerprint("vehicle.scn", b))

    def test_dummy_renderer_stops_before_packaging(self):
        def dummy(args, env, timeout):
            started = self.render(args, env, timeout)
            result = Path(env["NAIWA_STARTUP"])
            result.write_text(result.read_text().replace("d3d12", "dummy"))
            return started
        with patch.object(bake.offscreen, "run", dummy):
            with self.assertRaisesRegex(ValueError, "D3D12 startup failed"):
                bake.bake(self.exe)
        self.assertEqual(self.pack.read_bytes(), self.original)

    def test_malformed_nonempty_variant_rejected(self):
        empty = shader()
        struct.pack_into("<I", empty, 16, 0)
        for blob in [empty, shader()[:-1], shader().replace(b"DXIL", b"MTLB"),
                     shader()[:-1] + b"!", shader().replace(b"DXBC", b"D123")]:
            with self.assertRaises(ValueError):
                bake.valid(blob)

    def test_process_local_reads_do_not_count_as_baked(self):
        data = dict(gpu="test", resolution="(1440, 810)", taa=True, scale=1,
                    scene_cache_reads=4, scene_cache_writes=10, scene_cache_misses=10)
        with self.assertRaisesRegex(ValueError, "did not load"):
            bake.verify_hits(data, data)

    def test_cold_launch_leaves_packs_untouched(self):
        path = self.exe.parent / "startup.json"
        with patch.object(bake.offscreen, "run", self.render):
            report = bake.bake(self.exe)
            path.write_text(json.dumps(report))
            packed = self.pack.read_bytes()
            self.assertEqual(bake.measure(self.exe, "baked", path)["scene_cache_writes"], 0)
            self.assertEqual(self.pack.read_bytes(), packed)
            self.pack.write_bytes(self.original)
            self.assertEqual(bake.measure(self.exe, "base", path)["scene_cache_writes"], 1)
            self.assertEqual(self.pack.read_bytes(), self.original)

    def test_comparison_requires_matching_settings_and_fewer_writes(self):
        root = self.exe.parent
        with patch.object(bake.offscreen, "run", self.render):
            result = bake.bake(self.exe)
        for kind in ("base", "baked"):
            for i in range(1, 4):
                folder = root / f"cold-{kind}-{i}"
                folder.mkdir()
                row = dict(result[kind], launch_to_visible_ms=70+i)
                (folder / "sample.json").write_text(json.dumps(row))
        with patch("builtins.print") as output:
            summary.summarize(root)
            self.assertTrue(any("72 | 72 |" in str(call) for call in output.call_args_list))
        for change in (dict(taa=False), dict(scene_cache_writes=1), dict(launch_to_visible_ms=0)):
            (folder / "sample.json").write_text(json.dumps(row | change))
            with self.assertRaises(ValueError):
                summary.summarize(root)

    @unittest.skipUnless(bake.sys.version_info >= (3, 14), "Zstandard stdlib")
    def test_zstd(self):
        self.assertTrue(bake.valid(shader(compressed=True)))


if __name__ == "__main__":
    unittest.main()
