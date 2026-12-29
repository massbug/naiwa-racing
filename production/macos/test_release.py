"""Exercise publication without credentials, network calls or a real release."""
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import uuid
import zipfile
import portable

import release as r


class ReleaseTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.pair = self.root / "signed"
        self.env = dict(VERSION="2.1.0", GITHUB_SHA="1" * 40, GITHUB_RUN_ID="42",
                        RUNNER_TEMP=temp.name, GAME_SHA256="a" * 64, FROM_TAG="false",
                        EXPECTED_TEAM="TEST", EXPECTED_CERT="D" * 40,
                        GITHUB_STEP_SUMMARY=str(self.root / "summary.md"))
        self.tag = None
        self.entry = None
        self.corrupt_upload = False
        self.created = self.published = 0
        self.uploads = []
        for product, filename in zip(r.PRODUCTS, r.filenames()):
            p = self.pair / product
            p.mkdir(parents=True)
            (p / filename).write_bytes(product.encode())
            digest = r.digest(p / filename)
            report = dict(repository=r.REPO, source_sha=self.env["GITHUB_SHA"],
                          game_sha256=self.env["GAME_SHA256"], team_id="TEST",
                          workflow="42", product=product, dmg=filename,
                          notarization="Accepted", notarization_id=str(uuid.uuid4()),
                          version="2.1.0", build="2.1.0", game_files=628,
                          signing_certificate_sha1="D" * 40, sha256=digest,
                          shader_variants=1429 if product == "m3" else 0,
                          architectures=["arm64", "x86_64"])
            (p / "receipt.json").write_text(json.dumps(report))
            (p / r.CHECKSUMS).write_text(f"{digest}  {filename}\n")
        windows = self.pair / r.WINDOWS
        windows.write_bytes(b"windows")
        self.env.update(WINDOWS_SHA256=r.digest(windows), ANDROID_PAYLOAD="payload")
        for key, fake in [("gh", self.cli), ("pages", self.pages), ("api", self.api)]:
            change = patch.object(r, key, fake)
            change.start()
            self.addCleanup(change.stop)

        for change in (patch.object(r.subprocess, "run", self.download),
                       patch.object(r, "verify_android", self.verify_apk)):
            change.start()
            self.addCleanup(change.stop)

    def download(self, args, stdout, check):
        self.assertEqual(args[:3], ["gh", "api", f"repos/{r.REPO}/releases/assets/5"])
        self.assertTrue(check)
        stdout.write(b"android")

    def verify_apk(self, path, expected):
        self.assertEqual(path.read_bytes(), b"android")
        if expected != "payload":
            raise ValueError("APK mismatch")

    def prepare_release(self):
        r.stage(self.env)
        self.entry["assets"].append(dict(name=r.ANDROID, id=5, state="uploaded", size=7,
            digest="sha256:" + r.sha256(b"android").hexdigest()))

    def pages(self, endpoint):
        if endpoint == "tags":
            return [{"name": "v2.1.0", "commit": {"sha": self.tag}}] if self.tag else []
        self.assertEqual(endpoint, "releases")
        return [self.entry] if self.entry else []

    def api(self, endpoint):
        self.assertEqual(endpoint, "releases/tags/v2.1.0")
        return self.entry

    def cli(self, *args):
        self.assertEqual(args[0], "release")
        self.assertEqual(args[2], "v2.1.0")
        self.assertEqual(args[args.index("--repo") + 1], r.REPO)
        self.assertNotIn("--clobber", args)
        if args[1] == "create":
            self.assertIn("--draft", args)
            self.assertIsNone(self.entry)
            self.created += 1
            self.entry = dict(id=1, tag_name=args[2], target_commitish=args[args.index("--target")+1],
                              draft=True, prerelease=False, author={"login": "github-actions[bot]"},
                              body=args[args.index("--notes")+1], assets=[], html_url="test-release")
        elif args[1] == "upload":
            path = Path(args[-1])
            self.assertTrue(self.entry["draft"])
            self.assertNotIn(path.name, self.uploads)
            self.uploads.append(path.name)
            digest = "bad" if self.corrupt_upload else r.digest(path)
            self.entry["assets"].append(dict(name=path.name, size=path.stat().st_size,
                                              state="uploaded", digest="sha256:" + digest))
        else:
            self.assertEqual(args[1], "edit")
            self.assertIn("--draft=false", args)
            self.assertIn("--latest", args)
            self.assertEqual(set(self.uploads), {*r.filenames(), r.WINDOWS, r.CHECKSUMS})
            self.entry["draft"] = False
            self.tag = args[args.index("--target")+1]
            self.published += 1

    def test_versions(self):
        self.assertEqual(r.parse_version("refs/tags/v2.1.0"), ("2.1.0", True))
        for value in ("2.1.0", "v2.1.0"):
            self.assertEqual(r.parse_version(value), ("2.1.0", False))
        for value in ("main", "v2.1", "2.1.0\nfoo=bar", "refs/heads/main", "2.1.01", "../v2.1.0"):
            with self.assertRaises(ValueError):
                r.parse_version(value)

    def test_repair_uses_original_tag_and_checks_both_runs(self):
        self.tag = self.env["GITHUB_SHA"]
        common = dict(head_branch="main", path=".github/workflows/macos.yml")
        repair = dict(common, head_sha="2" * 40, display_title="奶家国度 · repair · 2.1.0",
                      conclusion="success")
        original = dict(common, head_sha=self.tag, display_title="奶家国度 · release · 2.1.0",
                        conclusion="cancelled")
        export = dict(name="Godot 4.7.2 · test and export", conclusion="success")
        replies = {"actions/runs/42": repair, "actions/runs/11": original,
                   "actions/runs/11/jobs?per_page=100": {"jobs": [export]}}
        body = f"[签名]({r.permalink(42)}) [原始构建]({r.permalink(11)})"
        with patch.object(r, "api", replies.__getitem__):
            run, _, commit, expected = r.signing_source("2.1.0", body)
            self.assertEqual((run, commit), ("42", self.tag))
            self.assertEqual(expected, dict(source_workflow="11", signing_sha=repair["head_sha"]))
            with self.assertRaisesRegex(ValueError, "source|export"):
                r.signing_source("2.1.0", body.split(" ")[0])
            for item, key, bad in [(repair, "conclusion", "failure"), (original, "head_branch", "dev"),
                                   (original, "head_sha", "3" * 40), (export, "conclusion", "failure")]:
                with patch.dict(item, {key: bad}), self.assertRaises(ValueError):
                    r.signing_source("2.1.0", body)
            with patch.dict(original, conclusion="success"):
                result = r.signing_source("2.1.0", f"[构建]({r.permalink(11)})")
                self.assertEqual(result, ("11", original, self.tag, None))

    def test_payload_and_stamp(self):
        apk = self.root / "unsigned.apk"
        with zipfile.ZipFile(apk, "w") as z:
            z.writestr("classes.dex", b"abc")
            z.writestr("AndroidManifest.xml", b"game")
        expected = portable.payload(apk)
        with zipfile.ZipFile(apk, "a") as z:
            z.writestr("extra", b"")
        self.assertNotEqual(portable.payload(apk), expected)
        cfg = self.root / "preset"
        cfg.write_text('version/code=1\nversion/name="1"\napplication/product_version="1"\napplication/file_version="1"\n')
        portable.stamp(cfg, "2.11.3")
        self.assertIn('version/code=21103', cfg.read_text())
        self.assertIn('application/file_version="2.11.3.0"', cfg.read_text())
        with self.assertRaises(ValueError):
            portable.stamp(cfg, "2.11.3;exit")

    def test_wrong_windows_archive(self):
        self.prepare_release()
        (self.pair / r.WINDOWS).write_bytes(b"different")
        with self.assertRaises(ValueError):
            r.publish(self.env)
        self.assertTrue(self.entry["draft"])

    def test_wrong_apk(self):
        self.prepare_release()
        self.env["ANDROID_PAYLOAD"] = "other"
        with self.assertRaises(ValueError):
            r.publish(self.env)
        self.assertEqual(self.uploads, [])

    def test_dispatch_and_immutable_release(self):
        self.prepare_release()
        r.publish(self.env)
        self.assertEqual(self.published, 1)
        with self.assertRaises(ValueError):
            r.publish(self.env)
        self.assertEqual(self.created, 1)

    def test_resume_publishes_only_original_signed_files_and_tag(self):
        self.prepare_release()
        pin = dict(run="42", commit=self.env["GITHUB_SHA"], attempt="2", draft=1,
                   game=self.env["GAME_SHA256"], payload="payload", windows=self.env["WINDOWS_SHA256"],
                   android=r.sha256(b"android").hexdigest(), m3=r.sha256(b"m3").hexdigest(),
                   universal=r.sha256(b"universal").hexdigest())
        env = dict(self.env, GITHUB_RUN_ID="55", GITHUB_SHA="5" * 40, MODE="resume",
                   SOURCE_RUN="42", ATTEMPT="2", WINDOWS_SHA256="", GAME_SHA256="", ANDROID_PAYLOAD="")
        with patch.object(r, "publication_pin", return_value=pin), patch.object(r, "gh", wraps=self.cli) as gh:
            with self.assertRaisesRegex(ValueError, "source artifacts"):
                r.publish(dict(env, SOURCE_RUN="43"))
            with patch.dict(pin, draft=99), self.assertRaisesRegex(ValueError, "Wrong draft"):
                r.publish(env)
            with patch.dict(pin, m3="f" * 64), self.assertRaisesRegex(ValueError, "Signed files"):
                r.publish(env)
            self.assertFalse(self.uploads)
            (self.pair / r.ANDROID).unlink()
            r.publish(env)
            self.assertEqual(self.tag, pin["commit"])
            edit = next(c.args for c in gh.call_args_list if c.args[1] == "edit")
            notes = edit[edit.index("--notes") + 1]
            self.assertLess(notes.index(r.permalink(55)), notes.index(r.permalink(42)))

    def test_resume_audit_rejects_failed_signing(self):
        self.tag = self.env["GITHUB_SHA"]
        jobs = [dict(name=n, conclusion="success") for n in [
            "Developer ID · m3", "Developer ID · universal",
            "windows / Bake and verify startup shaders on Windows",
            "android / Godot 4.7.2 · Android arm64 unsigned release",
            "Godot 4.7.2 · test and export", "Stage draft for the locally signed Android package"]]
        jobs.append(dict(name="Publish verified macOS, Windows and Android packages", conclusion="failure"))
        common = dict(head_branch="main", path=".github/workflows/macos.yml", event="workflow_dispatch")
        original = dict(common, head_sha=self.tag, display_title="奶家国度 · release · 2.1.0", conclusion="failure")
        resume = dict(common, head_sha="5" * 40, display_title="奶家国度 · resume · 2.1.0", conclusion="success")
        replies = {"actions/runs/55": resume, "actions/runs/42": original,
                   "actions/runs/42/jobs?per_page=100": {"jobs": jobs}}
        body = f"[发布]({r.permalink(55)}) [签名]({r.permalink(42)})"
        with patch.object(r, "api", replies.__getitem__):
            self.assertEqual(r.signing_source("2.1.0", body), ("42", original, self.tag, None))
            with patch.dict(jobs[0], conclusion="failure"), self.assertRaises(ValueError):
                r.signing_source("2.1.0", body)
            with patch.dict(original, head_sha="7" * 40), self.assertRaises(ValueError):
                r.signing_source("2.1.0", body)

    def test_delayed_draft_visibility(self):
        original = r.existing
        def delayed(*args):
            return original(*args) if sleep.called else None
        with patch.object(r.time, "sleep") as sleep, patch.object(r, "existing", delayed):
            self.prepare_release()
        sleep.assert_called_once_with(1)
        self.assertEqual(self.created, 1)
        with self.assertRaisesRegex(ValueError, "identity changed"):
            r.wait_for_draft("2.1.0", self.env["GITHUB_SHA"], "42", draft_id=99)

    def test_tagged_release(self):
        self.env["FROM_TAG"] = "true"
        for self.tag in (None, "0" * 40):
            with self.assertRaises(ValueError):
                r.publish(self.env)
        self.assertEqual(self.created, 0)
        self.tag = self.env["GITHUB_SHA"]
        self.prepare_release()
        r.publish(self.env)
        self.assertEqual(self.published, 1)

    def test_changed_dmg(self):
        (self.pair / "m3" / r.filenames()[0]).write_bytes(b"different")
        with self.assertRaises(ValueError):
            r.publish(self.env)
        self.assertEqual(self.created, 0)

    def test_missing_dmg(self):
        (self.pair / "universal" / r.filenames()[1]).unlink()
        with self.assertRaises(ValueError):
            r.publish(self.env)
        self.assertEqual(self.created, 0)

    def test_wrong_receipts(self):
        receipt = self.pair / "universal" / "receipt.json"
        original = json.loads(receipt.read_text())
        for key, bad in [("notarization", "In Progress"), ("source_sha", "2"*40),
                         ("workflow", "500"), ("signing_certificate_sha1", "A"*40),
                         ("team_id", "OTHER"), ("game_sha256", "0"*64), ("build", "2.1.1")]:
            with self.subTest(field=key):
                receipt.write_text(json.dumps({**original, key: bad}))
                with self.assertRaises(ValueError):
                    r.publish(self.env)
        self.assertEqual(self.created, 0)

    def test_corrupt_remote_asset_stays_private(self):
        self.prepare_release()
        self.corrupt_upload = True
        with self.assertRaises(ValueError):
            r.publish(self.env)
        self.assertTrue(self.entry["draft"])
        self.assertEqual(self.published, 0)

    def test_resume_only_own_run(self):
        self.prepare_release()
        def interrupt(*args):
            if len(self.uploads) == 1:
                raise RuntimeError("Connection closed")
            return self.cli(*args)
        with patch.object(r, "gh", interrupt), self.assertRaises(RuntimeError):
            r.publish(self.env)
        self.assertTrue(self.entry["draft"])
        with self.assertRaises(ValueError):
            r.existing("2.1.0", self.env["GITHUB_SHA"], "900")
        (self.pair / r.ANDROID).unlink()  # new runner on retry
        r.publish(self.env)
        self.assertEqual(self.created, 1)
        self.assertEqual(self.published, 1)
        self.assertEqual(len(self.uploads), 4)


if __name__ == "__main__":
    unittest.main()
