#!/usr/bin/env python3
"""Read-only Codex setup facts. Judgement and writes belong to the setup skill."""

import argparse
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import time

sys.dont_write_bytecode = True
from heavy_commands import entries

PLUGIN = Path(__file__).resolve().parents[2]


def stop(child):
    """Release only the process group created for this observation."""
    # Defer cancellation until TERM/KILL and reaping finish; deliver it when restoring the mask.
    previous = signal.pthread_sigmask(signal.SIG_BLOCK, {signal.SIGINT, signal.SIGTERM})
    try:
        for sig in (signal.SIGTERM, signal.SIGKILL):
            # macOS can reject killpg on a zombie-only group. Reap the leader first,
            # but still signal the group: surviving transport children may remain.
            if sig == signal.SIGKILL:
                child.poll()
            try:
                os.killpg(child.pid, sig)
            except ProcessLookupError:
                pass
            if sig == signal.SIGTERM:
                time.sleep(0.2)
        # A helper outside the group can still hold the write ends. Discard partial
        # output and reap only the process we started, without waiting for pipe EOF.
        child.stdout.close()
        child.stderr.close()
        child.wait()
    finally:
        signal.pthread_sigmask(signal.SIG_SETMASK, previous)


def command(argv, cwd, timeout):
    """Bound an observation and its transport children, including caller cancellation."""
    try:
        child = subprocess.Popen(
            argv,
            cwd=cwd,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            start_new_session=True,
        )
    except OSError as exc:
        return 127, '', str(exc)
    try:
        stdout, stderr = child.communicate(timeout=timeout)
        return child.returncode, stdout, stderr
    except subprocess.TimeoutExpired:
        stop(child)
        return 124, '', 'timed out'
    except BaseException:
        stop(child)
        raise


def version(text):
    match = re.fullmatch(r'v?(\d+)\.(\d+)\.(\d+)', str(text))
    return tuple(map(int, match.groups())) if match else None


class Doctor:
    def __init__(self, start_dir, timeout):
        self.start_dir = start_dir
        self.repo = start_dir
        self.timeout = timeout
        self.missing = False

    def run(self, *argv):
        return command(list(argv), self.start_dir, self.timeout)

    def row(self, level, text):
        print(f'{level:4} {text}')
        self.missing |= level == 'MISS'

    def plugins(self):
        observed = {}
        for name in ('codex-tuner', 'codex-cc-triage'):
            rc, out, error = self.run('codex', 'plugin', 'list', '--json', '--marketplace', name)
            if rc:
                # Show the file and position once, without echoing configuration contents.
                location = re.search(r'(/[^:\n]*/config\.toml:\d+:\d+)', error)
                if location or 'Error loading configuration' in error or 'failed to load bootstrap configuration' in error:
                    source = location.group(1) if location else 'config.toml'
                    self.row('WARN', f'Codex configuration error in {source}. Plugin status unobserved.')
                    return
            try:
                entries = json.loads(out)['installed'] if rc == 0 else None
                if not isinstance(entries, list) or any(not isinstance(p, dict) for p in entries):
                    raise ValueError()
            except (ValueError, TypeError, KeyError):
                self.row(
                    'WARN', f'could not list {name}; inspect codex plugin list --json --marketplace {name}'
                )
                continue
            observed[name] = next(
                (
                    p
                    for p in entries
                    if p.get('name') == name and p.get('installed') is True and p.get('enabled') is True
                ),
                None,
            )
        if 'codex-cc-triage' in observed:
            if observed['codex-cc-triage']:
                self.row('ok', 'Claude review companion enabled (version and Claude login unchecked)')
            else:
                self.row(
                    'WARN',
                    'Claude review companion unavailable; required review remains pending — $codex-tuner:setup install companions',
                )
        if 'codex-tuner' not in observed:
            return
        tuner = observed['codex-tuner']
        if not tuner:
            self.row('WARN', 'codex-tuner is not installed and enabled — $codex-tuner:setup install plugin')
            return
        current = tuner.get('version', 'unknown')
        source = tuner.get('marketplaceSource') or {}
        if not isinstance(source, dict):
            source = {}
        url = source.get('source') if source.get('sourceType') == 'git' else None
        cached = 'unknown'
        install_source = tuner.get('source') or {}
        cache_path = install_source.get('path') if isinstance(install_source, dict) else None
        if isinstance(cache_path, str) and cache_path:
            try:
                manifest = json.loads((Path(cache_path) / '.codex-plugin/plugin.json').read_text())
                if isinstance(manifest, dict):
                    cached = manifest.get('version', 'unknown')
            except (OSError, ValueError, TypeError):
                pass
        rc, tags, _ = (
            self.run('git', 'ls-remote', '--tags', '--', url) if isinstance(url, str) and url else (1, '', '')
        )
        releases = (
            [version(line.split('refs/tags/', 1)[1]) for line in tags.splitlines() if 'refs/tags/' in line]
            if rc == 0
            else []
        )
        releases = [v for v in releases if v is not None]
        if not releases:
            self.row(
                'WARN', f'codex-tuner {current}: could not read newest release; cached {cached} may be stale'
            )
        elif version(current) is None:
            self.row('WARN', f'cannot compare installed version {current}')
        else:
            newest = max(releases)
            latest = '.'.join(map(str, newest))
            if version(current) < newest:
                self.row(
                    'WARN', f'codex-tuner {current} is behind {latest} — $codex-tuner:setup install plugin'
                )
            else:
                self.row('ok', f'codex-tuner {current} current (newest release {latest})')
        cache_root = Path(os.environ.get('CODEX_HOME', Path.home() / '.codex')) / 'plugins/cache'
        if cache_root.resolve() in PLUGIN.parents:
            running = json.loads((PLUGIN / '.codex-plugin/plugin.json').read_text())['version']
            if version(running) and version(current) and version(running) < version(current):
                self.row(
                    'WARN',
                    f'running copy {running} is older than installed {current}; start a new Codex session',
                )
            else:
                self.row('ok', f'running copy {running}; a session already open may still need restarting')
        else:
            self.row('ok', 'dev checkout, version not compared')

    def repository(self):
        try:
            commands = entries(self.repo)
        except (OSError, ValueError) as error:
            self.row('WARN', f'cannot read heavy-command list: {error}')
        else:
            if commands:
                unit = 'entry' if len(commands) == 1 else 'entries'
                self.row('ok', f'heavy-command list: {len(commands)} {unit} (.claude/cc-tuner/heavy-commands)')
            else:
                state = 'not written' if commands is None else 'has no entries'
                self.row('WARN', f'heavy-command list {state} — $codex-tuner:setup install heavy-commands')
        for node, script in (('agent-rules', 'agent-rules-setup.py'), ('sdlc', 'setup/sdlc.py')):
            rc, out, _ = self.run(
                sys.executable, str(PLUGIN / 'scripts' / script), 'check', '--repo', str(self.repo)
            )
            message = out.strip().splitlines()[-1] if out.strip() else 'could not inspect'
            if rc == 1 and message.startswith(('MISSING', 'OUTDATED')):
                message += f' — $codex-tuner:setup install {node}'
            self.row('ok' if rc == 0 else 'WARN' if rc == 1 else 'MISS', f'{node}: {message}')
        rc, out, error = self.run('bash', str(PLUGIN / 'scripts/spec-dir.sh'), '--docs-pointer')
        pointer = out.strip()
        if rc:
            self.row('MISS', f'could not read docs pointer: {error.strip()}')
        elif not pointer:
            self.row('WARN', 'docs pointer not set — $codex-tuner:setup install docs')
        elif pointer == 'none' or pointer.startswith(('http://', 'https://')):
            self.row('ok', f'docs pointer: {pointer}')
        elif not (self.repo / pointer).is_dir():
            self.row(
                'MISS', f'docs pointer names {pointer}, which is not a directory. Resolve manually.'
            )
        else:
            self.row('ok', f'docs pointer: {pointer}')

    def delivery(self):
        rc, out, _ = self.run('git', 'remote')
        if rc:
            self.row('MISS', 'could not inspect Git remotes')
            return
        if not out.strip():
            self.row('ok', 'local repository; no forge authentication needed')
            return
        rc, out, _ = self.run(sys.executable, str(PLUGIN / 'scripts/destination.py'))
        if rc:
            self.row('WARN', 'delivery destination unresolved; select the task remote before publication')
            return
        _, host, project = out.strip().split('\t')
        self.row('ok', f'delivery destination: {host}/{project}')
        cli = 'gh' if host == 'github.com' else 'glab' if host == 'gitlab.com' else None
        if cli:
            rc, _, _ = self.run(cli, 'auth', 'status', '--hostname', host, *(['--active'] if cli == 'gh' else []))
            if rc and cli == 'gh':  # An older gh has no --active.
                rc, _, _ = self.run(cli, 'auth', 'status', '--hostname', host)
            self.row(
                'ok' if rc == 0 else 'WARN',
                f'{cli} authenticated to {host}'
                if rc == 0
                else f'{cli} unavailable or not authenticated to {host}; external delivery pending',
            )
        else:
            self.row('WARN', 'check the spec host and its CLI/authentication before external delivery')

    def instructions(self):
        rc, out, _ = self.run('codex', 'debug', 'prompt-input', 'x')
        try:
            payload = json.loads(out) if rc == 0 else None
            if not isinstance(payload, list):
                raise ValueError()
            dirs = []
            observed = False
            for message in payload:
                if (
                    not isinstance(message, dict)
                    or message.get('type') != 'message'
                    or message.get('role') != 'user'
                ):
                    continue
                content = message.get('content')
                if not isinstance(content, list):
                    continue
                for block in content:
                    if not isinstance(block, dict) or block.get('type') != 'input_text':
                        continue
                    text = block.get('text', '')
                    if isinstance(text, str) and text:
                        observed = True
                    first = text.split('\n', 1)[0] if isinstance(text, str) else ''
                    prefix = '# AGENTS.md instructions for '
                    if first.startswith(prefix):
                        dirs.append(first[len(prefix) :])
            if not observed:
                raise ValueError('no input text observed')
            self.row(
                'ok',
                'Codex receives project instructions from: ' + ', '.join(dict.fromkeys(dirs))
                if dirs
                else 'Codex receives no project instructions here; global instructions are separate',
            )
        except (ValueError, TypeError):
            self.row('WARN', 'could not observe Codex instruction input; parity is unproved')


def main():
    def terminate(signum, _frame):
        raise SystemExit(128 + signum)

    signal.signal(signal.SIGTERM, terminate)
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        '--repo',
        default='.',
        help='Session start directory inside the target checkout (default: current directory)',
    )
    args = parser.parse_args()
    try:
        timeout = float(os.environ.get('CODEX_TUNER_TIMEOUT', '10'))
        if not 0 < timeout <= 60:
            raise ValueError()
    except ValueError:
        parser.error('CODEX_TUNER_TIMEOUT must be between 0 and 60 seconds')
    root = Path(args.repo).resolve()
    if not root.is_dir():
        parser.error('repository directory does not exist')
    doctor = Doctor(root, timeout)
    if not shutil.which('git'):
        doctor.row('MISS', 'git is required')
        return 1
    rc, out, _ = doctor.run('git', 'rev-parse', '--show-toplevel')
    if rc:
        doctor.row('MISS', 'not a Git repository')
        return 1
    doctor.repo = Path(out.removesuffix('\n')).resolve()
    doctor.plugins()
    doctor.repository()
    doctor.delivery()
    doctor.instructions()
    doctor.row(
        'MISS' if doctor.missing else 'ok',
        'doctor: blockers found' if doctor.missing else 'doctor: no blockers',
    )
    return int(doctor.missing)


if __name__ == '__main__':
    try:
        raise SystemExit(main())
    except KeyboardInterrupt:
        raise SystemExit(130)
    except (OSError, ValueError) as exc:
        print(f'MISS doctor could not finish: {exc}')
        raise SystemExit(1)
