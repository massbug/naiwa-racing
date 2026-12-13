"""Strip obsolete stand geometry only. Every retained section is verified
byte by byte and emitted with the original metadata, offsets and order.

Usage: python3 production/tools/route_pack.py <original_project>/landscape/routes
The program also supports an already trimmed source folder for verification.
"""
from pathlib import Path
import sys,json,tempfile,hashlib,zlib,shutil
ROOT=Path(__file__).resolve().parents[2]
DST=ROOT/'landscape'/'routes'

def replaces(course,row):
 return row[0] in {'pine','grass','branch','bark'} or (course=='pine' and row[:2]==['solid','extra2'])
def contents(folder,course,row):
 idx,size,parts=row
 raw=zlib.decompress((folder/f'{course}_{idx}.rte').read_bytes())
 assert len(raw)==size
 data=[]
 p=0
 for meta in parts:
  a,b,c=meta[2:5]
  stride=a*48+b*4+c*64
  sec=raw[p:p+stride]
  assert len(sec)==stride
  p+=stride
  data.append((meta,sec))
 assert p==size
 return data
def pack(source,dest):
 before=json.loads((source/'atlas.json').read_bytes())
 index={}
 for course,rows in before.items():
  checksum=hashlib.sha256();nraw=nkept=count=0
  index[course]=[]
  for idx,size,parts in rows:
   nraw+=size
   data=[(r,x) for r,x in contents(source,course,(idx,size,parts)) if not replaces(course,r)]
   if not data:continue
   raw=b''.join(d for r,d in data)
   nkept+=len(raw)
   count+=len(data)
   checksum.update(raw)
   target=dest/f'{course}_{idx}.rte'
   target.write_bytes(zlib.compress(raw,7))
   meta=[idx,len(raw),[r for r,d in data]]
   assert contents(dest,course,meta)==data
   index[course].append(meta)
  print(course,nraw,nkept,round(100*(1-nkept/nraw),2),'% removed,',count,'surfaces retained',checksum.hexdigest())
 (dest/'atlas.json').write_text(json.dumps(index,separators=(',',':')))
 return index
if __name__=='__main__':
 src=Path(sys.argv[1]) if len(sys.argv)>1 else DST
 with tempfile.TemporaryDirectory() as tmp:
  tmp=Path(tmp)
  after=pack(src,tmp)
  if '--publish' in sys.argv:
   for path in sorted(tmp.glob('*.rte')):shutil.copy2(path,DST/path.name)
   shutil.copy2(tmp/'atlas.json',DST/'atlas.json')
   extras=set(p.name for p in DST.glob('*.rte'))-set(p.name for p in tmp.glob('*.rte'))
   if extras:print('Left unreferenced:',','.join(sorted(extras)))
