import io,json,stat,tempfile,unittest,zipfile
from pathlib import Path
from tools import release_policy as policy

class ReleasePolicyTests(unittest.TestCase):
 def setUp(self):
  self.temp=tempfile.TemporaryDirectory(prefix='take-a-leak-policy-');self.root=Path(self.temp.name)
  (self.root/'distribution').mkdir()
  (self.root/'LICENSE').write_text('MIT original test fixture\n')
  (self.root/'NOTICE.md').write_text('Scoped test fixture notice; no SDK or native database bundled.\n')
  (self.root/'code.mjs').write_text('// authored fixture\n')
  (self.root/'distribution/licenses.json').write_text(json.dumps({'approvedLicenses':['MIT','Notice']}))
  self.files={n:{'source':n,'license':'Notice' if n=='NOTICE.md' else 'MIT','origin':'original',
   'kind':'notice' if n=='NOTICE.md' else 'source'} for n in ['LICENSE','NOTICE.md','code.mjs']}
  self.save()
 def tearDown(self):self.temp.cleanup()
 def save(self):
  (self.root/'distribution/allowlist.json').write_text(json.dumps({'schemaVersion':1,'project':'take-a-leak','profiles':{'source':{'prefix':'take-a-leak/','files':self.files}}}))
 def build(self,name='artifact.zip'):return policy.write_archive(self.root,'source',self.root/name)
 def mutate(self,fn):
  path=self.build();items={}
  with zipfile.ZipFile(path) as z:items={n:z.read(n) for n in z.namelist()}
  fn(items)
  with zipfile.ZipFile(path,'w') as z:
   for n,data in items.items():z.writestr(n,data)
  return path
 def test_repeat_builds_are_byte_identical_and_notice_manifest_is_complete(self):
  a=self.build('a.zip');b=self.build('b.zip');self.assertEqual(a.read_bytes(),b.read_bytes())
  data=policy.verify_archive(self.root,'source',a);manifest=json.loads(data[policy.MANIFEST])
  self.assertEqual({x['path'] for x in manifest['files']},set(self.files))
  self.assertTrue({'LICENSE','NOTICE.md'}<=set(data))
 def test_untracked_workspace_and_private_files_are_never_swept(self):
  (self.root/'secret.env').write_text('private fixture');(self.root/'run.log').write_text('ignored fixture')
  data=policy.verify_archive(self.root,'source',self.build());self.assertNotIn('secret.env',data);self.assertNotIn('run.log',data)
 def test_missing_notice_is_rejected(self):
  path=self.mutate(lambda x:x.pop('take-a-leak/NOTICE.md'))
  with self.assertRaises(policy.PolicyError):policy.verify_archive(self.root,'source',path)
 def test_extra_runtime_or_nested_archive_is_rejected(self):
  for name in ['take-a-leak/ViceHook.dll','take-a-leak/runtime.zip','../outside']:
   with self.subTest(name=name):
    path=self.mutate(lambda x:x.update({name:b'unapproved fixture'}))
    with self.assertRaises(policy.PolicyError):policy.verify_archive(self.root,'source',path)
    path.unlink()
 def test_modified_source_and_forged_manifest_cannot_self_approve(self):
  def forge(items):
   items['take-a-leak/code.mjs']=b'changed fixture'
   doc=json.loads(items['take-a-leak/'+policy.MANIFEST])
   for entry in doc['files']:
    if entry['path']=='code.mjs':entry['sha256']=policy.sha(b'changed fixture');entry['size']=15
   items['take-a-leak/'+policy.MANIFEST]=policy.canonical(doc)
  with self.assertRaises(policy.PolicyError):policy.verify_archive(self.root,'source',self.mutate(forge))
 def test_duplicates_and_links_are_rejected(self):
  path=self.build()
  with zipfile.ZipFile(path,'a') as z:z.writestr('take-a-leak/code.mjs','duplicate')
  with self.assertRaises(policy.PolicyError):policy.verify_archive(self.root,'source',path)
  path.unlink();path=self.build()
  with zipfile.ZipFile(path) as z:items={n:z.read(n) for n in z.namelist()}
  with zipfile.ZipFile(path,'w') as z:
   for n,data in items.items():
    info=zipfile.ZipInfo(n);info.external_attr=((stat.S_IFLNK|0o777) if n.endswith('code.mjs') else 0o100644)<<16;z.writestr(info,data)
  with self.assertRaises(policy.PolicyError):policy.verify_archive(self.root,'source',path)
 def test_known_loader_and_game_classes_cannot_be_allowlisted(self):
  for name in ['ViceHook.dll','ViceLua.asi','game.rpf','natives.h']:
   with self.subTest(name=name):
    self.files[name]={'source':name,'kind':'project-plugin','license':'MIT','origin':'original','standaloneRuntime':False,'provenance':'NOTICE.md'}
    (self.root/name).write_bytes(b'MZ synthetic fixture');self.save()
    with self.assertRaises(policy.PolicyError):self.build()
    self.files.pop(name)
 def test_project_owned_plugin_is_distinguished_from_a_loader(self):
  name='TakeALeak.asi';(self.root/name).write_bytes(b'MZ synthetic project-owned fixture, not executable')
  self.files[name]={'source':name,'kind':'project-plugin','license':'MIT','origin':'original','standaloneRuntime':False,'provenance':'NOTICE.md'};self.save()
  self.assertIn(name,policy.verify_archive(self.root,'source',self.build()))
 def test_unknown_license_or_provenance_is_rejected(self):
  self.files['code.mjs']['origin']='unknown';self.save()
  with self.assertRaises(policy.PolicyError):self.build()
  self.files['code.mjs']['origin']='original';self.files['code.mjs']['license']='unreviewed';self.save()
  with self.assertRaises(policy.PolicyError):self.build()
 def test_active_or_remote_svg_is_rejected(self):
  (self.root/'art.svg').write_text('<svg xmlns="http://www.w3.org/2000/svg"><image href="https://example.invalid/asset"/></svg>')
  self.files['art.svg']={'source':'art.svg','kind':'original-art','origin':'original','license':'MIT'};self.save()
  with self.assertRaises(policy.PolicyError):self.build()
 def test_source_links_and_path_traversal_are_rejected(self):
  file=self.root/'code.mjs';file.unlink();file.symlink_to(self.root/'LICENSE')
  with self.assertRaises(policy.PolicyError):self.build()
  file.unlink();file.write_text('fixture');self.files['code.mjs']['source']='../outside';self.save()
  with self.assertRaises(policy.PolicyError):self.build()
 def test_required_notices_cannot_be_removed_from_the_inventory(self):
  self.files.pop('NOTICE.md');self.save()
  with self.assertRaises(policy.PolicyError):self.build()

 def test_required_attribution_cannot_be_silently_removed(self):
  (self.root/'distribution/licenses.json').write_text(json.dumps({'approvedLicenses':['MIT','Notice'],'requiredNoticeTokens':['NativeDB contributors']}))
  with self.assertRaises(policy.PolicyError):self.build()
