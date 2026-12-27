#!/usr/bin/env python3
"""Guard shared source bytes and reachable references."""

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

    def test_rule_and_board_procedures_are_reachable(self):
        for skill in ('run', 'delivery', 'deep-review'):
            text = (PLUGIN / 'skills' / skill / 'SKILL.md').read_text()
            self.assertIn('](../../assets/agent-rules/instruction.md)', text)
        spec = (PLUGIN / 'skills/spec/SKILL.md').read_text()
        self.assertIn('](../run/references/sdlc.md#tracker-and-boards)', spec)
        self.assertIn('## Tracker and boards', (PLUGIN / 'skills/run/references/sdlc.md').read_text())


if __name__ == '__main__':
    unittest.main()
