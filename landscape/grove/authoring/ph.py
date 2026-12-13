"""Read the pinned Poly Haven CC0 sources. No application or game imports
this module. Files are checked on disk before reuse and after download."""
from pathlib import Path
from functools import lru_cache
import hashlib,json,os,subprocess
DIR=Path(os.environ.get('NAIWA_GROVE_CACHE',Path.home()/'Library/Caches/NaiwaRacing/GroveSource')).expanduser()
UA='NaiwaRacing-GroveAuthoring/1.0'
SOURCES=json.loads(Path(__file__).with_name('sources.json').read_text())['assets']

@lru_cache(None)
def _fetch(asset,role,size,fmt):
    choices=SOURCES[asset]['files'][role][size]
    record=choices[fmt if fmt in choices else 'jpg']
    parent=DIR/asset/size
    parent.mkdir(exist_ok=True,parents=True)
    def get(item,filename):
        dst=parent/filename
        assert dst.resolve().is_relative_to(parent.resolve())
        def valid(p):
            if not p.is_file() or p.stat().st_size!=item['size']:return False
            return hashlib.md5(p.read_bytes()).hexdigest()==item['md5']
        if valid(dst):return dst
        url=item['url']
        if not url.startswith('https://dl.polyhaven.org/'):raise ValueError('Unexpected source host '+url)
        temp=dst.with_name(dst.name+'.part')
        print('Downloading',url,flush=True)
        subprocess.run(['curl','-fLsS','--connect-timeout','15','--max-time','150','--retry','2',
                        '--proto','=https','-A',UA,url,'-o',str(temp)],check=True)
        if not valid(temp):raise ValueError('File checksum failed on '+url)
        temp.replace(dst)
        return dst
    for filename,data in record.get('include',{}).items():
        get(data,filename)
    return get(record,record['url'].split('/')[-1])

def model(asset):
    return _fetch(asset,'gltf','1k','gltf')
def image(asset,role,res='2k',fmt='png'):
    return _fetch(asset,role,res,fmt)
