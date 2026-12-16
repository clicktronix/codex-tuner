#!/usr/bin/env python3
"""Guard shared source bytes, reachable references and verification cadence."""

import hashlib
import json
from pathlib import Path
import re
import unittest
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parents[1]
PLUGIN = ROOT / 'plugins/codex-tuner'


class Contracts(unittest.TestCase):
    def test_shared_source_pins(self):
        pin = json.loads((ROOT / 'docs/cc-tuner-source.json').read_text())
        self.assertEqual(
            set(pin['shared_files']),
            {
                'assets/agent-rules/instruction.md',
                'assets/sdlc/rule.template.md',
                'scripts/setup/docs-pointer.sh',
                'scripts/setup/sdlc-format.sh',
                'scripts/heavy.sh',
            },
        )
        for path, expected in pin['shared_files'].items():
            with self.subTest(path=path):
                self.assertEqual(hashlib.sha256((PLUGIN / path).read_bytes()).hexdigest(), expected)

    def test_markdown_links_resolve(self):
        for p in [ROOT / 'README.md', *PLUGIN.rglob('*.md')]:
            for link in re.findall(r'\[[^\]]*\]\(([^)]+)\)', p.read_text()):
                if '://' in link or link.startswith('#'):
                    continue
                target = unquote(link.split('#', 1)[0])
                with self.subTest(file=str(p), link=link):
                    self.assertTrue((p.parent / target).exists())

    def test_unattended_delivery_keeps_user_permissions(self):
        run = ' '.join((PLUGIN / 'skills/run/SKILL.md').read_text().split())
        self.assertIn(
            'Use `--auto` only when the user requests unattended work. It grants no additional permissions.',
            run,
        )
        self.assertIn('Merge the verified commit only with explicit user permission for this task', run)

    def test_cadence_is_reachable(self):
        run = (PLUGIN / 'skills/run/SKILL.md').read_text()
        spec = (PLUGIN / 'skills/spec/SKILL.md').read_text()
        for token in ('target_test', 'full_test', 'full_test_cadence', 'per-candidate', 'per-batch'):
            self.assertIn(token, run)
            self.assertIn(token, spec)
        self.assertIn(
            'After approval, run `full_test` on the approved SHA unless a passing CI job '
            'on that exact SHA ran that full command.',
            ' '.join(run.split()),
        )

    def test_rule_and_board_procedures_are_reachable(self):
        for skill in ('run', 'deep-review'):
            text = (PLUGIN / 'skills' / skill / 'SKILL.md').read_text()
            self.assertIn('](../../assets/agent-rules/instruction.md)', text)
        spec = (PLUGIN / 'skills/spec/SKILL.md').read_text()
        self.assertIn('](../run/references/sdlc.md#tracker-and-boards)', spec)
        self.assertIn('## Tracker and boards', (PLUGIN / 'skills/run/references/sdlc.md').read_text())


if __name__ == '__main__':
    unittest.main()
