#!/usr/bin/env python3
"""Check or install the canonical SDLC rule shared with cc-tuner."""

import argparse
import difflib
import os
from pathlib import Path
import subprocess
import tempfile

TEMPLATE = Path(__file__).resolve().parents[2] / 'assets/sdlc/rule.template.md'


def read(path):
    if path.is_symlink() or (path.exists() and not path.is_file()):
        raise ValueError(f'inspect the owner of {path}; nothing written')
    return path.read_bytes() if path.exists() else None


def create(path, content):
    if any(p.is_symlink() for p in path.parents):
        raise ValueError(f'inspect linked parent of {path}; nothing written')
    path.parent.mkdir(parents=True, exist_ok=True)
    # Publish the complete file only if the name is still free.
    with tempfile.NamedTemporaryFile(dir=path.parent, prefix='.sdlc-') as temp:
        temp.write(content)
        temp.flush()
        os.chmod(temp.name, 0o644)
        os.link(temp.name, path)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('mode', choices=['check', 'install'])
    parser.add_argument('--repo', default='.')
    args = parser.parse_args()
    root = Path(
        subprocess.check_output(
            ['git', '-C', args.repo, 'rev-parse', '--show-toplevel'], text=True
        ).removesuffix('\n')
    ).resolve()
    dest = root / '.claude/rules/sdlc.md'
    local = dest.with_name('sdlc.local.md')
    expected = TEMPLATE.read_bytes()
    if not expected:
        raise ValueError('empty SDLC template; nothing written')
    current = read(dest)
    local_text = read(local)
    if current == expected:
        print(f'OK {dest}: shared rule current')
    elif current is not None and subprocess.run(
        ['bash', Path(__file__).with_name('sdlc-format.sh'), dest, TEMPLATE]
    ).returncode == 0:
        print(f'OK {dest}: shared rule current (formatter markup only)')
    else:
        print(
            ''.join(
                difflib.unified_diff(
                    (current or b'').decode().splitlines(True),
                    expected.decode().splitlines(True),
                    fromfile=str(dest),
                    tofile=str(TEMPLATE),
                )
            ),
            end='',
        )
        if current is not None or args.mode == 'check':
            print(
                'MISSING SDLC rule'
                if current is None
                else 'SDLC rule differs, reconcile manually. Nothing written.'
            )
            return 1
        create(dest, expected)
        print(f'INSTALLED {dest}')
    if local_text is None:
        if args.mode == 'check':
            print('MISSING sdlc.local.md')
            return 1
        create(local, '# SDLC — repository-specific deltas\n\n'.encode())
        print(f'CREATED {local}')
    return 0


if __name__ == '__main__':
    try:
        raise SystemExit(main())
    except (OSError, ValueError, subprocess.CalledProcessError) as exc:
        print(f'ERROR: {exc}')
        raise SystemExit(2)
