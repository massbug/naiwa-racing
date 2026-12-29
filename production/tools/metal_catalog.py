"""Verify and assemble Godot 4.7.2's optional Metal shader cache for macOS.
Only affects res://.godot/shader_cache inside a freshly built, unencrypted
project pack. Godot executable, shader sources, materials and game data stay
byte-identical. No reading or writing of the player's user:// directory.
See https://github.com/godotengine/godot/issues/124539 and the v4 cache
layout in 4.7.2-stable/servers/rendering/renderer_rd/shader_rd.cpp.
"""
import argparse, concurrent.futures as cf, collections, ctypes as ct
import hashlib,os,re,shutil,struct,subprocess,tempfile,time
from pathlib import Path
DIRECTORY='.godot/shader_cache/'
def at(b,i):return struct.unpack_from('<I',b,i)[0]
def pad(n,a=4):return (n+a-1)&(-a)
def u(n):return struct.pack('<I',n)
def md(b):return hashlib.md5(b).digest()
def sha(b):return hashlib.sha256(b).digest()
def ensure(flag,m='unexpected file layout'):
 if not flag:raise ValueError(m)
def catalog(p):
 with p.open('rb') as f:
  head=f.read(112)
  ver=struct.unpack_from('<4s5IQQ',head)
  ensure(ver[:6]==(b'GDPC',4,4,7,2,2),'Only unencrypted 4.7.2 directory-at-end project packs are supported.')
  off,idx=ver[-2:]
  f.seek(idx)
  count=int.from_bytes(f.read(4),'little')
  entries={}
  for i in range(count):
   w=int.from_bytes(f.read(4),'little')
   name=f.read(w).decode('utf8').rstrip('\0')
   origin,size,digest,flags=struct.unpack('<QQ16sI',f.read(36))
   ensure(name not in entries and flags==0 and origin+off+size<=idx,name)
   entries[name]=(origin+off,size,digest)
  ensure(f.tell()==p.stat().st_size)
  return entries,off,idx

def load(f,meta):
 pos,n,expected=meta
 f.seek(pos);blob=f.read(n)
 ensure(len(blob)==n and md(blob)==expected,'PCK integrity verification failed.')
 return blob

def variants(b):
 ensure(b[:4]==b'GDSC' and at(b,4)==4,'Godot shader cache format changed.')
 n=at(b,8)
 off=12
 for j in range(n):
  size=at(b,off)
  off+=4
  ensure(off+size<=len(b))
  yield b[off:off+size]
  off+=size
 ensure(off==len(b))

def valid(x):
 # A zero-byte variant is Godot's explicit fallback. A nonempty GRSC
 # container with zero stages instead triggers a 4.7.2 reader failure.
 if not x:return True
 ensure(x[:16]==struct.pack('<4sIII',b'GRSC',2,0x42424242,2),'Unexpected Metal reflection format.')
 return at(x,16)>0 and at(x,112)!=0xffffffff and at(x,16)==at(x,72)

def stage_data(x):
 ensure(x and valid(x))
 a=struct.unpack_from('<30I',x)
 off=120+pad(a[19])
 for _ in range(a[15]):off+=4+80*at(x,off)
 off+=16*a[8]+4*a[18]
 for _ in range(a[4]):
  code,size,flags,expanded=struct.unpack_from('<4I',x,off)
  end=off+16+pad(size)
  mask,invariant,fast,digest,srcsize,libsize=struct.unpack_from('<3I32sII',x,end)
  ensure(code<=4 and flags in (0,1) and expanded==srcsize+libsize)
  yield off,x[off+16:off+16+size],x[end:end+52],(code,flags,expanded,invariant,fast,digest,srcsize,libsize)
  off=end+52
 ensure(off==len(x))

class Zstd:
 def __init__(self):
  try:self.dylib=ct.CDLL('libzstd.dylib')
  except OSError:
   prefix='/usr/local' if os.uname().machine=='x86_64' else '/opt/homebrew'
   self.dylib=ct.CDLL(prefix+'/lib/libzstd.dylib')
  for fn in ['ZSTD_compressBound','ZSTD_decompress','ZSTD_compress']:
   getattr(self.dylib,fn).restype=ct.c_size_t
 def expand(self,b,n):
  out=ct.create_string_buffer(n)
  ensure(self.dylib.ZSTD_decompress(out,n,b,len(b))==n,'Decompression failed.')
  return out.raw
 def pack(self,b):
  out=ct.create_string_buffer(self.dylib.ZSTD_compressBound(len(b)))
  n=self.dylib.ZSTD_compress(out,len(out),b,len(b),5)
  ensure(0<n<=len(out))
  return out.raw[:n]

class Metal:
 def __init__(self,cache,workers):
  self.cache=cache
  cache.mkdir(parents=True,exist_ok=True)
  self.z=Zstd()
  self.pool=cf.ThreadPoolExecutor(max_workers=workers)
  self.jobs={}
  self.count=0
  self.ver=subprocess.check_output(['xcrun','metal','--version']).splitlines()[0]
  print(self.ver.decode(),flush=True)
 def build(self,src,keep):
  # The native M3 profile emitted by Godot on this workstation uses
  # MSL 4.0. Build for that same SDK, never relabel the GPU or language.
  tag=hashlib.sha256(self.ver+bytes([keep])+src).hexdigest()
  dest=self.cache/(tag+'.metallib')
  if dest.exists() and dest.read_bytes().startswith(b'MTLB'):return dest
  with tempfile.TemporaryDirectory(dir=self.cache) as tmp:
   d=Path(tmp);(d/'pass.metal').write_bytes(src)
   cmd=['xcrun','-sdk','macosx','metal','-O3','-Wno-unused-variable','-Wno-uninitialized','-Wno-unused-function','-mtargetos=macos26.0','-fmetal-math-mode=fast']
   if keep:cmd.append('-fpreserve-invariance')
   cmd+=['pass.metal','-o','pass.metallib']
   for line in [cmd,['xcrun','-sdk','macosx','metal-dsymutil','--remove-source','pass.metallib']]:
    proc=subprocess.run(line,cwd=d,capture_output=True)
    ensure(proc.returncode==0,proc.stderr.decode(errors='replace')[:430])
   result=d/'pass.metallib'
   ensure(result.read_bytes().startswith(b'MTLB'))
   os.replace(result,dest)
  self.count+=1
  if self.count%100==0:print('Metal binary libraries',self.count,flush=True)
  return dest
 def submit(self,x):
  if not x:return
  ensure(at(x,88)==1009 and at(x,104)==40000,'Expected M3 / Metal 4.0. Use the native fallback build on other systems.')
  for _,c,info,fields in stage_data(x):
   code,flags,n,keep,fast,digest,source,library=fields
   ensure(library==0)
   if (digest,keep) not in self.jobs:
    src=self.z.expand(c,n) if flags else c
    ensure(len(src)==n and sha(src)==digest and b'#include <metal_stdlib>' in src,'MSL digest mismatch.')
    self.jobs[digest,keep]=self.pool.submit(self.build,src,keep)
 def render(self,x):
  if not x:return b''
  parts=[]
  for offset,c,stage,fields in stage_data(x):
   if not parts:
    head=bytearray(x[:offset])
    struct.pack_into('<I',head,108,260000)
    parts.append(bytes(head))
   code,flags,n,keep,fast,digest,source,library=fields
   src=self.z.expand(c,n) if flags else c
   air=self.jobs[digest,keep].result().read_bytes()
   packed=self.z.pack(src+air)
   parts.append(struct.pack('<4I',code,len(packed),1,len(src)+len(air))+packed+bytes(pad(len(packed))-len(packed))+stage[:48]+u(len(air)))
  output=b''.join(parts)
  # Verify both the original MSL source and the Apple library in situ.
  for _,c,_,fields in stage_data(output):
   code,flags,n,keep,fast,digest,source,library=fields
   raw=self.z.expand(c,n)
   ensure(sha(raw[:source])==digest and raw[source:source+4]==b'MTLB')
  return output
 def rebuild(self,b):
  out=bytearray(b[:12])
  for shader in variants(b):
   body=self.render(shader)
   out+=u(len(body))+body
  return bytes(out)

def assemble(p,extra,invalid_only,validate_variant=valid,*,archive=None):
 ensure(all(k.startswith(DIRECTORY) for k in extra))
 if archive is not None:ensure(set(extra)=={archive})
 files,base,idx=catalog(p)
 original={k:v for k,v in files.items() if not k.startswith(DIRECTORY)}
 tmp=p.with_suffix('.staging')
 tempfiles={}
 with p.open('rb') as f,tmp.open('wb') as out:
  out.write(f.read(base))
  for name in sorted(set(original)|set(extra)):
   value=extra[name] if name in extra else load(f,original[name])
   ensure((out.tell()-base)%16==0)
   tempfiles[name]=(out.tell()-base,len(value),md(value))
   out.write(value);out.write(bytes(pad(len(value),16)-len(value)))
  start=out.tell()
  out.write(u(len(tempfiles)))
  for name,(off,n,digest) in tempfiles.items():
   raw=name.encode('utf8')
   out.write(u(pad(len(raw)))+raw+bytes(pad(len(raw))-len(raw))+struct.pack('<QQ16sI',off,n,digest,0))
  out.seek(32);out.write(struct.pack('<Q',start))
 check,_,_=catalog(tmp)
 ensure(len(check)==len(original)+len(extra))
 with tmp.open('rb') as f:
  for name,entry in check.items():
   b=load(f,entry)
   if name in original:ensure(entry[1:]==original[name][1:],name)
   elif name==archive:ensure(b==extra[name],name)
   else:ensure(all(validate_variant(x) for x in variants(b)),name)
 os.replace(tmp,p)
 print('PCK verified',len(original),'unchanged game files,',len(extra),'shader groups,',p.stat().st_size,'bytes.',flush=True)

def main():
 parser=argparse.ArgumentParser(description=__doc__)
 parser.add_argument('pck',type=Path,help='An isolated copy of the freshly exported .pck')
 parser.add_argument('--measured',type=Path,help='Isolated shader_cache generated during a release test')
 parser.add_argument('--libraries',type=Path,help='Developer-only directory for compiled M3 .metallib files')
 parser.add_argument('--jobs',type=int,default=3)
 parser.add_argument('--check',action='store_true')
 args=parser.parse_args()
 files,base,end=catalog(args.pck)
 extra={};seen=0;invalid=0
 with args.pck.open('rb') as f:
  for k,v in files.items():
   if not k.startswith(DIRECTORY):continue
   b=load(f,v)
   values=list(variants(b))
   seen+=len(values)
   failures=sum(not valid(x) for x in values)
   if failures:
    invalid+=failures
    continue
   extra[k]=b
 print('Optional shader catalog',seen,'variants,',invalid,'empty-stage containers omitted.',flush=True)
 if args.check:
  ensure(invalid==0,"Invalid stages remain in the output shader catalog.")
  return
 if args.measured:
  ensure(args.measured.name=='shader_cache' and args.measured.is_dir())
  native={}
  for p in sorted(args.measured.rglob('*.metal.cache')):
   name=p.relative_to(args.measured).as_posix()
   ensure(re.fullmatch('[A-Za-z0-9_]+/[a-f0-9]{64}/[a-f0-9]{40}\\.metal\\.cache',name),name)
   if DIRECTORY+name in extra:continue
   b=p.read_bytes()
   ensure(all(valid(v) for v in variants(b)),name)
   native[DIRECTORY+name]=b
  print('Measured additional shader groups',len(native),flush=True)
  if args.libraries:
   metal=Metal(args.libraries,args.jobs)
   for b in native.values():
    for x in variants(b):metal.submit(x)
   print('Unique stages',len(metal.jobs),flush=True)
   for name,b in native.items():extra[name]=metal.rebuild(b)
   metal.pool.shutdown()
  else:extra.update(native)
 assemble(args.pck,extra,not args.measured)
if __name__=='__main__':main()
