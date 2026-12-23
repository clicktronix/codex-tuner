#!/usr/bin/env python3
"""The forge host of an SSH remote is the host SSH connects to, not the alias written in the URL."""
import importlib.util
import os
from pathlib import Path
import stat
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

    def test_other_host_resolves_for_ssh_urls_too(self):
        self.ssh("echo hostname git.example.com")
        self.assertEqual(self.project("ssh://git@alias/team/repo"), ("git.example.com", "team/repo"))

    def test_http_remote_never_asks_ssh(self):
        self.ssh("echo hostname elsewhere.example")
        self.assertEqual(self.project("https://github.com/org/repo.git"), ("github.com", "org/repo"))
        self.assertFalse(self.calls.exists())

    def test_unresolvable_host_keeps_the_written_one(self):
        self.ssh("exit 255")
        self.assertEqual(self.project("git@gitlab.example.com:team/repo.git"), ("gitlab.example.com", "team/repo"))
        self.ssh("echo hostname -oProxyCommand=x")
        self.assertEqual(self.project("git@gitlab.example.com:team/repo.git"), ("gitlab.example.com", "team/repo"))
        self.assertEqual(self.project("git@gitlab.example.com:team/repo.git", path=str(self.bin / "none")),
                         ("gitlab.example.com", "team/repo"))


if __name__ == "__main__":
    unittest.main()
