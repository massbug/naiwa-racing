"""Build 4 x 4 x 4 frames of trilinear RGBA volume animation. One byte
per channel. In order, square-root density, heat, sunlight and radiance.
Run at repo root with Python 3 and numpy and a C++17 compiler.
"""
import numpy as np
import tempfile,pathlib,subprocess,zlib,sys
here=pathlib.Path(__file__).resolve()
with tempfile.TemporaryDirectory() as td:
    exe=pathlib.Path(td)/"billow"
    subprocess.run(['c++','-O3','-ffast-math','-std=c++17',str(here.with_suffix('.cpp')),'-o',str(exe)],check=True)
    data=subprocess.check_output([str(exe)])
m=56
vol=np.frombuffer(data,np.uint8).reshape((4,4,4,m,m,m,4))
atlas=vol.transpose(0,3,1,4,2,5,6).copy()
out=here.parents[2]/'runtime/effects/billow.rte'
out.write_bytes(zlib.compress(atlas.tobytes(),level=7))
print('volume bytes',atlas.nbytes,'packed',out.stat().st_size)
if len(sys.argv)>1:pathlib.Path(sys.argv[1]).write_bytes(data)

# Three repeatable octaves of curl distortion for the ray marcher. Shared by
# all 64 frames, at a higher frequency than the simulated dye.
from scipy.ndimage import gaussian_filter
rng=np.random.default_rng(783239)
tile=np.empty((80,80,80,4),np.uint8)
for i in range(4):
    buf=np.zeros(tile.shape[:3],np.float32)
    for freq,amp in [(4.4,1), (2.14,.52), (1.14,.35), (.47,.19)]:
        x=gaussian_filter(rng.standard_normal(buf.shape,dtype=np.float32),freq,mode='wrap')
        buf+=x/x.std()*amp
    tile[...,i]=np.clip(buf*38+128,0,255)
out.with_name('swirl.rte').write_bytes(tile.tobytes())
