#!/usr/bin/env python3
"""Offline installer prototype. No production runtime is allowlisted in this release."""
from __future__ import annotations

import argparse
from dataclasses import dataclass
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import stat
import tempfile
from typing import Any

PACKAGE_ROOT = Path(__file__).resolve().parents[1]
RECEIPT = '.take-a-leak-install.json'
OWNER = 'take-a-leak'
MAX_FILE_SIZE = 1024 * 1024
ALLOWED_PAYLOAD = frozenset({
    'src/execution-authority.mjs', 'NOTICE.md',
    'src/core.mjs', 'src/session-presentation.mjs', 'src/encounter-reactions.mjs', 'src/input-mapper.mjs', 'src/game-api.d.ts',
    'adapters/runtime-adapter-template.mjs', 'LICENSE',
})


class InstallError(Exception):
    """Unsupported runtime, unsafe path, ownership conflict, or changed plan."""


def _digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def _is_link(path: Path) -> bool:
    if path.is_symlink() or bool(getattr(path, 'is_junction', lambda: False)()):
        return True
    try:
        attributes = getattr(path.lstat(), 'st_file_attributes', 0)
    except FileNotFoundError:
        return False
    # Detect Windows reparse points even on Python versions without Path.is_junction.
    return bool(attributes & getattr(stat, 'FILE_ATTRIBUTE_REPARSE_POINT', 0x400))


def _relative(name: str) -> PurePosixPath:
    if (not isinstance(name, str) or not name or '\\' in name or ':' in name or
            any(ord(char) < 32 or char in '<>"|?*' for char in name)):
        raise InstallError('Unsafe relative path')
    value = PurePosixPath(name)
    if not value.parts or value.is_absolute() or str(value) != name or any(part in {'.', '..'} for part in value.parts):
        raise InstallError('Unsafe relative path')
    reserved = {'CON', 'PRN', 'AUX', 'NUL'} | {f'{p}{n}' for p in ('COM', 'LPT') for n in range(1, 10)}
    for part in value.parts:
        if part.endswith((' ', '.')) or part.split('.')[0].upper() in reserved:
            raise InstallError('Unsafe cross-platform path')
    return value


def _inside(base: Path, name: str) -> Path:
    value = _relative(name)
    current = base
    if _is_link(current):
        raise InstallError(f'Symlinks/junctions are not accepted: {current}')
    for part in value.parts:
        current = current / part
        if _is_link(current):
            raise InstallError(f'Symlinks/junctions are not accepted: {current}')
    return current


def _read(path: Path) -> bytes:
    if _is_link(path) or not path.is_file() or path.stat().st_nlink != 1:
        raise InstallError(f'Expected a regular file with one link: {path}')
    if path.stat().st_size > MAX_FILE_SIZE:
        raise InstallError(f'File exceeds prototype size limit: {path}')
    return path.read_bytes()


def _json(path: Path) -> dict[str, Any]:
    try:
        result = json.loads(_read(path))
    except (ValueError, OSError) as error:
        raise InstallError(f'Cannot read JSON: {path}') from error
    if not isinstance(result, dict):
        raise InstallError(f'Expected JSON object: {path}')
    return result


def _json_bytes(value: dict[str, Any]) -> bytes:
    return (json.dumps(value, indent=2, sort_keys=True) + '\n').encode('utf-8')


def load_manifests(package_root: Path = PACKAGE_ROOT, *, mock: bool = False) -> list[dict[str, Any]]:
    adapters = package_root / 'adapters'
    if mock:
        manifests = [_json(_inside(adapters, 'mock-runtime.manifest.json'))]
    else:
        registry = _json(_inside(adapters, 'verified-runtime-manifests.json'))
        if registry.get('schemaVersion') != 1 or not isinstance(registry.get('adapters'), list):
            raise InstallError('Invalid verified adapter registry')
        if not registry['adapters']:
            raise InstallError('Unsupported runtime: no verified production adapter is available. --mock is for temporary mock folders only.')
        manifests = []
        for entry in registry['adapters']:
            if not isinstance(entry, dict) or not isinstance(entry.get('manifest'), str):
                raise InstallError('Invalid registry entry')
            path = _inside(adapters, entry['manifest'])
            data = _read(path)
            # Integrity check on a locally reviewed manifest, not proof of vendor endorsement.
            if _digest(data) != entry.get('sha256'):
                raise InstallError('Reviewed adapter manifest checksum mismatch')
            manifests.append(_json(path))
    for manifest in manifests:
        status = manifest.get('verification', {}).get('status')
        if manifest.get('schemaVersion') != 1 or status != ('mock-only' if mock else 'verified'):
            raise InstallError('Adapter manifest has not passed the required review mode')
        if not isinstance(manifest.get('id'), str) or not manifest['id']:
            raise InstallError('Missing adapter identifier')
        if not mock:
            evidence = manifest.get('verification', {}).get('documentationUrl', '')
            if not evidence.startswith('https://'):
                raise InstallError('Verified adapter requires public documentation evidence')
        marker = manifest.get('marker', {})
        _relative(marker.get('path'))
        if not isinstance(marker.get('expected'), dict) or marker['expected'].get('offline') is not True:
            raise InstallError('Adapter requires a positive offline capability marker')
        _relative(manifest.get('modsDirectory'))
        install_name = _relative(manifest.get('installDirectory'))
        if str(install_name) != OWNER:
            raise InstallError('Installer owns only the take-a-leak subdirectory')
        payload = manifest.get('payload')
        if not isinstance(payload, list) or len(payload) != len(set(payload)) or set(payload) != ALLOWED_PAYLOAD:
            raise InstallError('Manifest payload is outside this prototype release')
    return manifests


def _runtime(root: Path, manifest: dict[str, Any]) -> tuple[Path, Path, Path]:
    root = Path(root).absolute()
    if _is_link(root) or not root.is_dir():
        raise InstallError(f'Runtime directory is missing or linked: {root}')
    root = root.resolve(strict=True)
    actual = _json(_inside(root, manifest['marker']['path']))
    for key, expected in manifest['marker']['expected'].items():
        # bool is a subclass of int in Python: require exact type as well as value.
        if type(actual.get(key)) is not type(expected) or actual[key] != expected:
            raise InstallError(f'Runtime marker does not match reviewed adapter {manifest["id"]}')
    mods = _inside(root, manifest['modsDirectory'])
    if not mods.is_dir():
        raise InstallError(f'Reviewed mods directory must already exist: {mods}')
    destination = _inside(mods, manifest['installDirectory'])
    return root, mods, destination


@dataclass
class Plan:
    action: str
    package_root: Path
    runtime_root: Path
    destination: Path
    manifest: dict[str, Any]
    mock: bool
    payload: dict[str, bytes]
    old_receipt: dict[str, Any] | None
    new_receipt: dict[str, Any]

    def public(self) -> dict[str, Any]:
        remove = self.action == 'uninstall'
        operations = [{'action': 'remove' if remove else ('create' if self.action == 'install' else 'replace-owned'),
                       'path': str(_inside(self.destination, name)), 'sha256': _digest(data)}
                      for name, data in sorted(self.payload.items())]
        operations.append({'action': 'remove-receipt' if remove else 'write-receipt',
                           'path': str(self.destination / RECEIPT)})
        return {'action': self.action, 'mockOnly': self.mock, 'adapter': self.manifest['id'],
                'runtimeDirectory': str(self.runtime_root), 'installDirectory': str(self.destination),
                'operations': operations, 'unrelatedFiles': 'preserved'}


def build_plan(action: str, runtime_dir: Path, *, install_dir: Path | None = None,
               mock: bool = False, adapter_id: str | None = None,
               package_root: Path = PACKAGE_ROOT) -> Plan:
    if action not in {'install', 'update', 'uninstall'}:
        raise InstallError('Unknown installation action')
    manifests = load_manifests(package_root, mock=mock)
    if adapter_id is not None:
        manifests = [m for m in manifests if m['id'] == adapter_id]
    if len(manifests) != 1:
        raise InstallError('Choose exactly one reviewed adapter with --adapter')
    manifest = manifests[0]
    root, _, destination = _runtime(runtime_dir, manifest)
    if install_dir is not None:
        supplied = Path(install_dir).absolute()
        if _is_link(supplied) or supplied.resolve() != destination.resolve():
            raise InstallError('Explicit install directory must equal the reviewed mods/take-a-leak path')
    payload = {name: _read(_inside(package_root, name)) for name in manifest['payload']}
    version = _json(_inside(package_root, 'package.json')).get('version')
    old_receipt = None
    if action == 'install':
        if destination.exists():
            raise InstallError('Destination already exists; install never overwrites an existing mod')
    else:
        if not destination.is_dir():
            raise InstallError('No owned installation found')
        old_receipt = _json(_inside(destination, RECEIPT))
        if old_receipt.get('owner') != OWNER or old_receipt.get('schemaVersion') != 1 or old_receipt.get('adapter') != manifest['id']:
            raise InstallError('Installation ownership receipt does not match')
        owned = old_receipt.get('files')
        if not isinstance(owned, dict) or set(owned) != set(payload):
            raise InstallError('Installation receipt contains unexpected owned paths')
        old_payload = {}
        for name, digest in owned.items():
            data = _read(_inside(destination, name))
            if _digest(data) != digest:
                raise InstallError(f'Owned file was changed; preserve it and resolve manually: {name}')
            old_payload[name] = data
        if action == 'uninstall':
            payload = old_payload
    new_receipt = {'schemaVersion': 1, 'owner': OWNER, 'version': version, 'adapter': manifest['id'],
                   'files': {name: _digest(data) for name, data in payload.items()}}
    return Plan(action, package_root, root, destination, manifest, mock, payload, old_receipt, new_receipt)


def discover(candidate_roots: list[Path], *, mock: bool = False,
             package_root: Path = PACKAGE_ROOT) -> list[dict[str, str]]:
    manifests = load_manifests(package_root, mock=mock)
    if not candidate_roots or len(candidate_roots) > 32:
        raise InstallError('Select 1..32 candidate roots; no whole-machine scan is performed')
    found = {}
    for selected in candidate_roots:
        selected = Path(selected).absolute()
        if _is_link(selected) or not selected.is_dir():
            continue
        children = sorted((p for p in selected.iterdir() if p.is_dir() and not _is_link(p)), key=str)
        if len(children) > 256:
            raise InstallError('Selected root is too broad; choose a narrower candidate directory')
        for candidate in [selected, *children]:
            for manifest in manifests:
                try:
                    root, _, destination = _runtime(candidate, manifest)
                    found[(str(root), manifest['id'])] = {
                        'runtimeDirectory': str(root), 'installDirectory': str(destination), 'adapter': manifest['id'],
                    }
                except (InstallError, OSError):
                    continue
    return list(found.values())


def _replace_owned(path: Path, data: bytes) -> None:
    if _is_link(path):
        raise InstallError(f'Linked target refused: {path}')
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(prefix='.take-a-leak-', dir=path.parent, delete=False) as handle:
            temporary = Path(handle.name)
            handle.write(data)
        os.replace(temporary, path)
    finally:
        if temporary is not None and temporary.exists():
            temporary.unlink()


def _remove_empty_owned_dirs(destination: Path, names: list[str]) -> None:
    directories = {destination}
    for name in names:
        current = (destination / name).parent
        while current != destination:
            directories.add(current)
            current = current.parent
    for directory in sorted(directories, key=lambda p: len(p.parts), reverse=True):
        try:
            directory.rmdir() # Never recursively delete a directory containing foreign files.
        except OSError:
            pass


def apply_plan(plan: Plan) -> None:
    # Recheck the runtime, ownership, source payload and file digests immediately before writing.
    fresh = build_plan(plan.action, plan.runtime_root, mock=plan.mock,
                       adapter_id=plan.manifest['id'], package_root=plan.package_root)
    if fresh.public() != plan.public() or fresh.old_receipt != plan.old_receipt or fresh.new_receipt != plan.new_receipt:
        raise InstallError('Plan changed; run a new dry-run before applying')
    target = plan.destination
    receipt_path = target / RECEIPT
    if plan.action == 'install':
        created = []
        target.mkdir(exist_ok=False)
        try:
            for name, data in [*plan.payload.items(), (RECEIPT, _json_bytes(plan.new_receipt))]:
                path = _inside(target, name)
                path.parent.mkdir(parents=True, exist_ok=True)
                with path.open('xb') as handle:
                    created.append(path)
                    handle.write(data)
        except Exception:
            for path in reversed(created):
                if path.is_file() and not _is_link(path):
                    path.unlink()
            _remove_empty_owned_dirs(target, [*plan.payload, RECEIPT])
            raise
        return

    originals = {name: _read(_inside(target, name)) for name in plan.payload}
    originals[RECEIPT] = _read(receipt_path)
    changed = []
    try:
        for name, data in plan.payload.items():
            path = _inside(target, name)
            if plan.action == 'update':
                _replace_owned(path, data)
            else:
                path.unlink()
            changed.append(name)
        if plan.action == 'update':
            _replace_owned(receipt_path, _json_bytes(plan.new_receipt))
        else:
            receipt_path.unlink()
        changed.append(RECEIPT)
    except Exception:
        for name in reversed(changed):
            path = _inside(target, name)
            if plan.action == 'uninstall':
                with path.open('xb') as handle:
                    handle.write(originals[name])
            else:
                _replace_owned(path, originals[name])
        raise
    if plan.action == 'uninstall':
        _remove_empty_owned_dirs(target, [*plan.payload, RECEIPT])


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['discover', 'plan', 'install', 'update', 'uninstall'])
    parser.add_argument('--runtime-dir', type=Path)
    parser.add_argument('--install-dir', type=Path)
    parser.add_argument('--candidate-root', type=Path, action='append', default=[])
    parser.add_argument('--adapter')
    parser.add_argument('--mock', action='store_true', help='Allow only the bundled mock manifest and matching temporary mock markers')
    parser.add_argument('--dry-run', action='store_true', help='Print exact planned paths; make no changes')
    args = parser.parse_args(argv)
    try:
        if args.action == 'discover':
            print(json.dumps(discover(args.candidate_root, mock=args.mock), indent=2))
            return 0
        if args.runtime_dir is None:
            raise InstallError('--runtime-dir is required; discovery never silently chooses an installation')
        plan = build_plan('install' if args.action == 'plan' else args.action, args.runtime_dir,
                          install_dir=args.install_dir, mock=args.mock, adapter_id=args.adapter)
        print(json.dumps(plan.public(), indent=2), flush=True)
        if args.dry_run or args.action == 'plan':
            print('Dry run: no files changed.')
        else:
            apply_plan(plan)
            print('Completed: only the listed owned paths changed.')
        return 0
    except (InstallError, OSError, ValueError, TypeError) as error:
        print(f'Refused: {error}')
        return 2


if __name__ == '__main__':
    raise SystemExit(main())
