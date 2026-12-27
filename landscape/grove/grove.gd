@tool
extends Node3D
## Fixed, terrain-conforming forest stands and alpine meadows.
## A cell holds one MultiMesh per species and density band. Mesh, wind and
## material are shared across cells. Nothing grows or raycasts at runtime.

const WOOD = preload("wood.gdshader")
const LEAVES = preload("leaves.gdshader")
const GRASS = preload("grass.gdshader")
const PATH := "res://landscape/grove/"
const CELL := 24
# Four-metre steps from the cell centre, deliberately staggered between
# species. A tree at the cell boundary keeps its near mesh as the car passes.
const STEP := 4
const RATIO := CELL/STEP
const RADIUS := [8,6,5]
const RIDGE := [14,13,11]
const DETAIL := {
    "spruce":  [[4,10,19,38,83], [-1,8,15,27,73], [-1,-1,8,15,64]],
    "scrub":   [[-1,7,15,28,79], [-1,-1,11,21,70], [-1,-1,-1,13,60]],
    "timber":  [[-1,-1,9,18,79], [-1,-1,-1,16,68], [-1,-1,-1,-1,56]],
    "mast":    [[7,14,27,46], [4,10,20,34], [-1,6,15,28]],
    "stand":   [[4,10,21,43], [-1,6,15,31], [-1,-1,11,24]],
    "back":    [[-1,-1,7,37], [-1,-1,4,29], [-1,-1,-1,22]],
    "collar":  [[5,8,14], [-1,5,10], [-1,-1,7]],
    "sap":     [[4,9,16], [-1,5,12], [-1,-1,8]],
    "slab":    [[8,19,32,69], [5,13,23,58], [-1,7,16,42]],
    "talus":   [[5,10,17,30], [-1,5,10,18], [-1,-1,7,13]],
    "rock":    [[4,8,13,21], [-1,4,8,12], [-1,-1,5,9]],
    "gravel":  [[-1,-1,4,9], [-1,-1,3,6], [-1,-1,-1,4]],
    "remains": [[4,7,13], [-1,5,9], [-1,-1,7]],
    "flower":  [[4,7,12], [-1,4,8], [-1,-1,4]],
    "fern":    [[4,7,12,18], [-1,4,8,13], [-1,-1,5,9]],
    "litter":  [[4,8], [-1,7], [-1,4]],
    "meadow":  [[4,7,14], [-1,4,10], [-1,-1,7]],
    "grass":   [[4,7,13], [-1,4,9], [-1,-1,7]],
}
const CAST := {
    "spruce":[18,13,8], "scrub":[15,9,5], "timber":[4,-1,-1],
    "mast":[23,17,11], "stand":[18,12,9], "back":[-1,-1,-1],
    "slab":[15,11,5], "rock":[6,4,-1], "talus":[9,7,4], "remains":[7,4,-1],
    "collar":[6,4,-1], "fern":[4,-1,-1], "sap":[7,4,-1],
}
const TRUNKS := ["bark","pine","schist","stump","dry","root"]
const SPRAYS := ["crown","shrub","swordfern","celandine","litter","spruce"]
const NONE := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
const CASTING := GeometryInstance3D.SHADOW_CASTING_SETTING_ON
var quality := 0
var course := ""
var _last := -999
var _mesh := {}
var _mats := {}
var _source := {}
var _visible := {}
var _lookup := {}
var _edges := []
var _idle := [[],[]]
var highland:Node
var _stands:={}
var _band:Node3D
var arrival:Dictionary={}
const Arrival=preload("res://runtime/arrival.gd")

func ridge_mesh(lod:int) -> ArrayMesh:
    return _mesh["spruce"][lod]

func _ready() -> void:
    if Engine.is_editor_hint():position=Vector3(3.670127,-.74311,277.8708)
    _library()

func replaces(track:String,row:Array) -> bool:
    return row[0] in ["bark","branch","grass","pine","stone"] or (track=="pine" and row[0]=="solid" and row[1]=="extra2")

func _material(key:String) -> ShaderMaterial:
    if _mats.has(key):return _mats[key]
    var m:=ShaderMaterial.new()
    if key=="grass":
        m.shader=GRASS
    elif key in TRUNKS:
        m.shader=WOOD
        m.set_shader_parameter("kind",TRUNKS.find(key))
        m.set_shader_parameter("fine",quality==0)
        var base=PATH+"textures/"+key
        m.set_shader_parameter("color_map",load("res://landscape/textures/bark.jpg" if key in ["bark","root"] else base+".jpg"))
        m.set_shader_parameter("normal_map",load("res://landscape/textures/grooves.jpg" if key in ["bark","root"] else base+"_n.jpg"))
        m.set_shader_parameter("lichen",preload("textures/lichen.jpg"))
        m.set_shader_parameter("lichen_normal",preload("textures/lichen_n.jpg"))
    else:
        var which:=SPRAYS.find(key)
        m.shader=LEAVES
        m.set_shader_parameter("kind",which)
        m.set_shader_parameter("clip_level",[.401,.372,.534,.434,.457,.373][which])
        m.set_shader_parameter("atlas",load(PATH+"textures/"+(key if which in [2,3,5] else "sprays")+".webp"))
    _mats[key]=m
    return m

func _read(name_:String) -> Array:
    if arrival.has(name_):
        var pack=arrival[name_]
        arrival.erase(name_)
        return pack
    return Arrival.read_grove(name_)

func _library() -> void:
    var pack:=_read("library")
    var b:PackedByteArray=pack[1]
    var p:=0
    for key in pack[0]:
        var detail:=[]
        for lod in pack[0][key]:
            var mesh:=ArrayMesh.new()
            for entry in lod:
                var n:=int(entry[1])
                var nt:=int(entry[2])
                var a:=[]
                a.resize(Mesh.ARRAY_MAX)
                a[Mesh.ARRAY_VERTEX]=b.slice(p,p+n*12).to_vector3_array()
                a[Mesh.ARRAY_NORMAL]=b.slice(p+n*12,p+n*24).to_vector3_array()
                a[Mesh.ARRAY_COLOR]=b.slice(p+n*24,p+n*40).to_color_array()
                a[Mesh.ARRAY_TEX_UV]=b.slice(p+n*40,p+n*48).to_vector2_array()
                p+=n*48
                a[Mesh.ARRAY_INDEX]=b.slice(p,p+nt*4).to_int32_array()
                p+=nt*4
                mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
                mesh.surface_set_material(mesh.get_surface_count()-1,_material(entry[0]))
            detail.append(mesh)
        _mesh[key]=detail
    assert(p==b.size())

func set_quality(level:int) -> void:
    quality=clampi(level,0,2)
    _last=-999
    for mat in _mats.values():
        if mat.shader==WOOD:mat.set_shader_parameter("fine",quality==0)
    # Cache the contours where either LOD or shadow casting changes.
    # In continuous play we update only the groups that crossed a contour.
    _lookup.clear()
    _edges.clear()
    var count:int=RATIO*(RIDGE[quality]+1)+1
    for i in count:_edges.append([])
    for cat in DETAIL:
        var levels:Array=DETAIL[cat][quality]
        var casts:int=CAST.get(cat,[-1,-1,-1])[quality]
        var states:=[]
        var slot:=0
        for i in count:
            while slot<levels.size() and levels[slot]<i:slot+=1
            var state:=[slot if slot<levels.size() else -1,CASTING if i<=casts else NONE]
            if i>0 and state!=states.back():_edges[i].append(cat)
            states.append(state)
        _lookup[cat]=states

func choose(forest:bool) -> void:
    var next:="trail" if forest else "pass"
    if course==next:return
    for mat in _mats.values():
        if mat.shader in [WOOD,GRASS]:mat.set_shader_parameter("alpine",not forest)
    # Retain both local visibility bands across menu switches. Rebuilding
    # every MultiMesh buffer when two keys alternate costs a GPU sync.
    if _band:
        _stands[course]=[_band,_visible,_idle,_last,quality]
        _band.visible=false
    course=next
    if _stands.has(next):
        var state:Array=_stands[next]
        _band=state[0]
        _visible=state[1]
        _idle=state[2]
        _last=state[3] if state[4]==quality else -999
        _band.visible=true
    else:
        _visible={}
        _idle=[[],[]]
        _last=-999
        _band=Node3D.new()
        _band.name=course
        add_child(_band)
    if _lookup.is_empty():set_quality(quality)
    if _source.has(next):return
    var sections:={}
    _cells(next,sections)
    if not forest:_cells("apron",sections)
    # Coalesce the two terrain passes before the first MultiMesh allocation.
    for cell in sections.values():
        for cat in cell:
            var batches:Array=[]
            for model in cell[cat]:
                var transforms:PackedFloat32Array=cell[cat][model]
                var count:=int(transforms.size()/(20 if cat=="collar" else 16))
                batches.append([_mesh[model],transforms,count,null])
            cell[cat]=batches
    _source[course]=sections

func _cells(label:String,sections:Dictionary) -> void:
    var pack:=_read(label)
    var data:PackedByteArray=pack[1]
    if highland and label=="pass":highland.adjust_heights(data)
    var p:=0
    for k in pack[0]:
        var batches:Dictionary=sections.get_or_add(int(k),{})
        for row in pack[0][k]:
            var n:=int(row[2])
            var stride:=80 if row[0]=="collar" else 64
            var cat:String=row[0]
            var model:String=row[1]
            var entries:Dictionary=batches.get_or_add(cat,{})
            var source:PackedFloat32Array=data.slice(p,p+n*stride).to_float32_array()
            if label!="trail" and int(k)>=9 and int(k)<=17:
                preload("res://landscape/snowfield.gd").clear_instances(source,stride>>2)
            if entries.has(model):
                var combined:PackedFloat32Array=entries[model]
                combined.append_array(source)
                entries[model]=combined
            else:entries[model]=source
            p+=n*stride
    assert(p==data.size())

func _take(custom:bool) -> MultiMeshInstance3D:
    # Reuse the instance and its buffer object. There are just two layouts,
    # ordinary transform + tint and the root layout with four height samples.
    var available:Array=_idle[int(custom)]
    if not available.is_empty():return available.pop_back()
    var mm:=MultiMesh.new()
    mm.transform_format=MultiMesh.TRANSFORM_3D
    mm.use_colors=true
    mm.use_custom_data=custom
    var inst:=MultiMeshInstance3D.new()
    inst.multimesh=mm
    inst.extra_cull_margin=3. if custom else .26
    inst.visible=false
    _band.add_child(inst)
    return inst

func _hide(entry:Array) -> void:
    var inst:MultiMeshInstance3D=entry[3]
    if inst==null:return
    inst.visible=false
    _idle[int(inst.multimesh.use_custom_data)].append(inst)
    entry[3]=null

func _drop(cell:Dictionary) -> void:
    for cat in cell:
        for entry in cell[cat]:_hide(entry)

func _apply(entries:Array,state:Array,root:bool) -> void:
    var lod:int=state[0]
    if lod<0:
        for entry in entries:_hide(entry)
        return
    for entry in entries:
        var inst:MultiMeshInstance3D=entry[3]
        if inst==null:
            inst=_take(root)
            entry[3]=inst
            var mm:=inst.multimesh
            if mm.instance_count!=entry[2]:
                mm.instance_count=entry[2]
                # In Godot 4.7.2 RD, a per-instance accessor allocates the CPU
                # mirror. Do this on the empty allocation *before* the bulk
                # upload. The next LOD change can then rebuild the AABB using
                # that mirror, without a synchronous GPU buffer readback.
                if mm.instance_count>0:mm.get_instance_transform(0)
            mm.mesh=entry[0][lod]
            mm.buffer=entry[1]
        elif inst.multimesh.mesh!=entry[0][lod]:
            inst.multimesh.mesh=entry[0][lod]
        inst.cast_shadow=state[1]
        inst.visible=true

func drive(s:float,_t:float) -> void:
    var step:=roundi(s/STEP)
    if step==_last:return
    var jump:=absi(step-_last)>1
    _last=step
    var mid:=floori(s/CELL)
    var radius:int=RADIUS[quality]
    var forward:int=RIDGE[quality] if course=="pass" else radius
    if course=="pass":radius=mini(radius,6)
    var sections:Dictionary=_source[course]
    for i in _visible.keys():
        if i<mid-radius or i>mid+forward:
            _drop(sections[i])
            _visible.erase(i)
    for i in range(mid-radius,mid+forward+1):
        if not sections.has(i):continue
        var dist:=absi(i*RATIO+3-step)
        var prev:int=_visible.get(i,-1)
        var cell:Dictionary=sections[i]
        if not jump and prev>=0:
            for cat in _edges[maxi(prev,dist)]:
                if cell.has(cat):_apply(cell[cat],_lookup[cat][dist],cat=="collar")
        else:
            # Replays and the photo rig can seek over many cells in one tick.
            for cat in cell:_apply(cell[cat],_lookup[cat][dist],cat=="collar")
        _visible[i]=dist
