#!/usr/bin/env python3
"""Create a small source ZIP, with a per-file integrity manifest and no dependencies."""
import argparse
import hashlib
import json
from pathlib import Path
import zipfile

ROOT = Path(__file__).resolve().parents[1]
DIRECTORIES = ('src', 'adapters', 'docs', 'examples', 'test', 'tools', 'validation')
ROOT_FILES = ('.gitignore', 'LICENSE', 'README.md', 'package.json')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    version = json.loads((ROOT / 'package.json').read_text())['version']
    parser.add_argument('--output', type=Path, default=ROOT.parent / f'take-a-leak-{version}.zip')
    args = parser.parse_args()
    paths = [ROOT / name for name in ROOT_FILES]
    for directory in DIRECTORIES:
        paths.extend(path for path in (ROOT / directory).rglob('*')
                     if path.is_file() and '__pycache__' not in path.parts and path.suffix != '.pyc')
    payload = {}
    for path in sorted(paths):
        if path.is_symlink():
            raise RuntimeError(f'Refusing to package a symlink: {path}')
        payload[path.relative_to(ROOT).as_posix()] = path.read_bytes()
    if 'validation/results.json' not in payload:
        raise RuntimeError('Run tools/validate.py before packaging')
    if json.loads(payload['validation/results.json']).get('passed') is not True:
        raise RuntimeError('Validation must pass before packaging')
    manifest = ''.join(f'{hashlib.sha256(data).hexdigest()}  {name}\n' for name, data in payload.items())
    payload['MANIFEST.sha256'] = manifest.encode('utf-8')
    args.output.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(args.output, 'w', compression=zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
        for name, data in sorted(payload.items()):
            entry = zipfile.ZipInfo(f'take-a-leak/{name}', date_time=(2026, 12, 22, 0, 0, 0))
            entry.compress_type = zipfile.ZIP_DEFLATED
            entry.external_attr = 0o100644 << 16
            archive.writestr(entry, data, compresslevel=9)
    with zipfile.ZipFile(args.output) as archive:
        if archive.testzip() is not None:
            raise RuntimeError('ZIP integrity check failed')
    digest = hashlib.sha256(args.output.read_bytes()).hexdigest()
    print(f'{args.output}: {len(payload)} files, {args.output.stat().st_size} bytes')
    print(f'SHA-256: {digest}')


if __name__ == '__main__':
    main()
