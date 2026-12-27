"""Fit the approved DN sculpt to workshop slot 3. Only save a fresh copy."""
from pathlib import Path
import sys
from math import cos, sin, pi
import bpy
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

HERE = Path(__file__).resolve().parent
SOURCE = HERE.parent / 'riders-v2' / 'Naiwa-Dounai.blend'
OUT = Path(sys.argv[sys.argv.index('--')+1]).resolve()
if OUT.exists() or OUT.suffix != '.blend':
    raise ValueError('Choose a new .blend output path')


def smooth(lo, hi, t):
    u = max(0., min(1., (t-lo)/(hi-lo)))
    return u*u*(3.-2.*u)


def bubble(o, cab, fragments):
    # First ring = round pole, last rings = tied neck. Centres are stored in
    # engine axes even in the workshop. Debris has the same vertices recentered.
    mesh = o.data
    p = np.array([v.co for v in mesh.vertices])
    rings = p.reshape((-1, 28 if cab else 20, 3))
    if o.get('fragment'):
        key = np.round(p[0]-p[-1], 4).tobytes()
        original, shifted = fragments[key]
        assert np.abs((p-p[0])-(original-original[0])).max() < .00002
        result = p + (shifted-original)
    else:
        x, z, minus_y = o['center']
        center = Vector((x, -minus_y, z))
        # Tilt knots below the inner lip, away from the driver's sight line.
        inward = Vector((-x, minus_y, -.32 if cab else -.46)).normalized()
        axis = Vector(rings[-1].mean(0)-rings[0].mean(0)).normalized()
        assert (Vector(rings[0].mean(0))-center).dot(axis) < 0
        rotation = axis.rotation_difference(inward).to_matrix()
        result = (p-np.array(center)) @ np.array(rotation).T + np.array(center)
        new_tip = Vector(result[-len(rings[0]):].mean(0))-center
        assert new_tip.normalized().dot(inward) > .96 and new_tip.z < 0
        if not cab:
            fragments[np.round(p[0]-p[-1], 4).tobytes()] = p, result
    mesh.vertices.foreach_set('co', result.astype('f4').ravel())
    mesh.update()


def bind(o, weights):
    o['skeleton'] = True
    mod = o.modifiers.new('Rider', 'ARMATURE')
    mod.object = rider
    groups = {b.name: o.vertex_groups.new(name=b.name) for b in rider.data.bones}
    for i, assignments in enumerate(weights):
        assert abs(sum(assignments.values())-1) < .0001
        for name, w in assignments.items():
            if w > 0:
                groups[name].add([i], w, 'REPLACE')


def attach(o, role, parent):
    # Export the mobile control cage, without offline render subdivision.
    for modifier in list(o.modifiers):
        if modifier.type == "SUBSURF":
            o.modifiers.remove(modifier)
    collection.objects.link(o)
    o.parent = parent
    o.matrix_parent_inverse = Matrix.Identity(4)
    o.matrix_basis = Matrix.Identity(4)
    o['role'] = role
    o.data.materials.clear()
    o.data.materials.append(mats[role])
    for f in o.data.polygons:
        f.use_smooth = True
    o.data.update()
    return o


def part(name, points, faces, colors):
    m = bpy.data.meshes.new(name)
    m.from_pydata(points, [], faces)
    tint = m.color_attributes.new(name='Tint', type='FLOAT_COLOR', domain='POINT')
    tint.data.foreach_set('color', np.array(colors, dtype='f4').ravel())
    return bpy.data.objects.new(name, m)


def pose_body(src):
    """Map V2's hanging arms onto a curved reach, keeping the original palms."""
    m = src.data
    adj = [set() for _ in m.vertices]
    for e in m.edges:
        a, b = e.vertices
        adj[a].add(b)
        adj[b].add(a)
    arms = set()
    for sign in [-1, 1]:
        pending = [max(m.vertices, key=lambda v: sign*v.co.x).index]
        while pending:
            i = pending.pop()
            if i not in arms and m.vertices[i].co.z < .58:
                arms.add(i)
                pending.extend(adj[i]-arms)
    assert 1300 < len(arms) < 1750
    points, weights = [], []
    for v in m.vertices:
        x, y, z = v.co
        side = -1 if x > 0 else 1
        name = 'Left ' if side < 0 else 'Right '
        chest = smooth(.995, 1.38, .412+1.68*z)
        head = smooth(.70, .806, z)
        weights.append({'Seat': 1-chest, 'Chest': chest-head, 'Head': head})
        p = Vector((-1.69*x, -.09-1.51*y+.075*smooth(.53,.79,z), .412+1.68*z))
        if v.index in arms:
            # Interpolate the centres of the sculpted arm sections. The frame
            # rolls from -Z to +Y around the shoulder, then in towards the grip.
            cx = np.interp(z, [.28,.35,.407,.47,.51,.55,.58], [.24,.25,.258,.247,.235,.214,.2])
            cy = np.interp(z, [.28,.36,.43,.50,.58], [-.015,-.004,.01,.018,.015])
            t = (.58-z)/.254
            # Cubic reach crosses the elbow and ends at the steering pivot.
            a = Vector((.338,-.112,1.386))
            b = Vector((.49,-.064,1.254))
            c = Vector((.467,.354,1.288))
            d = Vector((.236,.514,1.305))
            w = 1-t
            axis = ((b-a)*w*w+(c-b)*2*t*w+(d-c)*t*t).normalized()
            outward = axis.cross(Vector((0,0,1))).normalized()
            across = Vector((1,0,0)).lerp(outward, smooth(.07,.49,t))
            across = (across-axis*across.dot(axis)).normalized()
            depth = axis.cross(across)
            arm = a*w**3+3*b*w*w*t+3*c*w*t*t+d*t**3
            arm += across*((abs(x)-cx)*1.94)+depth*((y-cy)*1.58)
            arm.x *= side
            p = p.lerp(arm, smooth(.58,.505,z))
            elbow = smooth(.58,.455,z)
            grip = smooth(.45,.352,z)
            weights[-1] = {'Chest':1-elbow, name+'elbow':elbow-grip, name+'grip':grip}
        elif z < .26:
            # Fold the original legs forward beneath the rim. The lower section
            # remains its own batch for the game's ejection / landing sequence.
            u = smooth(.26,.125,z)
            angle = u*pi/2
            leg = Vector((-1.72*x+side*.115*u, -.05+(.26-z)*2.19-1.46*y*cos(angle),
                          .757-.012*u-1.46*y*sin(angle)))
            p = p.lerp(leg,u)
            foot = smooth(.218,.1,z)
            weights[-1] = {'Seat':1-foot, name+'foot':foot}
        points.append(p)
    # Relax only the two inside bends. Work on the intact leg boundary so
    # the driver and ejection meshes keep precisely the same seam.
    bends = {}
    for i, v in enumerate(m.vertices):
        x,y,z = v.co
        shoulder = smooth(.12,.19,abs(x))*smooth(.42,.51,z)*smooth(.655,.596,z)
        thigh = smooth(.074,.135,z)*smooth(.3,.231,z)
        if shoulder or thigh:
            bends[i] = max(shoulder, thigh)*.55
    for _ in range(14):
        updated = points.copy()
        for i,w in bends.items():
            center = sum((points[j] for j in adj[i]), Vector())/len(adj[i])
            updated[i] = points[i].lerp(center,w)
        points = updated

    for role in ('Driver','Seated'):
        faces = [tuple(f.vertices) for f in m.polygons
                 if (sum(m.vertices[i].co.z for i in f.vertices)/len(f.vertices) < .213) == (role=='Seated')]
        used = sorted({i for f in faces for i in f})
        idx = {i:j for j,i in enumerate(used)}
        obj = part('DN · '+role, [points[i] for i in used],
                   [[idx[i] for i in f] for f in faces],
                   [m.color_attributes['Tint'].data[i].color[:] for i in used])
        attach(obj, role, rider)
        bind(obj, [weights[i] for i in used])
        if role == 'Seated':
            obj['hidden'] = True
            obj.hide_render = True
        else:
            obj['driver_id'] = 3


HEAD = Matrix.Translation((0,.015,2.017-1.32*.976)) @ Matrix.Diagonal((-1.32,-1.32,1.32,1.))


def field(o):
    m = o.data
    return BVHTree.FromPolygons([v.co for v in m.vertices], [f.vertices[:] for f in m.polygons])


def height(tree, x, z):
    p = tree.ray_cast((x,-1,z), (0,1,0))[0]
    return p.y if p else 0.


def morph(o, names, transform):
    src = [v.co.copy() for v in o.data.vertices]
    o.shape_key_add(name='Basis')
    for n, name in enumerate(names, 1):
        key = o.shape_key_add(name=name, from_mix=False)
        key.value = 0.
        for i, point in enumerate(src):
            key.data[i].co = transform(point, n, i)


def uv(o, coords):
    layer = o.data.uv_layers.new()
    for loop in o.data.loops:
        layer.data[loop.index].uv = coords(o.data.vertices[loop.vertex_index].co)


def face_parts(sculpt):
    face = field(sculpt['Face'])
    eyes = [field(sculpt['Sclera.'+s]) for s in ('L','R')]
    lids = ('Quarter','Half','ThreeQuarter','Shut')

    def surface(x,z):
        return min(height(face,x,z),height(eyes[int(x<0)],x,z))

    def arc(x):
        r = min(1.,abs((abs(x)-.112)/.057))
        return (.982+.077*(abs(x)-.112), (1.-r*r)**.5)

    def liner(p,n,i):
        x,y,z = p
        mid,w = arc(x)
        t = n*.25
        # The wing follows the outer corner. Preserve the thickness of the line.
        dest = mid-.011*w+.32*(z-mid-.041*w)
        new_z = z+(dest-z)*t
        new_y = surface(x,new_z)+y-surface(x,z)-.0045*t
        return x,new_y,new_z

    def lip(p,n,i):
        x,y,z = p
        t = x/.0311
        dz = z-(.8535-.0026*t*t)
        width, thickness, lift, curve = (
            (.71,5.1,.008,.001), (1.39,1.56,0,-.006), (1.69,4.7,.009,.015)
        )[n-1]
        nx, nz = x*width, .853+lift+curve*t*t+dz*thickness
        return nx,height(face,nx,nz)+y-height(face,x,z)-.001,nz

    def gaze(p):
        # Reproject the game's animated brown iris onto V2's actual eye domes.
        x,y,z = p
        side = 1 if x < 0 else -1
        u = (-x-.1035*side)*.945/(.0385*1.527)-.137*side
        v = (z-.977)*.945/(.041*1.119)-.14
        return .5+.5*u+(2 if side>0 else 0), .5+.5*v

    for key,o in sculpt.items():
        kind = key.split('.')[0]
        if kind in ('Face','Ear','Brow'):
            attach(o,'Driver',rider)
            bind(o,[{'Head':1.}]*len(o.data.vertices))
        elif kind in ('Bob','Fringe'):
            attach(o,'Locks',pivot)
        elif kind == 'Sclera':
            glass = bpy.data.objects.new('DN · Cornea '+key[-1],o.data.copy())
            for v in glass.data.vertices:
                v.co.y -= .00065
            glass.data.transform(HEAD)
            attach(glass,'Cornea',pivot)
            uv(o,gaze)
            attach(o,'Iris',pivot)
        elif kind in ('Lid','Flick'):
            attach(o,'Lids',pivot)
            morph(o,lids,liner)
        elif kind == 'Mouth':
            attach(o,'Mouth',pivot)
            morph(o,('Daze','Strain','Laugh'),lip)
        else:
            continue
        o.data.transform(HEAD,shape_keys=True)
        o.data.update()

    # Both edges follow the cornea at all four intermediate blink positions.
    # Sink the outer boundary into the face so there is no raised patch at rest.
    cols,rows = 33,11
    for sign in [-1,1]:
        for top in [-1,1]:
            def cover(p,n,i):
                u,v = (i%cols)/(cols-1), (i//cols)/(rows-1)
                x = sign*(.047+.131*u)
                mid,w = arc(x)
                t = n*.25
                closed = mid-.011*w
                opened = mid+top*(.004+.036*w if top>0 else .008+.044*w)
                edge = opened*(1-t)+(closed-.001*top)*t
                outer = mid+top*.078
                z = edge+(outer-edge)*v
                r = (((abs(x)-.112)/.058)**2+((z-.976)/.047)**2)**.5
                y = surface(x,z)-.0027+.006*smooth(.99,1.27,r)
                return x,y+.0045*(1-smooth(0,.18,t)),z
            points = [cover(None,0,i) for i in range(cols*rows)]
            faces = []
            for j in range(rows-1):
                for k in range(cols-1):
                    i = j*cols+k
                    f = (i,i+1,i+cols+1,i+cols)
                    faces.append(f if sign*top>0 else f[::-1])
            o = part('DN · Eyelid',points,faces,[(1.,.565,.078,1.)]*len(points))
            attach(o,'Lids',pivot)
            layer = o.data.uv_layers.new()
            for loop in o.data.loops:
                j,k = divmod(loop.vertex_index,cols)
                layer.data[loop.index].uv = (2*k/(cols-1)-1,1.-j/(rows-1))
            morph(o,lids,cover)
            o.data.transform(HEAD,shape_keys=True)
            o.data.update()


fragments = {}
for scene,expected in zip(bpy.data.scenes,(65,17,10),strict=True):
    bpy.context.window.scene = scene
    scene.frame_set(1)
    bpy.context.view_layer.update()
    root = next(o for o in scene.objects if o.get('idx') == 3)
    balls = [o for o in root.children_recursive if o.type=='MESH' and o.active_material.get('finish')=='balloon']
    assert len(balls) == expected
    for o in balls:
        bubble(o, root['node']=='Dash3', fragments)
    print(root['node'],len(balls),'knots tucked inside')
    if root['node']=='Dash3':
        # The cockpit uses independent hand geometry and movable wrist anchors.
        for o in root.children_recursive:
            if o.type!='MESH' or o.active_material.get('finish')!='paw':
                continue
            palm = o.parent['node'].startswith('Palm')
            tint = o.data.color_attributes['Tint']
            for v, c in zip(o.data.vertices, tint.data, strict=True):
                t = 0 if palm else smooth(.008,.108,-v.co.y)
                gold, brown = Vector((1.,.565,.078)), Vector((.141,.074,.042))
                shade = .84+.16*smooth(.36,.45,c.color[1]) if palm else 1.
                c.color = (*((brown.lerp(gold,t))*shade),1.)
    if root['node']=='Chassis3':
        chassis, main = root, scene

bpy.context.window.scene = main
rider = next(o for o in chassis.children_recursive if o.get('node')=='Rider')
pivot = next(o for o in rider.children if o.get('node')=='FacePivot')
old = [o for o in rider.children_recursive if o.type=='MESH'
       and o.get('role') in ('Driver','Seated','Iris','Cornea','Lids','Mouth','Locks','Brow','Details')]
collection = next(o for o in old if o['role']=='Driver').users_collection[0]
mats = {o['role']:o.active_material for o in old}
for o in old:
    bpy.data.objects.remove(o,do_unlink=True)
assert not any(o.type=='MESH' for o in rider.children_recursive), 'Check for leftover rider geometry'
with bpy.data.libraries.load(str(SOURCE), link=False) as (src, dest):
    dest.objects = [name for name in src.objects if name.startswith('DN ·')]
sculpt = {o.name.split(' · ')[-1]:o for o in dest.objects}
pose_body(sculpt['Body'])
face_parts(sculpt)
bpy.context.view_layer.update()
bpy.ops.wm.save_as_mainfile(filepath=str(OUT),compress=True,copy=True,relative_remap=False)
