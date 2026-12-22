#!/usr/bin/env python3
"""Give every step of the pack a hidden ID that never changes.

A step's number is its place in the table, so steps can be moved and renumbered. Its ID is what results and
findings follow. The ID sits after the number, in an HTML comment that GitHub does not show:

    | 3 <!-- id:k7qa --> | Open Settings. | Settings opens. |

Run it after adding steps, from anywhere:

    python3 add-step-ids.py            # adds an ID to every step row that has none
    python3 add-step-ids.py --check    # changes nothing; fails if a row has no ID or an ID is used twice

Rules for authors: never type, edit or copy an ID. A copied row keeps the ID of the row it was copied from:
delete the comment in the copy and run this script. A reworded step keeps its ID. A step that now checks
something else is a new step: delete the row and add a new one.
"""
import argparse
import re
import secrets
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ALPHABET = 'abcdefghjkmnpqrstuvwxyz23456789'
HEADER = re.compile(r'^\|\s*#\s*\|\s*(do|task)\s*\|\s*(expect|what to notice|record)\s*\|', re.I)
ROW = re.compile(r'^(\|\s*)(\d+)(\s*(?:<!--\s*id:([a-z0-9]+)\s*-->)?\s*)(\|.*)$')


def step_rows(lines):
    """Yield the index of every row of every step table."""
    i = 0
    while i < len(lines):
        if HEADER.match(lines[i]) and i + 1 < len(lines) and re.match(r'^\|[\s:|-]+\|\s*$', lines[i + 1]):
            i += 2
            while i < len(lines) and lines[i].startswith('|'):
                yield i
                i += 1
        else:
            i += 1


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    ap.add_argument('--check', action='store_true', help='change nothing; exit 1 if a row has no ID or an ID is used twice')
    ap.add_argument('--dir', default=str(HERE), help='the pack folder (default: the folder of this script)')
    a = ap.parse_args()

    files = sorted(Path(a.dir).glob('*.md'))
    texts = {f: f.read_text(encoding='utf-8') for f in files}
    seen, problems, missing = {}, [], []
    for f, text in texts.items():
        lines = text.split('\n')
        for i in step_rows(lines):
            m = ROW.match(lines[i])
            if not m:
                problems.append(f'{f.name}:{i + 1}: the first cell must be a step number, then its ID.')
                continue
            sid = m.group(4)
            if not sid:
                missing.append((f, i))
            elif sid in seen:
                problems.append(f'{f.name}:{i + 1}: ID {sid} is also used at {seen[sid]}. Delete the comment in the copied row and run this script.')
            else:
                seen[sid] = f'{f.name}:{i + 1}'

    if a.check:
        problems += [f'{f.name}:{i + 1}: this step has no ID. Run python3 add-step-ids.py.' for f, i in missing]
        print('\n'.join(problems) if problems else f'Every step has its own ID ({len(seen)} steps).')
        sys.exit(1 if problems else 0)
    if problems:
        sys.exit('\n'.join(problems))

    def new_id():
        while True:
            sid = ''.join(secrets.choice(ALPHABET) for _ in range(4))
            if sid not in seen:
                seen[sid] = 'new'
                return sid

    changed = set()
    for f, i in missing:
        lines = texts[f].split('\n')
        m = ROW.match(lines[i])
        lines[i] = f'{m.group(1)}{m.group(2)} <!-- id:{new_id()} --> {m.group(5)}'
        texts[f] = '\n'.join(lines)
        changed.add(f)
    for f in changed:
        f.write_text(texts[f], encoding='utf-8')
    print(f'Added {len(missing)} IDs in {len(changed)} files.' if missing else 'Every step already has an ID.')


if __name__ == '__main__':
    main()
