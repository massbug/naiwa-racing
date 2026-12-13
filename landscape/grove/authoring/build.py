"""Source build for the grove library. No runtime dependencies."""
from argparse import ArgumentParser
parser=ArgumentParser(description=__doc__)
parser.add_argument('target',nargs='?',default='verify',choices=['verify','all','textures','geometry','placement'])
args=parser.parse_args()
if args.target in ['all','textures']:
    import foliage,needles
    foliage.bake()
    needles.make()
if args.target in ['all','geometry']:
    from understory import make_pack,kit
    make_pack(kit())
if args.target in ['all','placement','geometry']:
    from distribute import Population
    for forest in [False,True]:
        scene=Population(forest)
        scene.populate(-120,2520)
        scene.save()
if args.target!='textures':
    from audit import audit
    for name in ['trail','pass']:audit(name)
