"""Offline acceptance checks for the temporary artifact-reuse trust boundary."""
import hashlib
import importlib.util
import io
from pathlib import Path
import tempfile
import os
import subprocess
import unittest
import zipfile
import copy
import yaml

spec = importlib.util.spec_from_file_location("verify", Path(__file__).with_name("verify.py"))
v = importlib.util.module_from_spec(spec)
spec.loader.exec_module(v)


class VerifyTest(unittest.TestCase):
    def test_preserved_guest_and_package_contracts(self):
        root = Path(__file__).resolve().parents[2]
        original = yaml.safe_load((root / ".github/workflows/release.yml").read_text())["jobs"]
        workflow = yaml.safe_load((root / ".github/workflows/jdk-reuse-diagnostic.yml").read_text())
        jobs = workflow["jobs"]
        self.assertEqual(set(jobs), {"package", "vm-test"})
        for job in jobs.values():
            self.assertEqual(job["runs-on"], "ubuntu-latest")
        expected = copy.deepcopy(original["vm-test"])
        expected["needs"] = "package"
        for step in expected["steps"]:
            if step.get("uses", "").startswith("Mavergreen/shipyard/.github/actions/install@"):
                step["uses"] = "Mavergreen/shipyard/.github/actions/install@v1.0.1005"
            if step.get("uses", "").startswith("Mavergreen/mavericks-vm@"):
                step["uses"] = "Mavergreen/mavericks-vm@v1.0.111"
            if "pattern" in step.get("with", {}):
                step["with"] = {"name": "verified-test-inputs", "path": "${{ runner.temp }}/in"}
            if "JDK_VERSION" in step.get("env", {}):
                step["env"]["JDK_VERSION"] = "25.0.5.1-mavericks.1"
        self.assertEqual(jobs["vm-test"], expected)
        old_steps = original["package"]["steps"]
        new_steps = jobs["package"]["steps"]
        self.assertIn({"uses": "Mavergreen/shipyard/.github/actions/install@v1.0.1005"}, new_steps)
        for step in old_steps:
            if "run" not in step or step.get("name") in ["Sign the pkg and write its feed", "The feed is an upgrade on this line"]:
                continue
            preserved = [s for s in new_steps if s.get("name") == step.get("name")]
            self.assertEqual(len(preserved), 1)
            self.assertEqual(preserved[0]["run"], step["run"])
        self.assertEqual(jobs["package"]["env"], {"V": "25.0.5.1-mavericks.1"})
        self.assertNotIn("SPARKLE_PRIVATE_KEY", str(workflow))
        self.assertEqual(workflow["on"], {"push": {"branches": ["diagnostic/jdk-pr6-reuse"]}})

    def test_production_input_changes_rejected_but_harness_allowed(self):
        with tempfile.TemporaryDirectory() as tmp:
            previous = os.getcwd()
            original = v.SOURCE, v.REPAIRED
            try:
                os.chdir(tmp)
                def git(*args):
                    return subprocess.check_output(["git", *args], stderr=subprocess.DEVNULL).decode().strip()
                git("init", "-q")
                git("config", "user.name", "Fixture")
                git("config", "user.email", "fixture@example.invalid")
                Path(".github/workflows").mkdir(parents=True)
                release = Path(".github/workflows/release.yml")
                release.write_text("env:\n      CMAKE: /usr/bin/cmake\n")
                Path("VERSION").write_text("25.0.5.1-mavericks.1\n")
                git("add", ".")
                git("commit", "-qm", "source")
                v.SOURCE = git("rev-parse", "HEAD")
                release.write_text("env:\n")
                git("commit", "-qam", "repair")
                v.REPAIRED = git("rev-parse", "HEAD")
                Path("diagnostics/jdk-reuse").mkdir(parents=True)
                Path("diagnostics/jdk-reuse/verify.py").write_text("fixture\n")
                git("add", ".")
                git("commit", "-qm", "harness")
                v.verify_tree()
                Path("VERSION").write_text("other\n")
                with self.assertRaises(subprocess.CalledProcessError):
                    v.verify_tree()
            finally:
                v.SOURCE, v.REPAIRED = original
                os.chdir(previous)

    def metadata(self):
        run = dict(id=v.RUN, head_sha=v.SOURCE, repository=dict(full_name=v.REPO))
        jobs = dict(jobs=[dict(id=i, name=n, conclusion="success", status="completed")
                         for n, i in v.JOBS.items()])
        artifacts = dict(artifacts=[dict(id=i, name=n, expired=False, digest="sha256:" + h,
                          workflow_run=dict(id=v.RUN, head_sha=v.SOURCE))
                          for n, (i, h) in v.ARTIFACTS.items()])
        return run, jobs, artifacts

    def test_original_metadata_accepted(self):
        v.verify_metadata(*self.metadata())

    def test_identity_and_success_fail_closed(self):
        changes = [lambda r, j, a: r.update(head_sha="0" * 40),
                   lambda r, j, a: r.update(id=1),
                   lambda r, j, a: r["repository"].update(full_name="other/repo"),
                   lambda r, j, a: j["jobs"][0].update(conclusion="failure"),
                   lambda r, j, a: j["jobs"].pop(),
                   lambda r, j, a: a["artifacts"][0].update(expired=True),
                   lambda r, j, a: a["artifacts"][0].update(digest="sha256:" + "0" * 64),
                   lambda r, j, a: a["artifacts"][0].update(id=1),
                   lambda r, j, a: a["artifacts"][0]["workflow_run"].update(head_sha="0" * 40)]
        for change in changes:
            with self.subTest(change=change):
                data = self.metadata()
                change(*data)
                with self.assertRaises(ValueError):
                    v.verify_metadata(*data)

    def test_zip_checksum_and_member_boundary(self):
        def archive(names):
            b = io.BytesIO()
            with zipfile.ZipFile(b, "w") as z:
                for name in names:
                    z.writestr(name, b"native fixture bytes")
            return b.getvalue()
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            data = archive(["image.tar.gz"])
            out = root / "good"
            v.unpack_verified(data, hashlib.sha256(data).hexdigest(), "image.tar.gz", out)
            self.assertEqual((out / "image.tar.gz").read_bytes(), b"native fixture bytes")
            for names in [["../escape"], ["image.tar.gz", "extra"], ["/image.tar.gz"]]:
                data = archive(names)
                with self.assertRaises(ValueError):
                    v.unpack_verified(data, hashlib.sha256(data).hexdigest(), "image.tar.gz", root / "bad")
            with self.assertRaises(ValueError):
                v.unpack_verified(archive(["image.tar.gz"]), "0" * 64, "image.tar.gz", root / "bad")
            self.assertFalse((root / "bad").exists())


if __name__ == "__main__":
    unittest.main()
