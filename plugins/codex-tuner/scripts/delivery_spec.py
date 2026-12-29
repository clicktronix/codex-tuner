"""Read delivery fields from the exact commit named by a run or review receipt."""
import json
from pathlib import PurePosixPath
import re
import subprocess
import sys


def outside_examples(text):
    fence = ''
    for line in text.splitlines():
        if fence:
            end = line.strip()
            if len(end) >= len(fence) and not end.strip(fence[0]):
                fence = ''
            continue
        opening = re.match(r'^ {0,3}(`{3,}|~{3,})', line)
        if opening and (opening[1][0] == '~' or '`' not in line[opening.end():]):
            fence = opening[1]
        else:
            yield line


def require_no_spec(sha, branch, target):
    if branch == target:
        raise ValueError('expected distinct source and target branches')
    for name in (branch, target):
        subprocess.run(['git', 'check-ref-format', 'refs/heads/' + name], check=True)
    root = subprocess.check_output(['git', 'rev-parse', '--show-toplevel'], text=True).rstrip('\n')
    # Search Markdown in the reviewed tree, even for paths marked -diff.
    git = ['git', '-C', root]
    paths = [':(icase)*.' + ext for ext in ('md', 'markdown', 'mdx')]
    found = subprocess.run([*git, 'grep', '--no-color', '-a', '-l', '-z', '-E', '^branch:', sha, '--', *paths],
                           stdout=subprocess.PIPE)
    if found.returncode == 1:
        return
    found.check_returncode()
    for entry in found.stdout.split(b'\0'):
        if not entry:
            continue
        text = subprocess.check_output([*git, 'cat-file', 'blob', entry]).decode(errors='replace')
        text = '\n'.join(outside_examples(text))
        sections = re.split(r'(?m)^## ', text)
        delivery = [part for part in sections[1:] if part.split('\n', 1)[0].rstrip() == 'Delivery']
        for body in delivery or [text]:
            if not delivery and not re.search(r'(?m)^target:', body):
                continue
            for value in re.findall(r'(?m)^branch:(.*)$', body):
                if value.strip().partition(' — ')[0] == branch:
                    path = entry.partition(b':')[2].decode(errors='replace')
                    raise ValueError(f'{path} declares branch {branch}; resolve its delivery contract first')


def read_spec(sha, name):
    path = PurePosixPath(name)
    if not name or path.is_absolute() or '..' in path.parts or any(ord(c) < 32 or ord(c) == 127 for c in name):
        raise ValueError('invalid repository-relative spec path')
    root = subprocess.check_output(['git', 'rev-parse', '--show-toplevel'], text=True).rstrip('\n')
    entry = subprocess.check_output(['git', '-C', root, '--literal-pathspecs', 'ls-tree', '-z', sha, '--', name])
    mode = entry.partition(b' ')[0]
    if mode not in (b'100644', b'100755'):
        raise ValueError(f'spec must be a tracked regular file at {sha}: {name}')
    content = subprocess.check_output(['git', '-C', root, 'show', f'{sha}:{name}'], text=True)
    lines = content.splitlines()
    headings = [i for i, line in enumerate(lines) if line.rstrip() == '## Delivery']
    if len(headings) > 1:
        raise ValueError('duplicate Delivery section')
    if headings:
        start = headings[0] + 1
        end = next((i for i in range(start, len(lines)) if lines[i].startswith('## ')), len(lines))
        lines = lines[start:end]
    fields = {}
    for line in lines:
        match = re.match(r'^(branch|target|merge|ci|host|delivery|review):\s*(.*)$', line)
        if match:
            key, value = match.groups()
            # Older spec templates append a description after the mode; a `none:` reason is free text.
            if not (key == 'ci' and value.startswith('none:')):
                value = value.partition(' — ')[0]
            value = value.strip()
            if key in fields or not value:
                raise ValueError(f'duplicate or empty spec field {key}')
            fields[key] = value
    if not fields.get('target'):
        raise ValueError('spec must declare exactly one delivery target')
    for key, allowed in [('host', ('github', 'gitlab', 'local', 'pending')),
                         ('delivery', ('local', 'draft', 'pr', 'merge')),
                         ('review', ('claude', 'local')),
                         ('merge', ('squash', 'merge', 'ff'))]:
        if key in fields and fields[key] not in allowed:
            raise ValueError(f'invalid {key} in spec')
    if 'ci' in fields and not re.fullmatch(r'required|any|none:\s*\S.*', fields['ci']):
        raise ValueError('invalid ci in spec: required, any or none:<reason>')
    if fields.get('merge') == 'ff' and fields.get('host') != 'local':
        raise ValueError('merge: ff needs host: local')
    if not fields.get('branch'):
        raise ValueError('spec must name the task branch')
    # What a gate would refuse after review is refused here, so an approved contract does not fail there.
    if fields['branch'] == fields['target']:
        raise ValueError('target and task branch must differ')
    if fields.get('host') == 'pending' and fields.get('delivery') in ('draft', 'pr', 'merge'):
        raise ValueError('host: pending cannot deliver draft, pr or merge: settle the host before review')
    if fields.get('host') == 'local' and fields.get('delivery') not in ('local', 'merge'):
        raise ValueError('host: local needs delivery: local or merge')
    if fields.get('host') == 'local' and fields['delivery'] == 'merge':
        if 'review' not in fields:
            raise ValueError('local merge needs review: claude or local')
        if fields.get('merge') != 'ff':
            raise ValueError('local merge needs merge: ff')
        if not fields.get('ci', '').startswith('none:'):
            raise ValueError('local merge needs ci: none:<reason>')
    return fields


if __name__ == '__main__':
    try:
        if sys.argv[1:2] == ['--no-spec']:
            require_no_spec(*sys.argv[2:])
        else:
            print(json.dumps(read_spec(*sys.argv[1:])))
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        sys.exit(f'codex-tuner contract: {error}')
