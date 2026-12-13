"""Bake the pass surround as streamed geometry and a first-bounce texture.
Use an asset cache as the working directory with alps.f32 from route_table.gd
and the N46E007 / N46E008 gzip tiles from AWS terrain-tiles skadi/N46.
Elevation data from Mapzen via AWS. Attribution is in licenses/Materials.txt.
"""
import gzip,os,struct,subprocess,zlib,sys
from pathlib import Path
import numpy as np, cv2
ROOT=Path(__file__).resolve().parents[2]
dest=ROOT/'landscape'/'alpine'
dest.mkdir(exist_ok=True)
def dem():
 if not Path('swiss.f32').exists():
  tiles=[np.frombuffer(gzip.open('N46E00'+i+'.hgt.gz').read(),'>i2').reshape(3601,3601) for i in '78']
  np.hstack((tiles[0][:,:-1],tiles[1])).astype('<f').tofile('swiss.f32')
def shape(n):
 v=np.linspace(-1.,1.,n,dtype='f')
 x=1420*v+8110*v*np.abs(v)
 z=-1400+3280*v+7780*v*np.abs(v)
 return x,z
def main():
 dem()
 n=int(os.environ.get('SIZE','4097'))
 if 'SKIP' not in os.environ:
  subprocess.run(['c++','-std=c++17','-O3','-ffast-math','-mcpu=native',str(Path(__file__).with_suffix('.cpp')),'-o','massif'],check=True)
  subprocess.run(['./massif',str(n)]+sys.argv[1:],check=True)
 m=np.fromfile('radiance.rgb','u1').reshape(n,n,3)
 m=cv2.resize(m,(n-1,n-1),interpolation=cv2.INTER_AREA)
 cv2.imwrite(str(dest/'radiance.jpg'),m[:,:,::-1],[cv2.IMWRITE_JPEG_QUALITY,97])
 from alpine_mesh import build
 subprocess.run(['c++','-std=c++17','-O3','-ffast-math','-mcpu=native',str(Path(__file__).with_name('visibility.cpp')),'-o','visibility'],check=True)
 subprocess.run(['./visibility',str(n)],check=True)
 build(n)
if __name__=='__main__':main()
