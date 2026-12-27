"""Keep tree crowns clear of haul ropes, pylons, cars and station buildings.
Use the same surveyed axes as the moving carriers in landscape/lifts.gd.
"""
import json
from pathlib import Path
from functools import lru_cache
import numpy as np

TREES={'mast','stand','spruce','scrub','timber','back','collar'}

@lru_cache(None)
def corridors():
    data=json.loads((Path(__file__).resolve().parents[2]/'features/lift_paths.json').read_text())
    return [(np.asarray(line['origin']),np.asarray(line['axis']),np.asarray(line['stops'])[:,0]) for line in data]

def easement(points):
    pts=np.atleast_2d(points)
    reserved=np.zeros(len(pts),dtype=bool)
    for origin,axis,stops in corridors():
        delta=pts-origin
        along=delta@axis
        lateral=np.abs(delta@np.cross(axis,[0.,1.,0.]))
        # Half the track width + cabin half-width + a 4.4 m branch radius.
        terminal=(abs(along-stops[0])<11.7)|(abs(along-stops[-1])<11.7)
        reserved|=(along>stops[0]-11.7)&(along<stops[-1]+11.7)&(lateral<np.where(terminal,11.65,9.92))
    return reserved

