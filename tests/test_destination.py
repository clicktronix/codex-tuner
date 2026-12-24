#!/usr/bin/env python3
"""An SSH alias or alternate endpoint of github.com or gitlab.com is that forge; any other host stays as written."""
import importlib.util
import os
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import unittest
import unittest.mock

SCRIPT = Path(sys.argv.pop(1)).resolve()
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("destination", SCRIPT)
destination = importlib.util.module_from_spec(spec)
spec.loader.exec_module(destination)


class HostTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.bin = Path(self.tmp.name) / "bin"
        self.bin.mkdir()
        self.calls = Path(self.tmp.name) / "calls"
        self.path = os.environ["PATH"]

    def ssh(self, script):
        fake = self.bin / "ssh"
        fake.write_text("#!/bin/sh\necho \"$*\" >> " + str(self.calls) + "\n" + script + "\n")
        fake.chmod(fake.stat().st_mode | stat.S_IXUSR)

    def project(self, url, path=None):
        with unittest.mock.patch.dict(os.environ, {"PATH": path if path is not None else str(self.bin) + os.pathsep + self.path}):
            return destination.project(url)

    def test_alias_resolves_to_the_host_ssh_connects_to(self):
        self.ssh("printf 'user git\\nhostname github.com\\nport 22\\n'")
        self.assertEqual(self.project("git@github-work:org/repo.git"), ("github.com", "org/repo"))
        self.assertIn("-G -- github-work", self.calls.read_text())

    def test_github_ssh_endpoint_is_github(self):
        self.ssh("echo hostname ssh.github.com")
        self.assertEqual(self.project("ssh://git@ssh.github.com:443/org/repo.git"), ("github.com", "org/repo"))

    def test_gitlab_ssh_endpoint_is_gitlab(self):
        self.ssh("echo hostname altssh.gitlab.com")
        self.assertEqual(self.project("git@gitlab.com:team/repo.git"), ("gitlab.com", "team/repo"))
        self.ssh("echo hostname gitlab.com")
        self.assertEqual(self.project("git@gitlab-work:team/repo.git"), ("gitlab.com", "team/repo"))

    def test_self_hosted_forge_keeps_the_written_host(self):
        for resolved in ("203.0.113.7", "internal-git.example.net"):
            self.ssh("echo hostname " + resolved)
            self.assertEqual(self.project("git@git.example.com:team/repo.git"), ("git.example.com", "team/repo"))
            self.assertEqual(self.project("ssh://git@git.example.com/team/repo"), ("git.example.com", "team/repo"))

    def test_https_fetch_and_ssh_push_agree_on_a_self_hosted_forge(self):
        self.ssh("echo hostname 203.0.113.7")
        repo = Path(self.tmp.name) / "repo"
        subprocess.run(["git", "init", "-q", str(repo)], check=True)
        for args in (["add", "origin", "https://git.example.com/team/repo.git"],
                     ["set-url", "--push", "origin", "git@git.example.com:team/repo.git"]):
            subprocess.run(["git", "-C", str(repo), "remote", *args], check=True)
        before = os.getcwd()
        os.chdir(repo)
        try:
            with unittest.mock.patch.dict(os.environ, {"PATH": str(self.bin) + os.pathsep + self.path}):
                self.assertEqual(destination.destination(), ("origin", "git.example.com", "team/repo"))
        finally:
            os.chdir(before)

    def test_http_remote_never_asks_ssh(self):
        self.ssh("echo hostname elsewhere.example")
        self.assertEqual(self.project("https://github.com/org/repo.git"), ("github.com", "org/repo"))
        self.assertFalse(self.calls.exists())

    def test_branch_tracking_a_local_branch_does_not_hide_the_only_remote(self):
        repo = Path(self.tmp.name) / "tracking"
        subprocess.run(["git", "init", "-q", "-b", "main", str(repo)], check=True)
        git = ["git", "-C", str(repo), "-c", "user.name=t", "-c", "user.email=t@example.invalid"]
        subprocess.run([*git, "remote", "add", "origin", "https://github.com/org/repo.git"], check=True)
        subprocess.run([*git, "commit", "-q", "--allow-empty", "-m", "base"], check=True)
        subprocess.run([*git, "switch", "-q", "-c", "task", "--track", "main"], check=True)
        before = os.getcwd()
        os.chdir(repo)
        try:
            self.assertEqual(destination.destination(), ("origin", "github.com", "org/repo"))
        finally:
            os.chdir(before)

    def test_unresolvable_host_keeps_the_written_one(self):
        self.ssh("exit 255")
        self.assertEqual(self.project("git@gitlab.example.com:team/repo.git"), ("gitlab.example.com", "team/repo"))
        self.ssh("echo hostname -oProxyCommand=x")
        self.assertEqual(self.project("git@gitlab.example.com:team/repo.git"), ("gitlab.example.com", "team/repo"))
        self.assertEqual(self.project("git@gitlab.example.com:team/repo.git", path=str(self.bin / "none")),
                         ("gitlab.example.com", "team/repo"))


if __name__ == "__main__":
    unittest.main()
