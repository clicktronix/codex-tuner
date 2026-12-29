#!/usr/bin/env python3
"""Check and fast-forward an authorized local target to a verified candidate."""
import argparse
import os
from pathlib import Path, PurePosixPath
import re
import subprocess
import sys

sys.dont_write_bytecode = True
from delivery_spec import read_spec, require_no_spec


def git(*args, cwd=None):
    return subprocess.check_output(['git', *args], cwd=cwd).decode().rstrip('\n')


def ancestor(older, newer):
    return subprocess.run(['git', 'merge-base', '--is-ancestor', older, newer]).returncode == 0


def require(condition, message):
    if not condition:
        raise ValueError(message)


def has_record(notes, marker):
    """A marker line counts when the next non-blank line is a record, not another marker."""
    for i, line in enumerate(notes):
        if line == marker:
            record = next((text for text in notes[i+1:] if text.strip()), 'codex-tuner-')
            if not record.startswith('codex-tuner-'):
                return True
    return False


def overwritten(old, new, worktree):
    """Untracked files, ignored ones included, that a fast-forward to `new` would replace."""
    # Probe the target volume, which can differ from the candidate checkout.
    marker = Path(worktree) / '.git'
    alias = marker.with_name('.GIT')
    ignore_case = alias.exists() and alias.samefile(marker)

    def key(name):
        return PurePosixPath(name.casefold() if ignore_case else name)

    def listed(*args, cwd=None):
        return [name for name in git(*args, cwd=cwd).split('\0') if name]

    added = {key(name) for name in listed('diff', '--name-only', '-z', '--no-renames', '--diff-filter=A', old, new)}
    folders = {folder for path in added for folder in path.parents}
    lost = []
    for name in listed('ls-files', '-z', '--others', cwd=worktree):
        path = key(name)
        if path in folders or added & {path, *path.parents}:
            lost.append(name)
    return lost


def merge(args):
    root = Path(git('rev-parse', '--show-toplevel'))
    os.chdir(root)
    head = git('rev-parse', 'HEAD')
    require(args.sha == head and not dirty(), 'expected clean candidate HEAD')
    require(re.fullmatch(r'[0-9a-f]+', args.base) and len(args.base) == len(head), 'expected full base SHA')
    if args.no_spec:
        branch, target_branch = args.no_spec
        require(args.thread == 'local', 'without a spec use local review')
        require_no_spec(head, branch, target_branch)
        companion = False
    else:
        spec = read_spec(head, args.spec)
        require(spec.get('host') == 'local' and spec.get('merge') == 'ff' and spec.get('ci', '').startswith('none:'),
                'local delivery needs host: local, merge: ff and ci: none:<reason>')
        require(spec['delivery'] == 'merge' or args.check_only, 'local merge is reserved')
        require(spec.get('review') in ('claude', 'local'), 'local merge needs review: claude or local')
        branch, target_branch = spec['branch'], spec['target']
        companion = spec['review'] == 'claude'
    git('check-ref-format', '--branch', target_branch)
    require(git('symbolic-ref', '--short', 'HEAD') == branch, 'candidate must be on the task branch')
    target = 'refs/heads/' + target_branch
    old = git('rev-parse', '--verify', target)
    require(args.base != args.sha, 'review needs a proper comparison base')
    require(ancestor(args.base, args.sha), 'the reviewed base is not an ancestor of the candidate')
    require(ancestor(old, args.sha), f'the target advanced to {old} and the candidate does not include it: '
            'integrate it, re-verify, obtain approval for the new candidate, then merge')
    if args.no_spec:
        require(ancestor(args.base, old), 'comparison base is outside the target history')
    if companion:
        subprocess.run(['bash', Path(__file__).with_name('check-review.sh'), args.thread,
                        args.sha, args.base, args.spec], check=True)
    try:
        notes = git('notes', '--ref=codex-tuner', 'show', args.sha).splitlines()
    except subprocess.CalledProcessError:
        raise ValueError('no codex-tuner notes on the candidate') from None
    approval = f'codex-tuner-verdict: APPROVE {args.sha}'
    verdicts = [i for i, line in enumerate(notes) if line in (
        approval, f'codex-tuner-verdict: REQUEST_CHANGES {args.sha}')]
    require(verdicts and notes[verdicts[-1]] == approval, 'missing current APPROVE')
    next_line = notes[verdicts[-1]+1:verdicts[-1]+2]
    scope = next_line[0] if next_line and next_line[0].startswith('codex-tuner-scope:') else ''
    expected = f'codex-tuner-scope: {branch} {target_branch} {args.base}' if args.no_spec else ''
    require(scope == expected, 'approval scope changed; review this comparison again')
    require(has_record(notes, 'codex-tuner-verified: ' + args.sha), 'missing exact-candidate verification')
    prefix = f'codex-tuner-local-ci: {args.sha} '
    require(any(line.startswith(prefix) and line[len(prefix):].strip() for line in notes), 'missing local CI evidence')
    worktree = None
    for entry in git('worktree', 'list', '--porcelain', '-z').split('\0\0'):
        rows = entry.split('\0')
        if 'branch ' + target in rows:
            worktree = rows[0][len('worktree '):]
            break
    if worktree:
        require(not dirty(worktree) and git('symbolic-ref', 'HEAD', cwd=worktree) == target
                and git('rev-parse', 'HEAD', cwd=worktree) == old, 'target worktree changed or is dirty')
        lost = overwritten(old, args.sha, worktree)
        require(not lost, f'the candidate would overwrite files that are not tracked in {worktree}: '
                + ', '.join(lost))
    if args.check_only:
        print(f'would fast-forward {target} from {old} to {args.sha}')
        return
    if worktree:
        git('merge', '--ff-only', '--no-overwrite-ignore', args.sha, cwd=worktree)
    else:
        git('update-ref', target, args.sha, old)
    require(git('rev-parse', target) == args.sha, 'target moved after merge')
    print(f'{target} now at {args.sha}')


def dirty(cwd=None):
    return git('status', '--porcelain', '-uall', '--ignore-submodules=none', cwd=cwd)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check-only', action='store_true')
    for name in ('sha', 'thread', 'base'):
        parser.add_argument(name)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument('spec', nargs='?')
    source.add_argument('--no-spec', nargs=2, metavar=('BRANCH', 'TARGET'))
    try:
        merge(parser.parse_args())
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        sys.exit(f'codex-tuner local merge: {error}')
