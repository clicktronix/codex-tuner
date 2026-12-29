"""Inspect the shared heavy list without executing any of its commands."""
import argparse
from pathlib import Path
import subprocess

LIST = Path('.claude/cc-tuner/heavy-commands')


def entries(root):
    path = root / LIST
    if any((root / parent).is_symlink() for parent in (LIST, *LIST.parents)):
        raise ValueError(f'inspect linked {LIST} before use')
    if not path.exists():
        return None
    if not path.is_file():
        raise ValueError(f'expected a regular file at {LIST}')
    lines = path.read_text(encoding='utf-8').splitlines()
    return [words for line in lines if (words := line.partition('#')[0].split())]


def matches(command, prefixes):
    for prefix in prefixes:
        if command[:len(prefix)] != prefix:
            continue
        rest = command[len(prefix):]
        if all(word.startswith('-') or
               (i > 0 and rest[i-1].startswith('-') and word.isascii() and word.isdigit())
               for i, word in enumerate(rest)):
            return True
    return False


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('command', nargs='+', help='one command with its arguments, after --')
    args = parser.parse_args()
    try:
        root = Path(subprocess.check_output(['git', 'rev-parse', '--show-toplevel'], text=True).removesuffix('\n'))
        print('heavy' if matches(args.command, entries(root) or []) else 'unlisted')
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        parser.error(str(error))
