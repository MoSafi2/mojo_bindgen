"""Offline release workflow tests. All remote operations are mocked."""
import json
import os
import shutil
import tempfile
import unittest
from contextlib import chdir
from datetime import datetime, timezone
from pathlib import Path
from unittest.mock import patch

import compiler
import propose
import release


class ReleaseTests(unittest.TestCase):
    def setUp(self):
        self.repo = "owner/project"
        self.event = {"pull_request": {
            "merged": True, "base": {"ref": "main"}, "merge_commit_sha": "abc",
            "head": {"repo": {"full_name": self.repo}, "ref": "release/v0.5.0"},
        }}

    def test_decision(self):
        self.assertTrue(release.approved(self.event, self.repo, "0.5.0"))
        self.assertFalse(release.approved(self.event, "fork/project", "0.5.0"))
        self.assertFalse(release.approved(self.event, self.repo, "0.6.0"))
        pr = self.event["pull_request"]
        pr["head"]["ref"] = "feature"
        self.assertFalse(release.approved(self.event, self.repo, "0.5.0"))
        pr["head"]["ref"] = "release/mojo-1.3.0"
        self.assertTrue(release.approved(self.event, self.repo, "0.5.0"))
        pr["merged"] = False
        self.assertFalse(release.approved(self.event, self.repo, "0.5.0"))

    def test_reminders(self):
        for day in (1, 3, 4, 5, 11):
            now = datetime(2026, 1, day, tzinfo=timezone.utc)
            created = "2026-01-01T00:00:00Z"
            self.assertEqual(propose.due(created, now, set()), day in (4, 11))
            self.assertFalse(propose.due(created, now, {"snooze"}))

    def test_discovery(self):
        def index(*args):
            versions = [("25.5.0", 1), ("1.3.0", 2), ("1.4.0", 3), ("1.5.0b1", 4)]
            if "osx-arm64" not in args[0][-1]:
                versions.append(("1.5.0", 5))
            return json.dumps({"packages.conda": {
                v: dict(version=v, timestamp=t, name="mojo-compiler") for v, t in versions
            }})
        with patch("compiler.subprocess.check_output", index), patch("compiler.supported", return_value=["1.3.0"]):
            self.assertEqual(compiler.discover(), ["1.4.0"])

    def test_retry(self):
        uploads = []
        remote = {}

        def command(*args):
            if args[:2] == ("git", "rev-parse"):
                return "abc"
            if args[:3] == ("gh", "release", "view"):
                return json.dumps({"assets": list(remote)})
            if args[:3] == ("gh", "release", "upload"):
                path = Path(args[-1])
                remote[path.name] = path.read_bytes()
                uploads.append(path.name)
            if args[:3] == ("gh", "release", "download"):
                for name, data in remote.items():
                    (Path(args[-1]) / name).write_bytes(data)
            if args[0] == "curl":
                Path(args[-1]).write_bytes(remote[args[-3].split("/")[-1]])
            return ""

        with tempfile.TemporaryDirectory() as work, chdir(work), patch.dict(
            os.environ, GITHUB_EVENT_PATH="event", GITHUB_REPOSITORY=self.repo
        ), patch("release.run", command), patch("release.supported", return_value=["1.3.0"]):
            Path("event").write_text(json.dumps(self.event))
            Path("pixi.toml").write_text('[workspace]\nversion = "0.5.0"')
            directory = Path("dist/release")
            directory.mkdir(parents=True)
            for platform in compiler.RUNNERS:
                name = f"mojo-bindgen-0.5.0-mojo1_3_0_{platform.replace('-', '_')}_0.conda"
                (directory / name).write_bytes(b"verified")
            remote[name] = b"verified"
            with patch("release.subprocess.run") as process:
                process.return_value.returncode = 0
                release.publish()
            self.assertEqual(len(uploads), 4)
            self.assertNotIn(name, uploads)
            uploads.clear()
            real = shutil.which("sha256sum")
            self.assertTrue(real)
            with patch("release.subprocess.run", wraps=release.subprocess.run) as process:
                check = process._mock_wraps
                process.side_effect = lambda cmd, **kwargs: check(cmd, **kwargs) if cmd[0] == "sha256sum" else type("Result", (), {"returncode": 0})()
                release.publish()
            self.assertEqual(uploads, [])


if __name__ == "__main__":
    unittest.main()
