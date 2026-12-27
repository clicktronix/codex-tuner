#!/usr/bin/env python3
"""A malformed delivery contract is refused when it is read, before a review round is spent on it."""
import importlib.util
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

SCRIPT = Path(sys.argv.pop(1)).resolve()
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("delivery_spec", SCRIPT)
delivery_spec = importlib.util.module_from_spec(spec)
spec.loader.exec_module(delivery_spec)

GOOD = "target: main\nbranch: task\nhost: github\nreview: claude\nmerge: squash\nci: required\n"


class ReadSpecTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.repo = Path(self.tmp.name) / "repo"
        subprocess.run(["git", "init", "-q", str(self.repo)], check=True)
        self.cwd = os.getcwd()
        os.chdir(self.repo)
        self.addCleanup(os.chdir, self.cwd)

    def read(self, body):
        (self.repo / "spec.md").write_text("## Delivery\n" + body)
        subprocess.run(["git", "add", "spec.md"], check=True)
        subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t@example.invalid", "commit", "-qm", "spec"], check=True)
        sha = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()
        return delivery_spec.read_spec(sha, "spec.md")

    def refused(self, body, text):
        with self.assertRaisesRegex(ValueError, text):
            self.read(body)

    def test_a_complete_contract_is_read(self):
        self.assertEqual(self.read(GOOD)["merge"], "squash")
        reason = "none:no hosted runner — tests run locally"
        self.assertEqual(self.read(GOOD.replace("ci: required", "ci: " + reason))["ci"], reason)

    def test_local_fast_forward_is_read(self):
        self.read("target: main\nbranch: task\nhost: local\ndelivery: local\nmerge: ff\nci: none:offline\n")

    def test_a_local_contract_needs_a_local_delivery_scope(self):
        local = "target: main\nbranch: task\nhost: local\n"
        for delivery in ("", "delivery: draft\n", "delivery: pr\n"):
            with self.subTest(delivery=delivery):
                self.refused(local + delivery, "host: local needs delivery: local or merge")

    def test_a_pending_host_cannot_deliver_to_it(self):
        pending = "target: main\nbranch: task\nhost: pending\n"
        for delivery in ("draft", "pr", "merge"):
            with self.subTest(delivery=delivery):
                self.refused(pending + "delivery: " + delivery + "\n", "host: pending")
        self.refused(pending + "delivery: pr\nauto_ready: no\n", "host: pending")
        out = subprocess.check_output([sys.executable, SCRIPT, "--local-only", "HEAD", "spec.md"], text=True)
        self.assertIn('"delivery": "local"', out)
        self.read(pending)
        self.read(pending + "delivery: local\n")

    def test_the_target_is_not_the_task_branch(self):
        self.refused(GOOD.replace("branch: task", "branch: main"), "must differ")

    def test_unknown_merge_or_ci_mode_is_refused(self):
        self.refused(GOOD.replace("squash", "rebase"), "invalid merge")
        self.refused(GOOD.replace("ci: required", "ci: non"), "invalid ci")
        self.refused(GOOD.replace("ci: required", "ci: none"), "invalid ci")

    def test_fast_forward_is_only_for_a_local_host(self):
        self.refused(GOOD.replace("squash", "ff"), "ff needs host: local")
        self.refused(GOOD.replace("host: github\n", "").replace("squash", "ff"), "ff needs host: local")

    def test_a_local_merge_contract_is_complete_before_review(self):
        local = "target: main\nbranch: task\nhost: local\ndelivery: merge\nreview: local\nmerge: ff\nci: none:offline\n"
        self.read(local)
        self.refused(local.replace("review: local\n", ""), "local merge needs review")
        self.refused(local.replace("merge: ff\n", ""), "local merge needs merge: ff")
        self.refused(local.replace("merge: ff", "merge: squash"), "local merge needs merge: ff")
        self.refused(local.replace("ci: none:offline", "ci: required"), "local merge needs ci: none")
        self.read(local.replace("delivery: merge", "delivery: local").replace("merge: ff\n", ""))

    def test_a_space_after_the_ci_colon_is_still_a_reason(self):
        self.assertEqual(self.read(GOOD.replace("ci: required", "ci: none: offline machine"))["ci"], "none: offline machine")
        self.refused(GOOD.replace("ci: required", "ci: none:   "), "invalid ci")

    def test_a_contract_without_its_task_branch_is_refused(self):
        self.refused(GOOD.replace("branch: task\n", ""), "branch")


if __name__ == "__main__":
    unittest.main()
