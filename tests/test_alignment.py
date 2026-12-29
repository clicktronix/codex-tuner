#!/usr/bin/env python3
"""Public setup contracts shared with cc-tuner, exercised without network or models."""

import json
import os
from pathlib import Path
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest

ROOT = Path(__file__).resolve().parents[1]
PLUGIN = ROOT / 'plugins/codex-tuner'


class Alignment(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='codex-align-')
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.repo = self.root / 'repo'
        self.repo.mkdir()
        subprocess.run(['git', 'init', '-q', str(self.repo)], check=True)
        self.bin = self.root / 'bin'
        self.bin.mkdir()
        self.env = dict(
            os.environ,
            PATH=str(self.bin) + os.pathsep + os.environ['PATH'],
            CODEX_TUNER_TIMEOUT='2',
            PYTHONDONTWRITEBYTECODE='1',
        )
        self.rules = self.repo / '.claude/rules'
        self.rules.mkdir(parents=True)
        self.cache = self.root / 'marketplace/plugins/codex-tuner/.codex-plugin'
        self.cache.mkdir(parents=True)
        (self.cache / 'plugin.json').write_text('{"version":"0.9.0"}')
        self.env['TEST_PLUGINS'] = json.dumps(
            {
                'installed': [
                    {
                        'name': 'codex-tuner',
                        'pluginId': 'codex-tuner@codex-tuner',
                        'installed': True,
                        'enabled': True,
                        'version': '0.9.0',
                        'source': {'source': 'local', 'path': str(self.cache.parent)},
                        'marketplaceSource': {'sourceType': 'git', 'source': 'https://example.com/tuner.git'},
                    },
                    {'name': 'codex-cc-triage', 'installed': True, 'enabled': True, 'version': '0.8.0'},
                ]
            }
        )
        self.env['TEST_PROMPT'] = json.dumps(
            [
                {
                    'type': 'message',
                    'role': 'user',
                    'content': [
                        {
                            'type': 'input_text',
                            'text': '# AGENTS.md instructions for '
                            + str(self.repo)
                            + '\n\n<INSTRUCTIONS>x</INSTRUCTIONS>',
                        }
                    ],
                }
            ]
        )
        self.stub(
            'codex',
            "import os,sys\nprint(os.environ['TEST_PLUGINS'] if sys.argv[1:3]==['plugin','list'] else os.environ['TEST_PROMPT'])\n",
        )
        self.stub('claude', "print('2.1.337 (Claude Code)')\n")
        self.stub('gh', 'raise SystemExit(0)\n')
        git = shutil.which('git')
        self.stub(
            'git',
            f"""import os,sys,subprocess,time,signal,json
if sys.argv[1:2] != ['ls-remote']:
    os.execv({git!r}, [{git!r}]+sys.argv[1:])
if os.environ.get('TEST_REMOTE') == 'fail': raise SystemExit(1)
if os.environ.get('TEST_REMOTE') == 'hang':
    child=subprocess.Popen([sys.executable,'-c','import signal,time; signal.signal(signal.SIGTERM, signal.SIG_IGN); time.sleep(30)'])
    open(os.environ['TEST_CHILD'],'w').write(json.dumps({{'pid':child.pid,'pgid':os.getpgrp()}}))
    child.wait()
else: print('a\\trefs/tags/v0.9.0\\nb\\trefs/tags/v0.10.0\\nc\\trefs/tags/v9.0.0-rc1')
""",
        )

    def stub(self, name, body):
        path = self.bin / name
        path.write_text('#!' + sys.executable + '\n' + body)
        path.chmod(0o755)

    def command(self, relative, *args, cwd=None):
        path = PLUGIN / 'scripts' / relative
        runner = ['bash'] if path.suffix == '.sh' else [sys.executable]
        return subprocess.run(
            runner + [str(path), *args],
            cwd=cwd or self.repo,
            env=self.env,
            text=True,
            capture_output=True,
            timeout=15,
        )

    def doctor(self):
        return self.command('setup/doctor.py', '--repo', str(self.repo))

    def test_doctor_is_read_only_and_reports_freshness(self):
        before = {str(p.relative_to(self.repo)): p.read_bytes() for p in self.repo.rglob('*') if p.is_file()}
        r = self.doctor()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn('behind 0.10.0', r.stdout)
        self.assertIn('dev checkout', r.stdout)
        self.assertIn(str(self.repo), r.stdout)
        self.assertIn('sdlc', r.stdout)
        after = {str(p.relative_to(self.repo)): p.read_bytes() for p in self.repo.rglob('*') if p.is_file()}
        self.assertEqual(before, after)

    def test_heavy_list(self):
        path = self.repo / '.claude/cc-tuner/heavy-commands'
        self.assertIn('setup install heavy-commands', self.doctor().stdout)
        self.assertFalse(path.exists())
        path.parent.mkdir()
        path.write_text('   # comment\n\n')
        self.assertIn('heavy-command list has no entries', self.doctor().stdout)
        entries = 'make check  # suite\n\n  # tests\nuv run pytest\n'
        path.write_text(entries)
        self.assertIn('heavy-command list: 2 entries', self.doctor().stdout)
        for cmd, expected in [
            ('make check', 'heavy'), ('uv run pytest -n 4 -q', 'heavy'),
            ('make check -j4', 'heavy'), ('make -j4 check', 'unlisted'),
            ('make check TEST_PATH=x', 'unlisted'), ('uv run pytest -k name', 'unlisted'),
            ('uv run pytest tests/a.py', 'unlisted'), ('make check 2', 'unlisted'),
        ]:
            result = self.command('setup/heavy_commands.py', '--', *cmd.split(), cwd=self.rules)
            self.assertEqual(result.stdout.strip(), expected, (cmd, result.stderr))
        self.assertEqual(path.read_text(), entries)
        path.unlink()
        path.symlink_to(self.repo / 'missing')
        self.assertIn('inspect linked', self.doctor().stdout)

    def test_only_the_active_gh_account_decides_authentication(self):
        subprocess.run(['git', '-C', str(self.repo), 'remote', 'add', 'origin', 'https://github.com/example/fixture.git'], check=True)
        self.stub('gh', "import sys\nraise SystemExit(0 if 'auth' in sys.argv and '--active' in sys.argv else 1)\n")
        report = self.doctor()
        self.assertIn('gh authenticated to github.com', report.stdout, report.stdout + report.stderr)

    def test_gh_without_the_active_flag_still_reports_its_login(self):
        subprocess.run(['git', '-C', str(self.repo), 'remote', 'add', 'origin', 'https://github.com/example/fixture.git'], check=True)
        self.stub('gh', "import sys\nraise SystemExit(1 if '--active' in sys.argv else 0)\n")
        report = self.doctor()
        self.assertIn('gh authenticated to github.com', report.stdout, report.stdout + report.stderr)

    def test_setup_preserves_trailing_space_in_git_root(self):
        sibling = self.repo
        self.repo = sibling.rename(self.root / 'repo ')
        sibling.mkdir()
        for script in ('agent-rules-setup.py', 'setup/sdlc.py'):
            result = self.command(script, 'install')
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(list(sibling.iterdir()), [])
        report = self.doctor()
        self.assertEqual(report.returncode, 0, report.stdout + report.stderr)
        self.assertIn('rule-loading instruction present', report.stdout)
        self.assertIn('shared rule current', report.stdout)

    def test_doctor_observes_requested_start_directory(self):
        nested = self.repo / 'apps/frontend'
        nested.mkdir(parents=True)
        self.stub(
            'codex',
            """import json,os,sys
from pathlib import Path
if sys.argv[1:3] == ['plugin','list']: print(os.environ['TEST_PLUGINS'])
else: print(json.dumps([{'type':'message','role':'user','content':[
    {'type':'input_text','text':'# AGENTS.md instructions for '+str(Path.cwd())+'\\nNested instructions'}]}]))
""",
        )
        for args, cwd in ((('--repo', str(nested)), self.repo), ((), nested)):
            with self.subTest(args=args):
                result = self.command('setup/doctor.py', *args, cwd=cwd)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertIn(
                    'Codex receives project instructions from: ' + str(nested.resolve()), result.stdout
                )

    def test_remote_failure_uses_cache_without_claiming_current(self):
        self.env['TEST_REMOTE'] = 'fail'
        r = self.doctor()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn('cached 0.9.0', r.stdout)
        self.assertIn('could not read', r.stdout)
        self.assertNotIn('current (newest', r.stdout)

    def test_timeout_kills_transport_descendant(self):
        self.env['TEST_REMOTE'] = 'hang'
        childfile = self.root / 'child.json'
        self.env['TEST_CHILD'] = str(childfile)
        try:
            start = time.monotonic()
            r = self.doctor()
            self.assertTrue(childfile.exists(), r.stdout + r.stderr)
            identity = json.loads(childfile.read_text())
            status = subprocess.run(
                ['ps', '-p', str(identity['pid']), '-o', 'stat='], capture_output=True, text=True
            ).stdout.strip()
            self.assertTrue(not status or status.startswith('Z'), status)
            self.assertLess(time.monotonic() - start, 10)
            self.assertIn('could not read', r.stdout)
        finally:
            if childfile.exists():
                try:
                    os.killpg(json.loads(childfile.read_text())['pgid'], signal.SIGKILL)
                except ProcessLookupError:
                    pass

    def test_cancelled_doctor_cleans_transport(self):
        self.env['TEST_REMOTE'] = 'hang'
        self.env['CODEX_TUNER_TIMEOUT'] = '10'
        childfile = self.root / 'cancel-child.json'
        self.env['TEST_CHILD'] = str(childfile)
        for sig in (signal.SIGINT, signal.SIGTERM):
            with self.subTest(signal=sig):
                childfile.unlink(missing_ok=True)
                process = subprocess.Popen(
                    [sys.executable, str(PLUGIN / 'scripts/setup/doctor.py'), '--repo', str(self.repo)],
                    env=self.env,
                    text=True,
                    stdout=subprocess.PIPE,
                    stderr=subprocess.PIPE,
                    start_new_session=True,
                )
                try:
                    deadline = time.monotonic() + 8
                    while not childfile.exists() and time.monotonic() < deadline:
                        time.sleep(0.02)
                    self.assertTrue(childfile.exists(), 'transport did not start')
                    identity = json.loads(childfile.read_text())
                    process.send_signal(sig)
                    out, err = process.communicate(timeout=5)
                    self.assertEqual(process.returncode, 128 + sig, out + err)
                    state = subprocess.run(
                        ['ps', '-p', str(identity['pid']), '-o', 'stat='], capture_output=True, text=True
                    ).stdout.strip()
                    self.assertTrue(not state or state.startswith('Z'), state)
                finally:
                    if childfile.exists():
                        try:
                            os.killpg(json.loads(childfile.read_text())['pgid'], signal.SIGKILL)
                        except ProcessLookupError:
                            pass
                    if process.poll() is None:
                        process.kill()
                        process.communicate()

    def test_invalid_codex_output_not_reported_as_no_instructions(self):
        self.env['TEST_PROMPT'] = 'not JSON'
        r = self.doctor()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn('could not observe Codex', r.stdout)
        self.assertNotIn('no project instructions', r.stdout)

    def test_empty_codex_output_is_unobserved(self):
        self.env['TEST_PROMPT'] = '[]'
        r = self.doctor()
        self.assertIn('could not observe Codex', r.stdout)
        self.assertNotIn('no project instructions', r.stdout)

    def test_missing_tuner_points_to_plugin_node(self):
        self.env['TEST_PLUGINS'] = '{"installed":[]}'
        r = self.doctor()
        line = next(line for line in r.stdout.splitlines() if 'codex-tuner is not installed' in line)
        self.assertIn('setup install plugin', line)

    def test_malformed_marketplace_does_not_stop_other_observations(self):
        data = json.loads(self.env['TEST_PLUGINS'])
        data['installed'][0]['marketplaceSource'] = ['unexpected']
        self.env['TEST_PLUGINS'] = json.dumps(data)
        r = self.doctor()
        self.assertNotIn('Traceback', r.stderr)
        self.assertIn('could not read newest release', r.stdout)
        self.assertIn('Codex receives project instructions', r.stdout)

    def test_docs_pointer_and_spec_root(self):
        (self.repo / 'wiki').mkdir()
        (self.repo / 'docs/handbook').mkdir(parents=True)
        (self.rules / 'sdlc.local.md').write_text('docs: docs/handbook\n')
        r = self.command('spec-dir.sh')
        self.assertEqual((r.returncode, r.stdout.strip()), (0, 'docs/PLANS'), r.stderr)
        self.assertIn('docs/handbook', self.doctor().stdout)
        (self.rules / 'sdlc.local.md').write_text('docs: docs/missing\n')
        self.assertEqual(self.doctor().returncode, 1)

    def test_ambiguous_docs_never_selects_a_spec_directory(self):
        local = self.rules / 'sdlc.local.md'
        for root in ('docs', 'wiki'):
            (self.repo / root).mkdir()
        for content in ('docs: wiki\ndocs: docs\n', 'docs:   \r\n'):
            with self.subTest(content=content):
                local.write_bytes(content.encode())
                result = self.command('spec-dir.sh')
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(result.stdout, '')
                report = self.doctor()
                self.assertEqual(report.returncode, 1, report.stdout)
                self.assertIn('docs:', report.stdout)
                self.assertNotIn('install docs', report.stdout)
                self.assertEqual(local.read_bytes(), content.encode())

    def test_doctor_does_not_suggest_writing_through_a_link(self):
        owner = self.root / 'owner.md'
        owner.write_text('Owner policy.\n')
        (self.rules / 'sdlc.local.md').symlink_to(owner)
        result = self.doctor()
        self.assertIn('manual', result.stdout)
        self.assertNotIn('install docs', result.stdout)
        self.assertEqual(owner.read_text(), 'Owner policy.\n')

    def test_doctor_names_the_owner_file_of_linked_instructions(self):
        owner = self.repo / 'CLAUDE.md'
        owner.write_text('# Owner\n')
        (self.repo / 'AGENTS.md').symlink_to('CLAUDE.md')
        report = self.doctor().stdout
        line = next(line for line in report.splitlines() if 'agent-rules:' in line)
        self.assertIn('edit ' + str(owner.resolve()), line)
        self.assertNotIn('install agent-rules', line)

    def test_docs_pointer_unreadable_is_not_absent(self):
        (self.rules / 'sdlc.local.md').symlink_to(self.root / 'missing')
        self.assertEqual(self.doctor().returncode, 1)
        self.assertNotEqual(self.command('spec-dir.sh').returncode, 0)

    def test_spec_directory_with_large_tracked_inventory(self):
        oid = (
            subprocess.check_output(['git', 'hash-object', '-w', '--stdin'], input=b'', cwd=self.repo)
            .decode()
            .strip()
        )
        names = ['docs/PLANS/first.md'] + [f'docs/zzz/{i:05d}-' + ('x' * 130) + '.md' for i in range(6000)]
        subprocess.run(
            ['git', 'update-index', '--index-info'],
            cwd=self.repo,
            input=''.join(f'100644 {oid}\t{name}\n' for name in names),
            text=True,
            check=True,
        )
        r = self.command('spec-dir.sh')
        self.assertEqual((r.returncode, r.stdout.strip()), (0, 'docs/PLANS'), r.stderr)

    def test_codex_configuration_failure_names_the_location_once(self):
        self.stub(
            'codex',
            """import sys
print('Error: failed to load bootstrap configuration', file=sys.stderr)
print('    0: /some folder/config.toml:3:11: unclosed array', file=sys.stderr)
print('unrelated diagnostic', file=sys.stderr)
sys.exit(1)
""",
        )
        report = self.doctor()
        self.assertEqual(report.returncode, 0)
        self.assertEqual(report.stdout.count('/some folder/config.toml:3:11'), 1, report.stdout)
        self.assertNotIn('unrelated diagnostic', report.stdout)
        self.assertNotIn('install companions', report.stdout)
        self.assertNotIn('install plugin', report.stdout)
        self.assertIn('agent-rules', report.stdout)

    def test_sdlc_formatting_preserves_content_and_local_answers(self):
        self.assertEqual(self.command('setup/sdlc.py', 'install').returncode, 0)
        dest = self.rules / 'sdlc.md'
        local = self.rules / 'sdlc.local.md'
        local.write_text('docs: none\n')
        text = dest.read_text()
        formatted = text.replace('*previous*', '_previous_').replace('\n- ', '\n+ ').replace('\n\n', '  \n\n\n')
        self.assertNotEqual(text, formatted)
        dest.write_text(formatted)
        report = self.doctor()
        self.assertIn('formatter markup', report.stdout)
        self.assertIn('ok   sdlc:', report.stdout)
        for changed, expected in ((formatted, 0), (formatted.rstrip('\n'), 1), (formatted + 'Owner rule\n', 1)):
            with self.subTest(expected=expected, ending=changed[-12:]):
                dest.write_text(changed)
                result = self.command('setup/sdlc.py', 'install')
                self.assertEqual(result.returncode, expected, result.stdout)
                self.assertEqual(dest.read_text(), changed)
                self.assertEqual(local.read_text(), 'docs: none\n')

    def test_shared_sdlc_idempotence_and_owner_edits(self):
        r = self.command('setup/sdlc.py', 'install', '--repo', str(self.repo))
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        dest = self.rules / 'sdlc.md'
        local = self.rules / 'sdlc.local.md'
        self.assertEqual(dest.read_bytes(), (PLUGIN / 'assets/sdlc/rule.template.md').read_bytes())
        local.write_text('docs: none\nOwner policy.\n')
        before = dest.stat().st_mtime_ns
        r = self.command('setup/sdlc.py', 'install', '--repo', str(self.repo))
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(dest.stat().st_mtime_ns, before)
        self.assertEqual(local.read_text(), 'docs: none\nOwner policy.\n')
        dest.write_text('Owner rule\n')
        r = self.command('setup/sdlc.py', 'install', '--repo', str(self.repo))
        self.assertNotEqual(r.returncode, 0)
        self.assertEqual(dest.read_text(), 'Owner rule\n')
        preview = self.command('setup/sdlc.py', 'check')
        self.assertEqual(preview.returncode, 1)
        self.assertIn('-Owner rule', preview.stdout)
        dest.write_text('Owner edit after check\n')
        for args in ((), ('--replace',)):
            result = self.command('setup/sdlc.py', 'install', *args)
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(dest.read_text(), 'Owner edit after check\n')
            self.assertEqual(local.read_text(), 'docs: none\nOwner policy.\n')


if __name__ == '__main__':
    unittest.main()
