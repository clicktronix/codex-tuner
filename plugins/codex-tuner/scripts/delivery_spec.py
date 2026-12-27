"""Read delivery fields from the exact commit named by a run or review receipt."""
import json
from pathlib import PurePosixPath
import re
import subprocess
import sys


def read_spec(sha, name, *, local_only=False):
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
        if not local_only:
            raise ValueError('host: pending cannot deliver draft, pr or merge: settle the host before review')
        # Older specs recorded a future publication even while the host was unknown.
        fields['delivery'] = 'local'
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
        local_only = sys.argv[1:2] == ['--local-only']
        args = sys.argv[2:] if local_only else sys.argv[1:]
        print(json.dumps(read_spec(*args, local_only=local_only)))
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        sys.exit(f'codex-tuner contract: {error}')
