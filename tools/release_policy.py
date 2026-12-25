#!/usr/bin/env python3
"""Deterministic, notice-carrying archives from a trusted, reviewed path inventory."""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import stat
import sys
from xml.etree import ElementTree as ET
import zipfile

ROOT=Path(__file__).resolve().parents[1]
MANIFEST='PACKAGE_MANIFEST.json'
FORBIDDEN_NAMES={'vicehook.dll','vicelua.asi','vicemenu.asi','vicejs.asi','viceluau.asi','vicemodsdk.asi',
 'vicerpf.exe','vicerpf_mods.dll','natives.h','natives.lua','luanatives.h','native_table_full.json',
 'natives-1794606036.json','gta6.exe','gta_vi.exe','default.xex','lua.exe'}
GAME_EXTENSIONS={'.rpf','.xex','.xvd','.ydr','.ytd','.yft','.ymap','.ybn','.ytyp'}
KINDS={'source','documentation','configuration','original-art','notice','license','project-plugin'}
class PolicyError(ValueError): pass

def canonical(data): return (json.dumps(data,sort_keys=True,indent=2)+'\n').encode()
def sha(data): return hashlib.sha256(data).hexdigest()
def relative(name):
 if not isinstance(name,str) or not name or '\\' in name or ':' in name: raise PolicyError('Invalid path')
 p=PurePosixPath(name)
 if p.is_absolute() or any(x in {'','..','.'} for x in name.split('/')): raise PolicyError('Unsafe path')
 return p

def inside(root,name):
 p=relative(name); path=Path(root)
 for part in p.parts:
  path=path/part
  if path.is_symlink() or bool(getattr(path,'is_junction',lambda:False)()): raise PolicyError('Links are forbidden')
 return path

def inventory(root,profile):
 root=Path(root)
 data=json.loads((root/'distribution/allowlist.json').read_text())
 licenses=json.loads((root/'distribution/licenses.json').read_text())
 if data.get('schemaVersion')!=1 or data.get('project')!='take-a-leak':raise PolicyError('Unknown inventory')
 try:p=data['profiles'][profile]
 except KeyError as e:raise PolicyError('Unapproved package profile') from e
 if not isinstance(p.get('files'),dict) or not {'LICENSE','NOTICE.md'}<=set(p['files']):raise PolicyError('Required notices absent')
 relative(p['prefix'].rstrip('/'))
 if not p['prefix'].endswith('/'):raise PolicyError('Invalid package prefix')
 for name,entry in p['files'].items():
  relative(name);relative(entry['source'])
  if PurePosixPath(name).name.lower() in FORBIDDEN_NAMES or PurePosixPath(name).suffix.lower() in GAME_EXTENSIONS:raise PolicyError('Forbidden runtime/game/catalogue path')
  if entry.get('kind') not in KINDS or entry.get('license') not in licenses['approvedLicenses'] or entry.get('origin')!='original':raise PolicyError('Unapproved origin/license/kind')
  if entry['kind']=='project-plugin':
   if PurePosixPath(name).suffix.lower() not in {'.dll','.asi','.so','.dylib'} or entry.get('standaloneRuntime') is not False or not entry.get('provenance') or not inside(root,entry['provenance']).is_file():raise PolicyError('Owned plugin needs explicit provenance review')
  elif PurePosixPath(name).suffix.lower() in {'.exe','.dll','.asi','.so','.dylib','.zip','.7z','.rar'}:raise PolicyError('Unapproved binary/archive output')
 return p

def payload(root,profile):
 p=inventory(root,profile);out={}
 for name,entry in sorted(p['files'].items()):
  path=inside(root,entry['source'])
  if not path.is_file():raise PolicyError('Missing approved source: '+entry['source'])
  data=path.read_bytes()
  if len(data)>2*1024*1024:raise PolicyError('Oversized approved source')
  if entry['kind']!='project-plugin':
   try:text=data.decode('utf-8')
   except UnicodeDecodeError as e:raise PolicyError('Non-text data in source profile') from e
   if data.startswith((b'MZ',b'\x7fELF')):raise PolicyError('Binary masquerading as text')
   if entry.get('transform'):
    if profile!='lua' or name!='README.md' or entry['transform']!='mod-readme-links':raise PolicyError('Unapproved transform')
    data=text.replace('](../../LICENSE)','](LICENSE)').replace('](../../NOTICE.md)','](NOTICE.md)').encode()
   if name.endswith('.svg'):
    doc=ET.fromstring(data)
    for node in doc.iter():
     if node.tag.split('}')[-1] in {'script','image','foreignObject','animate','set'}:raise PolicyError('Active/external SVG content')
     for key,value in node.attrib.items():
      if key.lower().startswith('on') or (key.endswith('href') and not value.startswith('#')):raise PolicyError('Active/external SVG attribute')
    if re.search(rb'@import|@font-face|url\(\s*[\"\']?(?:https?:|data:|//)',data,re.I):raise PolicyError('External SVG resource')
  out[name]=data
 notice=out['NOTICE.md'].decode('utf-8')
 for token in json.loads((Path(root)/'distribution/licenses.json').read_text()).get('requiredNoticeTokens',[]):
  if token not in notice:raise PolicyError('Required scoped attribution absent: '+token)
 manifest={'schemaVersion':1,'project':'take-a-leak','profile':profile,'runtimeValidated':False,
  'files':[{'path':name,'size':len(data),'sha256':sha(data),'license':p['files'][name]['license'],
    'origin':p['files'][name]['origin'],'kind':p['files'][name]['kind']} for name,data in sorted(out.items())]}
 out[MANIFEST]=canonical(manifest)
 return p,out

def write_archive(root,profile,output):
 p,files=payload(root,profile);output=Path(output)
 if output.exists():raise PolicyError('Choose a fresh output path')
 output.parent.mkdir(parents=True,exist_ok=True)
 with zipfile.ZipFile(output,'x',compression=zipfile.ZIP_DEFLATED,compresslevel=9) as z:
  z.comment=b'Take a Leak: original project files; external SDK/runtime not bundled; no live validation.'
  for name,data in sorted(files.items()):
   info=zipfile.ZipInfo(p['prefix']+name,date_time=(1980,1,1,0,0,0));info.compress_type=zipfile.ZIP_DEFLATED;info.external_attr=0o100644<<16
   z.writestr(info,data,compresslevel=9)
 verify_archive(root,profile,output)
 return output

def verify_archive(root,profile,archive):
 p,expected=payload(root,profile);prefix=p['prefix']
 with zipfile.ZipFile(archive) as z:
  names=z.namelist()
  if len(names)!=len(set(names)) or set(names)!={prefix+n for n in expected}:raise PolicyError('Unexpected, duplicate or missing archive paths/notices')
  if sum(i.file_size for i in z.infolist())>32*1024*1024:raise PolicyError('Oversized archive')
  actual={}
  for info in z.infolist():
   if info.file_size>2*1024*1024 or stat.S_IFMT(info.external_attr>>16) not in {0,stat.S_IFREG}:raise PolicyError('Archive link/non-file/size rejected')
   name=info.filename[len(prefix):];relative(name);data=z.read(info)
   if data!=expected[name]:raise PolicyError('Content/notice/manifest mismatch: '+name)
   actual[name]=data
 return actual

def main():
 parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('archive',type=Path);parser.add_argument('--profile',required=True);parser.add_argument('--root',type=Path,default=ROOT)
 args=parser.parse_args()
 try:
  data=verify_archive(args.root,args.profile,args.archive)
  print(json.dumps({'verified':True,'profile':args.profile,'files':len(data),'sha256':sha(args.archive.read_bytes()),'notices':['LICENSE','NOTICE.md']},sort_keys=True));return 0
 except (PolicyError,OSError,ValueError,zipfile.BadZipFile) as e:print('Rejected: '+str(e));return 2
if __name__=='__main__':raise SystemExit(main())
