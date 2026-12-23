#!/usr/bin/env python3
"""Optional source-only setup of the stock Lua 5.4.7 interpreter for offline tests."""
import argparse
import hashlib
from pathlib import Path
import shutil
import subprocess
import tarfile
import urllib.request

URL = 'https://www.lua.org/ftp/lua-5.4.7.tar.gz'
SHA256 = '9fbf5e28ef86c69858f6d3d34eccc32e911c1a28b4120ff3e84aaa70cfbf1e30'


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--directory', type=Path, required=True)
    args = parser.parse_args()
    root = args.directory.absolute()
    if root.exists():
        raise SystemExit('Choose a fresh tooling directory; existing files are never overwritten.')
    if not shutil.which('make') or not shutil.which('gcc'):
        raise SystemExit('Source setup needs make/gcc. Alternatively provide a stock Lua 5.4 interpreter with --lua.')
    data = urllib.request.urlopen(URL, timeout=60).read()
    if hashlib.sha256(data).hexdigest() != SHA256:
        raise SystemExit('Official Lua source checksum mismatch')
    root.mkdir(parents=True)
    archive = root / 'lua-5.4.7.tar.gz'
    archive.write_bytes(data)
    with tarfile.open(archive) as package:
        for entry in package.getmembers():
            name = Path(entry.name)
            if (name.is_absolute() or '..' in name.parts or name.parts[0] != 'lua-5.4.7' or
                    not (entry.isfile() or entry.isdir())):
                raise SystemExit('Unexpected path or link in source archive')
        package.extractall(root)
    subprocess.run(['make', '-C', str(root / 'lua-5.4.7'), 'generic', '-j2'], check=True)
    print('Offline test tool:', root / 'lua-5.4.7/src/lua')
    print('No SDK, runner or game binary has been downloaded or installed.')


if __name__ == '__main__':
    main()
