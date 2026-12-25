#!/usr/bin/env python3
"""Build a verified source-only archive from the reviewed distribution inventory."""
import argparse,json,sys
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT))
from tools.release_policy import write_archive,verify_archive,sha

def main():
 version=json.loads((ROOT/'package.json').read_text())['version']
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--output',type=Path,default=ROOT.parent/f'take-a-leak-{version}.zip');args=p.parse_args()
 evidence=ROOT/'validation/results.json'
 if not evidence.is_file() or json.loads(evidence.read_text()).get('passed') is not True:raise RuntimeError('Run tools/validate.py successfully before packaging')
 archive=write_archive(ROOT,'source',args.output)
 print(json.dumps({'archive':str(archive),'files':len(verify_archive(ROOT,'source',archive)),'sha256':sha(archive.read_bytes()),'runtimeValidated':False},sort_keys=True))
if __name__=='__main__':main()
