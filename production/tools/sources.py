"""Check local terrain inputs or fetch missing files into a separate material
library. The offline game never needs this tool or the original scans.
"""
from pathlib import Path
import argparse,hashlib,json,subprocess,tempfile

def verify(p,item):
 return p.is_file() and p.stat().st_size==item['bytes'] and hashlib.sha256(p.read_bytes()).hexdigest()==item['sha256']

def ensure(directory,fetch=False):
 entries=json.loads(Path(__file__).with_name('source_materials.json').read_text())
 directory.mkdir(parents=True,exist_ok=True)
 errors=[]
 for item in entries:
  name=item['file']
  if Path(name).name!=name or name in ('','.','..'):raise ValueError('Invalid filename in source index.')
  dest=directory/name
  if verify(dest,item):continue
  if dest.exists() or not fetch:
   errors.append(str(dest)+' (unexpected file)' if dest.exists() else str(dest)+' (missing)')
   continue
  print('Fetching',name,flush=True)
  with tempfile.TemporaryDirectory(dir=directory) as stage:
   raw=Path(stage)/name
   cmd=['curl','--proto','=https','--proto-redir','=https','--retry','3','--location','--fail','--silent','--show-error','-o',str(raw),item['url']]
   done=subprocess.run(cmd)
   if done.returncode or not verify(raw,item):
    errors.append(name+' (download or SHA-256 mismatch)')
    continue
   raw.rename(dest)
 if errors:
  raise SystemExit('Missing or invalid sources. Existing files were not overwritten.\n'+'\n'.join(errors))
 print('Matched %d files, %d bytes.'%(len(entries),sum(e['bytes'] for e in entries)))

if __name__=='__main__':
 p=argparse.ArgumentParser(description=__doc__)
 p.add_argument('directory',type=Path)
 p.add_argument('--fetch',action='store_true',help='Download only the missing files from the listed public sources')
 args=p.parse_args()
 ensure(args.directory,args.fetch)
