#!/usr/bin/env python3
"""Offline gameplay build/tests and synthetic staging for the experimental Lua adapter."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from tools import installer as safe

MOD = ROOT / 'adapters/vicehook016/mod'
PREFIX = 'scripts/take-a-leak/'
OWNER = 'take-a-leak.vicehook016'
RECEIPT = '.take-a-leak-sdk-receipt.json'
MARKER = '.take-a-leak-vicehook-test.json'
SOURCES = {
    'main.lua': 'adapters/vicehook016/mod/main.lua',
    'manifest.ini': 'adapters/vicehook016/mod/manifest.ini',
    'tal/vicehook016.lua': 'adapters/vicehook016/mod/tal/vicehook016.lua',
    'tal/gameplay.lua': 'adapters/vicehook016/mod/tal/gameplay.lua',
    'tal/input.lua': 'adapters/vicehook016/mod/tal/input.lua',
    'tal/sdk016.lua': 'adapters/vicehook016/mod/tal/sdk016.lua',
    'tal/native.lua': 'adapters/vicehook016/mod/tal/native.lua',
    'tal/reactions.lua': 'adapters/vicehook016/mod/tal/reactions.lua',
    'profile.lua': 'adapters/vicehook016/mod/profile.lua',
    'sdk.lock.json': 'adapters/vicehook016/sdk.lock.json',
    'README.md': 'adapters/vicehook016/README.md',
    'LICENSE': 'LICENSE',
}
LEGACY_SOURCES = {'main.lua','manifest.ini','tal/vicehook016.lua','sdk.lock.json','README.md','LICENSE'}
PRE_HOSTILITY_SOURCES = set(SOURCES) - {'tal/reactions.lua'}


def digest(data):
    return hashlib.sha256(data).hexdigest()


def lua_path(selected=None):
    candidate = selected or os.environ.get('TAKE_A_LEAK_LUA') or shutil.which('lua5.4') or shutil.which('lua')
    if not candidate:
        raise safe.InstallError('Provide --lua /path/to/stock-Lua-5.4. No SDK or runner binary is downloaded.')
    result = subprocess.run([str(candidate), '-v'], capture_output=True, text=True, check=True)
    version = (result.stdout + result.stderr).strip()
    if not re.search(r'Lua 5\.4\.\d+\b', version):
        raise safe.InstallError('Offline tests require stock Lua 5.4.x')
    return str(candidate), version


def test_lua(lua, mod_root=MOD):
    test = ROOT / 'adapters/vicehook016/test/entrypoint_test.lua'
    result = subprocess.run([lua, str(test), str(mod_root)], cwd=ROOT, capture_output=True, text=True, check=False)
    log = result.stdout + result.stderr
    match = re.search(r'SDK_TESTS passed=(\d+) failed=(\d+)', log)
    if result.returncode or not match or int(match[2]):
        raise safe.InstallError('SDK entrypoint tests failed:\n' + log)
    return {'passed': int(match[1]), 'failed': int(match[2])}, log


def build_package(output):
    payload = {name: safe._read(safe._inside(ROOT, source)) for name, source in SOURCES.items()}
    lock = json.loads(payload['sdk.lock.json'])
    if lock.get('checkedVersion') != '0.16.0' or lock.get('luaApiLevel') != 2 or lock.get('playable') is not False:
        raise safe.InstallError('SDK pin or fail-closed package declaration changed')
    if lock.get('defaultProfileEnabled') is not False or not re.search(rb'\benabled\s*=\s*false\b', payload['profile.lua']):
        raise safe.InstallError('Distributed profile must be disabled pending target integration')
    manifest = payload['manifest.ini'].decode()
    for line in ['id = take-a-leak', 'min_vicehook = 0.16.0', 'min_api = 2']:
        if line not in manifest:
            raise safe.InstallError('Script manifest does not match the checked API')
    output = Path(output).absolute()
    if output.exists():
        raise safe.InstallError('Output already exists; choose a fresh artifact path')
    output.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(output, 'x', compression=zipfile.ZIP_DEFLATED) as archive:
        archive.comment = b'Experimental Lua gameplay. Target profile disabled by default. Not runtime validated.'
        for name, data in sorted(payload.items()):
            archive.writestr(PREFIX + name, data)
    read_package(output)
    return output


def read_package(archive_path):
    payload = {}
    with zipfile.ZipFile(archive_path) as archive:
        expected = {PREFIX + name for name in SOURCES}
        names = archive.namelist()
        if len(names) != len(set(names)) or set(names) != expected:
            raise safe.InstallError('Package contains unexpected or duplicate paths')
        for info in archive.infolist():
            if info.file_size > 1024 * 1024 or ((info.external_attr >> 16) & 0o170000) == 0o120000:
                raise safe.InstallError('Package link or oversized file refused')
            name = info.filename[len(PREFIX):]
            safe._relative(name)
            payload[name] = archive.read(info)
            payload[name].decode('utf-8')
    lock = json.loads(payload['sdk.lock.json'])
    if lock.get('playable') is not False or lock.get('checkedVersion') != '0.16.0':
        raise safe.InstallError('Only the disabled pinned SDK package is supported')
    return payload


def stage(archive, root, *, mock=False, action='install', dry_run=False):
    # Fail before inspecting any selected real folder. No real-runtime deployment is implemented.
    if not mock:
        raise safe.InstallError('Real deployment disabled: only --mock synthetic installation is supported')
    if action not in {'install', 'update', 'uninstall'}:
        raise safe.InstallError('Unknown stage action')
    root = Path(root).absolute()
    if safe._is_link(root) or not root.is_dir():
        raise safe.InstallError('Synthetic root must be an existing unlinked directory')
    root = root.resolve()
    marker = safe._json(safe._inside(root, MARKER))
    if (marker != {'mockOnly': True, 'sdkVersion': '0.16.0', 'luaApi': 2} or
            type(marker.get('mockOnly')) is not bool or type(marker.get('luaApi')) is not int):
        raise safe.InstallError('Synthetic SDK marker does not match')
    scripts = safe._inside(root, 'mods/scripts')
    if not scripts.is_dir():
        raise safe.InstallError('Synthetic mods/scripts directory must already exist')
    target = safe._inside(scripts, 'take-a-leak')
    payload = read_package(archive)
    original = {}
    receipt_path = safe._inside(target, RECEIPT)
    if action == 'install':
        if target.exists():
            raise safe.InstallError('Existing scripts/take-a-leak is never overwritten by install')
    else:
        receipt = safe._json(receipt_path)
        owned_names = set(receipt.get('files', {}))
        if (receipt.get('owner') not in {OWNER, 'take-a-leak.vicehook016.readiness'} or
                receipt.get('schemaVersion') not in {1, 2} or
                owned_names not in [set(SOURCES), LEGACY_SOURCES, PRE_HOSTILITY_SOURCES]):
            raise safe.InstallError('Owned installation receipt mismatch')
        for name, expected in receipt['files'].items():
            data = safe._read(safe._inside(target, name))
            if digest(data) != expected:
                raise safe.InstallError('Edited owned file refused: ' + name)
            original[name] = data
        original[RECEIPT] = safe._read(receipt_path)
        if action == 'update':
            for name in set(payload) - owned_names:
                if safe._inside(target, name).exists():
                    raise safe.InstallError('New package path belongs to an unrelated file: ' + name)
    planned_names = (set(original) - {RECEIPT}) if action == 'uninstall' else set(payload)
    report = {'action': action, 'mockOnly': True, 'playable': False,
              'paths': [str(safe._inside(target, name)) for name in sorted(planned_names)] + [str(receipt_path)],
              'userData': 'preserved', 'dryRun': dry_run}
    if dry_run:
        return report
    receipt = {'owner': OWNER, 'schemaVersion': 2,
               'files': {name: digest(data) for name, data in payload.items()}}
    writes = {**payload, RECEIPT: safe._json_bytes(receipt)}
    if action == 'uninstall':
        writes = original
    changed = []
    if action == 'install':
        target.mkdir(exist_ok=False)
    try:
        for name, data in writes.items():
            path = safe._inside(target, name)
            if action == 'install':
                path.parent.mkdir(parents=True, exist_ok=True)
                with path.open('xb') as handle:
                    changed.append(name)
                    handle.write(data)
            elif action == 'update':
                if name in original:
                    safe._replace_owned(path, data)
                else:
                    path.parent.mkdir(parents=True, exist_ok=True)
                    with path.open('xb') as handle:
                        changed.append(name)
                        handle.write(data)
                    continue
                changed.append(name)
            else:
                path.unlink()
                changed.append(name)
    except Exception:
        for name in reversed(changed):
            path = safe._inside(target, name)
            if action == 'install':
                path.unlink()
            elif action == 'uninstall':
                with path.open('xb') as handle:
                    handle.write(original[name])
            else:
                if name in original:
                    safe._replace_owned(path, original[name])
                else:
                    path.unlink()
        if action == 'install':
            safe._remove_empty_owned_dirs(target, list(writes))
        raise
    if action == 'uninstall':
        safe._remove_empty_owned_dirs(target, list(writes))
    return report


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('command', choices=['test', 'build', 'all', 'install', 'fixture', 'demo'])
    parser.add_argument('--lua')
    parser.add_argument('--output', type=Path)
    parser.add_argument('--archive', type=Path)
    parser.add_argument('--root', type=Path)
    parser.add_argument('--mod-root', type=Path, default=MOD)
    parser.add_argument('--mock', action='store_true')
    parser.add_argument('--dry-run', action='store_true')
    parser.add_argument('--action', choices=['install','update','uninstall'], default='install')
    args = parser.parse_args(argv)
    try:
        if args.command == 'fixture':
            if not args.mock or args.root is None:
                raise safe.InstallError('fixture requires --mock and a fresh --root')
            root = args.root.absolute()
            root.mkdir(parents=True, exist_ok=False)
            (root / 'mods/scripts').mkdir(parents=True)
            (root / MARKER).write_bytes(safe._json_bytes({'mockOnly': True, 'sdkVersion': '0.16.0', 'luaApi': 2}))
            print(json.dumps({'mockOnly': True, 'root': str(root)}))
            return 0
        if args.command == 'install':
            if args.archive is None or args.root is None:
                raise safe.InstallError('--archive and --root are required')
            print(json.dumps(stage(args.archive, args.root, mock=args.mock, action=args.action, dry_run=args.dry_run), indent=2))
            return 0
        lua, version = lua_path(args.lua)
        if args.command == 'demo':
            subprocess.run([lua, str(ROOT / 'adapters/vicehook016/test/entrypoint_test.lua'),
                            str(args.mod_root), '--demo'], cwd=ROOT, check=True)
            return 0
        if args.command == 'all':
            environment = dict(os.environ, TAKE_A_LEAK_LUA=lua, PYTHONDONTWRITEBYTECODE='1')
            subprocess.run([sys.executable, 'tools/validate.py'], cwd=ROOT, env=environment, check=True)
        tests, log = test_lua(lua, args.mod_root)
        print(log, end='')
        report = {'sdk': '0.16.0', 'sdkCommit': 'b0992801087c635fb814ad86db1603e0095e791e',
                  'luaApi': 2, 'interpreter': version, 'sourceEntrypoint': tests,
                  'runtimeValidated': False, 'playable': False, 'gameplayImplemented': True,
                  'defaultProfileEnabled': False}
        if args.command == 'all':
            subprocess.run([sys.executable, str(ROOT / 'tools/vicehook_sdk.py'), 'demo', '--lua', lua,
                            '--mod-root', str(args.mod_root)], cwd=ROOT, check=True)
            report['luaMockDemo'] = 'passed'
        if args.command in {'build','all'}:
            if args.output is None:
                raise safe.InstallError('--output must name a fresh Lua gameplay prototype ZIP')
            archive = build_package(args.output)
            with tempfile.TemporaryDirectory(prefix='take-a-leak-sdk-package-') as folder:
                with zipfile.ZipFile(archive) as package:
                    package.extractall(folder) # Package has already passed exact path validation.
                installed_tests, _ = test_lua(lua, Path(folder) / 'scripts/take-a-leak')
            report['packagedEntrypoint'] = installed_tests
            report['archive'] = str(archive)
            report['sha256'] = digest(archive.read_bytes())
        evidence = ROOT / ('validation/vicehook-test-results.json' if args.command == 'test' else 'validation/vicehook-results.json')
        evidence.write_text(json.dumps(report, indent=2) + '\n')
        print(json.dumps(report, indent=2))
        return 0
    except (safe.InstallError, OSError, ValueError, subprocess.SubprocessError) as error:
        print('Refused: ' + str(error))
        return 2


if __name__ == '__main__':
    raise SystemExit(main())
