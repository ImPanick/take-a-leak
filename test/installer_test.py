import contextlib
import io
import json
from pathlib import Path
import shutil
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

from tools import installer


class InstallerTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix='take-a-leak-test-')
        self.base = Path(self.temporary.name)
        self.runtime = self.make_runtime(self.base / 'Mock Runtime With Spaces')
        self.destination = self.runtime / 'mods' / 'take-a-leak'
        self.foreign = self.runtime / 'mods' / 'another-mod' / 'keep.txt'
        self.foreign.parent.mkdir()
        self.foreign.write_bytes(b'not ours')

    def tearDown(self):
        self.temporary.cleanup()

    def make_runtime(self, path):
        (path / 'mods').mkdir(parents=True)
        (path / '.take-a-leak-mock-runtime.json').write_text(json.dumps({
            'runtimeId': 'take-a-leak.mock.v1', 'offline': True, 'mockOnly': True,
        }), encoding='utf-8')
        return path

    def plan(self, action='install', **kwargs):
        return installer.build_plan(action, self.runtime, mock=True, **kwargs)

    def install(self):
        installer.apply_plan(self.plan())

    def snapshot(self):
        return {str(path.relative_to(self.runtime)): path.read_bytes()
                for path in self.runtime.rglob('*') if path.is_file() and not path.is_symlink()}

    def changed_package(self):
        package = self.base / 'updated-source'
        names = [*installer.ALLOWED_PAYLOAD, 'package.json',
                 'adapters/mock-runtime.manifest.json', 'adapters/verified-runtime-manifests.json']
        for name in names:
            target = package / name
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(installer.PACKAGE_ROOT / name, target)
        core = package / 'src/core.mjs'
        core.write_bytes(core.read_bytes() + b'\n// Test-only update fixture.\n')
        metadata = json.loads((package / 'package.json').read_text())
        metadata['version'] = '0.2.0-test'
        (package / 'package.json').write_text(json.dumps(metadata))
        return package

    def test_no_production_runtime_is_accepted_even_with_a_mock_marker(self):
        before = self.snapshot()
        with self.assertRaisesRegex(installer.InstallError, 'no verified production adapter'):
            installer.build_plan('install', self.runtime)
        self.assertEqual(self.snapshot(), before)

    def test_plan_lists_exact_owned_paths_and_does_not_write(self):
        before = self.snapshot()
        plan = self.plan()
        report = plan.public()
        self.assertTrue(report['mockOnly'])
        self.assertEqual(report['installDirectory'], str(self.destination))
        self.assertEqual(len(report['operations']), len(installer.ALLOWED_PAYLOAD) + 1)
        self.assertTrue(all(Path(op['path']).is_relative_to(self.destination) for op in report['operations']))
        self.assertEqual(self.snapshot(), before)
        self.assertFalse(self.destination.exists())

    def test_cli_dry_run_and_explicit_directory_handle_spaces(self):
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            result = installer.main(['install', '--mock', '--runtime-dir', str(self.runtime),
                                     '--install-dir', str(self.destination), '--dry-run'])
        self.assertEqual(result, 0)
        self.assertIn('Dry run: no files changed', output.getvalue())
        self.assertIn(str(self.destination), output.getvalue())
        self.assertFalse(self.destination.exists())

    def test_discovery_is_scoped_to_selected_roots_and_their_direct_children(self):
        selected = self.base / 'Selected'
        visible = self.make_runtime(selected / 'Visible')
        self.make_runtime(selected / 'nested-parent' / 'too-deep')
        found = installer.discover([selected], mock=True)
        self.assertEqual([row['runtimeDirectory'] for row in found], [str(visible)])
        self.assertNotIn(str(self.runtime), json.dumps(found))
        self.assertFalse((visible / 'mods/take-a-leak').exists())

    def test_discovery_deduplicates_explicit_candidates(self):
        found = installer.discover([self.base, self.runtime], mock=True)
        self.assertEqual(len(found), 1)

    def test_discovery_requires_user_selected_paths(self):
        with self.assertRaises(installer.InstallError):
            installer.discover([], mock=True)

    def test_absent_marker_and_unknown_adapter_are_refused(self):
        (self.runtime / '.take-a-leak-mock-runtime.json').unlink()
        with self.assertRaises(installer.InstallError):
            self.plan()
        with self.assertRaises(installer.InstallError):
            self.plan(adapter_id='unreviewed-runtime')
        self.assertFalse(self.destination.exists())

    def test_marker_requires_exact_id_and_explicit_offline_mock_booleans(self):
        path = self.runtime / '.take-a-leak-mock-runtime.json'
        for changes in [{'offline': False}, {'offline': 1}, {'mockOnly': False}, {'runtimeId': 'other'}]:
            with self.subTest(changes=changes):
                data = {'runtimeId': 'take-a-leak.mock.v1', 'offline': True, 'mockOnly': True, **changes}
                path.write_text(json.dumps(data))
                with self.assertRaises(installer.InstallError):
                    self.plan()

    def test_missing_reviewed_mods_directory_is_not_created(self):
        shutil.rmtree(self.runtime / 'mods')
        with self.assertRaises(installer.InstallError):
            self.plan()
        self.assertFalse((self.runtime / 'mods').exists())

    def test_explicit_directory_cannot_escape_the_reviewed_mods_path(self):
        outside = self.base / 'Do Not Touch'
        with self.assertRaises(installer.InstallError):
            self.plan(install_dir=outside)
        self.assertFalse(outside.exists())

    def test_existing_unrelated_destination_is_never_overwritten(self):
        self.destination.mkdir()
        foreign = self.destination / 'foreign.txt'
        foreign.write_bytes(b'preserve')
        before = self.snapshot()
        with self.assertRaises(installer.InstallError):
            self.plan()
        self.assertEqual(self.snapshot(), before)

    def test_install_copies_only_whitelisted_original_source_and_receipt(self):
        self.install()
        receipt = json.loads((self.destination / installer.RECEIPT).read_text())
        self.assertEqual(receipt['owner'], 'take-a-leak')
        self.assertEqual(set(receipt['files']), installer.ALLOWED_PAYLOAD)
        for name in installer.ALLOWED_PAYLOAD:
            self.assertEqual((self.destination / name).read_bytes(), (installer.PACKAGE_ROOT / name).read_bytes())
        self.assertEqual(self.foreign.read_bytes(), b'not ours')

    def test_repeat_install_cannot_overwrite_an_owned_installation(self):
        self.install()
        before = self.snapshot()
        with self.assertRaises(installer.InstallError):
            self.plan()
        self.assertEqual(self.snapshot(), before)

    def test_update_changes_owned_source_and_preserves_foreign_files(self):
        self.install()
        extra = self.destination / 'src' / 'foreign-note.txt'
        extra.write_bytes(b'keep me')
        package = self.changed_package()
        installer.apply_plan(self.plan('update', package_root=package))
        self.assertEqual((self.destination / 'src/core.mjs').read_bytes(), (package / 'src/core.mjs').read_bytes())
        self.assertEqual(extra.read_bytes(), b'keep me')
        self.assertEqual(self.foreign.read_bytes(), b'not ours')
        receipt = json.loads((self.destination / installer.RECEIPT).read_text())
        self.assertEqual(receipt['version'], '0.2.0-test')

    def test_uninstall_removes_only_owned_files_and_keeps_foreign_files(self):
        self.install()
        extra = self.destination / 'src' / 'user-note.txt'
        extra.write_bytes(b'keep me')
        installer.apply_plan(self.plan('uninstall'))
        self.assertEqual(extra.read_bytes(), b'keep me')
        self.assertFalse((self.destination / installer.RECEIPT).exists())
        self.assertEqual(self.foreign.read_bytes(), b'not ours')
        self.assertFalse((self.destination / 'src/core.mjs').exists())

    def test_clean_uninstall_removes_empty_owned_directories(self):
        self.install()
        installer.apply_plan(self.plan('uninstall'))
        self.assertFalse(self.destination.exists())
        self.assertTrue(self.foreign.exists())

    def test_modified_owned_files_block_update_and_uninstall_without_changes(self):
        self.install()
        (self.destination / 'src/core.mjs').write_bytes(b'user edited this file')
        before = self.snapshot()
        for action in ['update', 'uninstall']:
            with self.subTest(action=action), self.assertRaises(installer.InstallError):
                self.plan(action)
            self.assertEqual(self.snapshot(), before)

    def test_missing_or_foreign_ownership_receipt_is_refused(self):
        self.install()
        receipt = self.destination / installer.RECEIPT
        receipt.unlink()
        with self.assertRaises(installer.InstallError):
            self.plan('uninstall')
        receipt.write_text(json.dumps({'owner': 'another-mod', 'schemaVersion': 1}))
        with self.assertRaises(installer.InstallError):
            self.plan('update')

    def test_receipt_cannot_authorize_deleting_an_outside_file(self):
        self.install()
        victim = self.base / 'victim.txt'
        victim.write_bytes(b'untouched')
        receipt_path = self.destination / installer.RECEIPT
        receipt = json.loads(receipt_path.read_text())
        receipt['files']['../../victim.txt'] = installer._digest(victim.read_bytes())
        receipt_path.write_text(json.dumps(receipt))
        with self.assertRaises(installer.InstallError):
            self.plan('uninstall')
        self.assertEqual(victim.read_bytes(), b'untouched')

    def test_cross_platform_relative_path_validation(self):
        for value in ['../outside', '/absolute', 'C:\\outside', 'a\\b', 'a//b', '.', 'a/../b',
                      'a:b', 'CON', 'aux.txt', 'path/NUL', 'trailing.', 'trailing ', 'a?b', 'a\x00b', '', None]:
            with self.subTest(value=value), self.assertRaises(installer.InstallError):
                installer._relative(value)
        self.assertEqual(str(installer._relative('safe/subdir/file.mjs')), 'safe/subdir/file.mjs')

    def test_windows_reparse_points_are_refused_without_a_junction_helper(self):
        fake_path = SimpleNamespace(is_symlink=lambda: False,
                                    lstat=lambda: SimpleNamespace(st_file_attributes=0x400))
        self.assertTrue(installer._is_link(fake_path))

    def make_symlink(self, source, target, directory=False):
        try:
            target.symlink_to(source, target_is_directory=directory)
        except (OSError, NotImplementedError):
            self.skipTest('Symlinks not available in this environment')

    def test_linked_mods_directory_is_refused(self):
        mods = self.runtime / 'mods'
        shutil.rmtree(mods)
        outside = self.base / 'outside'
        outside.mkdir()
        self.make_symlink(outside, mods, True)
        with self.assertRaises(installer.InstallError):
            self.plan()
        self.assertEqual(list(outside.iterdir()), [])

    def test_linked_destination_is_refused(self):
        outside = self.base / 'outside'
        outside.mkdir()
        self.make_symlink(outside, self.destination, True)
        with self.assertRaises(installer.InstallError):
            self.plan()
        self.assertEqual(list(outside.iterdir()), [])

    def test_linked_owned_file_cannot_touch_an_outside_target(self):
        self.install()
        owned = self.destination / 'src/core.mjs'
        owned.unlink()
        outside = self.base / 'outside.txt'
        outside.write_bytes(b'outside content')
        self.make_symlink(outside, owned)
        for action in ['update', 'uninstall']:
            with self.subTest(action=action), self.assertRaises(installer.InstallError):
                self.plan(action)
        self.assertEqual(outside.read_bytes(), b'outside content')

    def test_hardlinked_owned_file_is_refused(self):
        self.install()
        owned = self.destination / 'src/core.mjs'
        alias = self.base / 'hardlink.mjs'
        try:
            alias.hardlink_to(owned)
        except (OSError, NotImplementedError):
            self.skipTest('Hardlinks unavailable')
        with self.assertRaises(installer.InstallError):
            self.plan('update')
        self.assertEqual(alias.read_bytes(), owned.read_bytes())

    def test_new_destination_after_plan_is_not_overwritten(self):
        plan = self.plan()
        self.destination.mkdir()
        foreign = self.destination / 'foreign.txt'
        foreign.write_bytes(b'preserve')
        with self.assertRaises(installer.InstallError):
            installer.apply_plan(plan)
        self.assertEqual(foreign.read_bytes(), b'preserve')

    def test_changed_owned_file_after_plan_is_not_overwritten(self):
        self.install()
        plan = self.plan('update')
        owned = self.destination / 'src/core.mjs'
        owned.write_bytes(b'new user edit')
        with self.assertRaises(installer.InstallError):
            installer.apply_plan(plan)
        self.assertEqual(owned.read_bytes(), b'new user edit')

    def test_failed_update_restores_earlier_owned_changes(self):
        self.install()
        before = self.snapshot()
        plan = self.plan('update', package_root=self.changed_package())
        original = installer._replace_owned
        count = 0

        def fail_once(path, data):
            nonlocal count
            count += 1
            if count == 2:
                raise OSError('injected write failure')
            original(path, data)

        with patch.object(installer, '_replace_owned', side_effect=fail_once):
            with self.assertRaises(OSError):
                installer.apply_plan(plan)
        self.assertEqual(self.snapshot(), before)

    def test_failed_uninstall_restores_earlier_owned_removals(self):
        self.install()
        before = self.snapshot()
        original = Path.unlink
        failed = False

        def fail_once(path, *args, **kwargs):
            nonlocal failed
            if path.name == 'game-api.d.ts' and not failed:
                failed = True
                raise OSError('injected delete failure')
            return original(path, *args, **kwargs)

        with patch.object(Path, 'unlink', fail_once):
            with self.assertRaises(OSError):
                installer.apply_plan(self.plan('uninstall'))
        self.assertEqual(self.snapshot(), before)

    def test_tampered_reviewed_manifest_checksum_is_refused(self):
        package = self.changed_package()
        registry = package / 'adapters/verified-runtime-manifests.json'
        registry.write_text(json.dumps({'schemaVersion': 1, 'adapters': [
            {'manifest': 'mock-runtime.manifest.json', 'sha256': '0' * 64},
        ]}))
        with self.assertRaisesRegex(installer.InstallError, 'checksum mismatch'):
            installer.load_manifests(package)

    def test_user_chosen_manifest_path_is_not_a_supported_cli_escape(self):
        with contextlib.redirect_stdout(io.StringIO()):
            result = installer.main(['install', '--runtime-dir', str(self.runtime), '--adapter', 'unreviewed'])
        self.assertEqual(result, 2)
        self.assertFalse(self.destination.exists())

    def test_malformed_or_oversized_markers_are_refused(self):
        marker = self.runtime / '.take-a-leak-mock-runtime.json'
        for data in [b'{bad json', b'x' * (installer.MAX_FILE_SIZE + 1), b'[]']:
            with self.subTest(size=len(data)):
                marker.write_bytes(data)
                with self.assertRaises(installer.InstallError):
                    self.plan()


if __name__ == '__main__':
    unittest.main()
