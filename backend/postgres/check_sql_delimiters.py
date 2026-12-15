"""Check TARVOKA's line-based dollar-quoted SQL convention, not SQL syntax."""
import argparse
from pathlib import Path
import re

OPEN = re.compile(r'\b(?:AS|DO)\s+(\$\$|\$[A-Za-z_][A-Za-z0-9_]*\$|\$)\s*$')
CLOSE = re.compile(r'^\s*(\$\$|\$[A-Za-z_][A-Za-z0-9_]*\$|\$);\s*$')


def issues(source):
    opened = None
    errors = []
    for n, line in enumerate(source.splitlines(), 1):
        if line.lstrip().startswith('--'):
            continue
        start, end = OPEN.search(line), CLOSE.fullmatch(line)
        if start:
            tag = start[1]
            if tag == '$' or opened is not None:
                errors.append(n)
            else:
                opened = (tag, n)
        elif end:
            if opened is None or end[1] != opened[0]:
                errors.append(n)
            else:
                opened = None
    if opened is not None:
        errors.append(opened[1])
    return sorted(set(errors))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('files', nargs='+', type=Path)
    args = parser.parse_args()
    failed = False
    for file in args.files:
        for line in issues(file.read_text(encoding='utf-8')):
            print(f'{file}:{line}: invalid dollar-quote boundary')
            failed = True
    if not failed:
        print(f'PASS SQL delimiter convention: {len(args.files)} files')
    return int(failed)


if __name__ == '__main__':
    raise SystemExit(main())
