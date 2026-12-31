"""Apply the port's checked patches to the pinned amiga-recomp source."""
import hashlib
import json
import re
from pathlib import Path


def digest(data):
    return hashlib.sha256(data).hexdigest()


def apply_hunks(original, patch):
    lines = original.splitlines(keepends=True)
    changes = patch.splitlines(keepends=True)
    result = []
    cursor = 0
    index = 2  # unified diff file headers
    while index < len(changes):
        match = re.match(r'@@ -(\d+)(?:,\d+)? \+\d+(?:,\d+)? @@', changes[index])
        if not match:
            raise ValueError('Invalid framework patch header')
        start = max(int(match.group(1)) - 1, 0)
        if start < cursor:
            raise ValueError('Overlapping framework patch hunks')
        result.extend(lines[cursor:start])
        cursor = start
        index += 1
        while index < len(changes) and not changes[index].startswith('@@ '):
            operation, content = changes[index][0], changes[index][1:]
            if operation in (' ', '-'):
                if cursor >= len(lines) or lines[cursor] != content:
                    raise ValueError('Framework patch context differs from pinned source')
                cursor += 1
            if operation in (' ', '+'):
                result.append(content)
            if operation not in (' ', '+', '-'):
                raise ValueError('Unsupported framework patch line')
            index += 1
    result.extend(lines[cursor:])
    return ''.join(result)


def apply_framework(framework, patches):
    manifest = json.loads((patches / 'manifest.json').read_text())
    prepared = []
    for item in manifest:
        target = framework / item['path']
        content = target.read_bytes()
        if digest(content) == item['after_sha256']:
            continue
        patch = item['patch']
        if digest(content) == item.get('upgrade_sha256'):
            patch = item['upgrade_patch']
        elif digest(content) != item['before_sha256']:
            raise ValueError('Unexpected framework revision for ' + item['path'])
        updated = apply_hunks(content.decode(), (patches / patch).read_text()).encode()
        if digest(updated) != item['after_sha256']:
            raise ValueError('Framework patch result checksum differs for ' + item['path'])
        prepared.append((target, updated))
    # Validate all inputs before changing any source file. Re-running after an
    # interrupted write accepts files that already have the expected result.
    for target, updated in prepared:
        temporary = target.with_name(target.name + '.virus-new')
        temporary.write_bytes(updated)
        temporary.replace(target)
