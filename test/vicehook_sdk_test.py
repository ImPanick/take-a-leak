import contextlib
import io
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
import zipfile

from tools import vicehook_sdk as sdk
from tools import installer as safe


class ViceHookSyntheticInstallTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='take-a-leak-sdk-test-')
        self.base = Path(self.temp.name)
        self.root = self.base / 'Synthetic SDK With Spaces'
        self.root.mkdir()
        (self.root / 'mods/scripts').mkdir(parents=True)
        (self.root / sdk.MARKER).write_text(json.dumps({'mockOnly': True, 'sdkVersion': '0.16.0', 'luaApi': 2}))
        self.archive = sdk.build_package(self.base / 'readiness.zip')
        self.target = self.root / 'mods/scripts/take-a-leak'

    def tearDown(self):
        self.temp.cleanup()

    def install(self):
        return sdk.stage(self.archive, self.root, mock=True)

    def snapshot(self):
        return {str(p.relative_to(self.root)): p.read_bytes() for p in self.root.rglob('*')
                if p.is_file() and not p.is_symlink()}

    def test_archive_has_the_documented_entrypoint_and_no_binaries(self):
        payload = sdk.read_package(self.archive)
        self.assertEqual(set(payload), sdk.PACKAGE_FILES)
        self.assertIn('min_api = 2', payload['manifest.ini'].decode())
        self.assertIn('min_vicehook = 0.16.0', payload['manifest.ini'].decode())
        self.assertFalse(json.loads(payload['sdk.lock.json'])['playable'])
        self.assertFalse(any(name.endswith(('.dll','.asi','.exe','.luac')) for name in payload))

    def test_real_deployment_is_refused_before_any_root_read(self):
        with patch.object(safe, '_json', side_effect=AssertionError('must not read a real root')):
            with self.assertRaisesRegex(safe.InstallError, 'Real deployment disabled'):
                sdk.stage(self.archive, self.base / 'not-a-real-game')

    def test_dry_run_prints_only_owned_paths_and_does_not_mutate(self):
        before = self.snapshot()
        report = sdk.stage(self.archive, self.root, mock=True, dry_run=True)
        self.assertEqual(self.snapshot(), before)
        self.assertTrue(all(Path(p).is_relative_to(self.target) for p in report['paths']))
        self.assertFalse(self.target.exists())

    def test_install_update_uninstall_preserve_user_data_and_other_mods(self):
        other = self.root / 'mods/scripts/other-mod'
        other.mkdir(); (other / 'main.lua').write_text('-- unrelated')
        self.install()
        self.assertTrue((self.target / 'main.lua').is_file())
        (self.target / 'store.json').write_text('{"userData":true}')
        sdk.stage(self.archive, self.root, mock=True, action='update')
        sdk.stage(self.archive, self.root, mock=True, action='uninstall')
        self.assertEqual((self.target / 'store.json').read_text(), '{"userData":true}')
        self.assertEqual((other / 'main.lua').read_text(), '-- unrelated')
        self.assertFalse((self.target / 'main.lua').exists())

    def test_existing_unrelated_mod_folder_is_never_overwritten(self):
        self.target.mkdir(); (self.target / 'main.lua').write_text('-- other owner')
        before = self.snapshot()
        with self.assertRaises(safe.InstallError): self.install()
        self.assertEqual(self.snapshot(), before)

    def test_edited_owned_file_blocks_update_and_uninstall(self):
        self.install(); (self.target / 'main.lua').write_text('-- user edit')
        before = self.snapshot()
        for action in ['update','uninstall']:
            with self.subTest(action=action), self.assertRaises(safe.InstallError):
                sdk.stage(self.archive, self.root, mock=True, action=action)
        self.assertEqual(self.snapshot(), before)

    def test_synthetic_marker_requires_exact_version_and_api_types(self):
        for changes in [{'mockOnly':1},{'sdkVersion':'0.16.1'},{'luaApi':2.0},{'extra':True}]:
            marker = {'mockOnly':True,'sdkVersion':'0.16.0','luaApi':2,**changes}
            (self.root / sdk.MARKER).write_text(json.dumps(marker))
            with self.subTest(changes=changes), self.assertRaises(safe.InstallError): self.install()

    def test_marker_cannot_authorize_links_outside_the_root(self):
        scripts = self.root / 'mods/scripts'
        scripts.rmdir()
        outside = self.base / 'outside'; outside.mkdir()
        try: scripts.symlink_to(outside, target_is_directory=True)
        except (OSError, NotImplementedError): self.skipTest('links unavailable')
        with self.assertRaises(safe.InstallError): self.install()
        self.assertEqual(list(outside.iterdir()), [])

    def test_archive_traversal_or_extra_file_is_rejected(self):
        with zipfile.ZipFile(self.archive, 'a') as package: package.writestr('../outside.txt','bad')
        with self.assertRaises(safe.InstallError): self.install()
        self.assertFalse(self.target.exists())

    def test_receipt_cannot_authorize_deleting_foreign_paths(self):
        self.install()
        receipt_path = self.target / sdk.RECEIPT
        receipt = json.loads(receipt_path.read_text())
        receipt['files']['../../unrelated'] = '0'*64
        receipt_path.write_text(json.dumps(receipt))
        with self.assertRaises(safe.InstallError): sdk.stage(self.archive,self.root,mock=True,action='uninstall')

    def test_cli_entrypoint_accepts_space_paths_and_prints_plan(self):
        command=[sys.executable,str(sdk.ROOT/'tools/vicehook_sdk.py'),'install','--archive',str(self.archive),
                 '--root',str(self.root),'--mock','--dry-run']
        result=subprocess.run(command,capture_output=True,text=True,check=True)
        self.assertTrue(json.loads(result.stdout)['mockOnly'])
        self.assertFalse(self.target.exists())

    def test_fixture_cli_refuses_an_existing_selected_folder(self):
        before = self.snapshot()
        with contextlib.redirect_stdout(io.StringIO()):
            code=sdk.main(['fixture','--root',str(self.root),'--mock'])
        self.assertEqual(code,2); self.assertEqual(self.snapshot(),before)

    def test_basic_update_failure_rolls_back_owned_changes(self):
        self.install(); before=self.snapshot()
        real=safe._replace_owned; count=0
        def fail_once(path,data):
            nonlocal count
            count+=1
            if count==2: raise OSError('injected failure')
            real(path,data)
        with patch.object(safe,'_replace_owned',side_effect=fail_once):
            with self.assertRaises(OSError): sdk.stage(self.archive,self.root,mock=True,action='update')
        self.assertEqual(self.snapshot(),before)

    def test_documented_fixture_install_uninstall_cli_sequence(self):
        fresh=self.base/'Fresh CLI Sandbox'
        entry=str(sdk.ROOT/'tools/vicehook_sdk.py')
        def command(*arguments):
            return subprocess.run([sys.executable,entry,*map(str,arguments)],capture_output=True,text=True,check=True)
        command('fixture','--root',fresh,'--mock')
        command('install','--archive',self.archive,'--root',fresh,'--mock')
        folder=fresh/'mods/scripts/take-a-leak'
        self.assertTrue((folder/'main.lua').is_file())
        (folder/'store.json').write_text('{"preserve":true}')
        command('install','--archive',self.archive,'--root',fresh,'--mock','--action','uninstall')
        self.assertEqual((folder/'store.json').read_text(),'{"preserve":true}')
        self.assertFalse((folder/'main.lua').exists())

    def legacy_install(self):
        payload = sdk.read_package(self.archive)
        self.target.mkdir()
        hashes = {}
        for name in sdk.LEGACY_SOURCES:
            path = self.target/name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(payload[name])
            hashes[name] = sdk.digest(payload[name])
        (self.target/sdk.RECEIPT).write_text(json.dumps({
            'owner':'take-a-leak.vicehook016.readiness','schemaVersion':1,'files':hashes}))

    def test_legacy_owned_package_upgrades_without_losing_user_data(self):
        self.legacy_install()
        (self.target/'store.json').write_text('user data')
        sdk.stage(self.archive,self.root,mock=True,action='update')
        self.assertTrue((self.target/'tal/gameplay.lua').is_file())
        self.assertEqual((self.target/'store.json').read_text(),'user data')
        self.assertEqual(json.loads((self.target/sdk.RECEIPT).read_text())['schemaVersion'],2)

    def test_legacy_upgrade_cannot_overwrite_a_new_foreign_profile_path(self):
        self.legacy_install()
        (self.target/'profile.lua').write_text('-- unrelated user work')
        before=self.snapshot()
        with self.assertRaisesRegex(safe.InstallError,'unrelated file'):
            sdk.stage(self.archive,self.root,mock=True,action='update')
        self.assertEqual(self.snapshot(),before)

    def test_legacy_upgrade_failure_rolls_back_added_modules(self):
        self.legacy_install(); before=self.snapshot()
        real=safe._replace_owned; failed=False
        def fail_once(path,data):
            nonlocal failed
            if path.name=='sdk.lock.json' and not failed:
                failed=True
                raise OSError('injected migration failure')
            return real(path,data)
        with patch.object(safe,'_replace_owned',side_effect=fail_once):
            with self.assertRaises(OSError): sdk.stage(self.archive,self.root,mock=True,action='update')
        self.assertEqual(self.snapshot(),before)

    def test_legacy_uninstall_preserves_unowned_new_paths(self):
        self.legacy_install()
        (self.target/'profile.lua').write_text('-- user profile')
        sdk.stage(self.archive,self.root,mock=True,action='uninstall')
        self.assertEqual((self.target/'profile.lua').read_text(),'-- user profile')
        self.assertFalse((self.target/'main.lua').exists())

    def test_build_refuses_an_enabled_distribution_profile(self):
        real=safe._read
        def read(path):
            data=real(path)
            return data.replace(b'enabled = false',b'enabled = true') if path.name=='profile.lua' else data
        with patch.object(safe,'_read',side_effect=read):
            with self.assertRaisesRegex(safe.InstallError,'profile must be disabled'):
                sdk.build_package(self.base/'unsafe-default.zip')
        self.assertFalse((self.base/'unsafe-default.zip').exists())

    def test_previous_gameplay_layout_can_add_the_reaction_module(self):
        payload=sdk.read_package(self.archive)
        self.target.mkdir()
        for name in sdk.PRE_HOSTILITY_SOURCES:
            path=self.target/name
            path.parent.mkdir(parents=True,exist_ok=True)
            path.write_bytes(payload[name])
        receipt={'owner':sdk.OWNER,'schemaVersion':2,
                 'files':{name:sdk.digest(payload[name]) for name in sdk.PRE_HOSTILITY_SOURCES}}
        (self.target/sdk.RECEIPT).write_text(json.dumps(receipt))
        sdk.stage(self.archive,self.root,mock=True,action='update')
        self.assertTrue((self.target/'tal/reactions.lua').is_file())

    def test_previous_layout_cannot_replace_a_foreign_reaction_module(self):
        self.install()
        receipt_path=self.target/sdk.RECEIPT
        receipt=json.loads(receipt_path.read_text());receipt['files']={name:value for name,value in receipt['files'].items() if name in sdk.PRE_HOSTILITY_SOURCES}
        for name in set(sdk.PACKAGE_FILES)-sdk.PRE_HOSTILITY_SOURCES-{'tal/reactions.lua'}:
            (self.target/name).unlink()
        receipt_path.write_text(json.dumps(receipt))
        (self.target/'tal/reactions.lua').write_text('-- belongs to another owner')
        before=self.snapshot()
        with self.assertRaisesRegex(safe.InstallError,'unrelated file'):
            sdk.stage(self.archive,self.root,mock=True,action='update')
        self.assertEqual(before,self.snapshot())


if __name__ == '__main__':
    unittest.main()
