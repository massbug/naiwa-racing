"""Cycles proofing stage. Coordinates are the workshop's, +Y is the nose."""
from pathlib import Path
from math import sin, cos, radians
from mathutils import Vector
import bpy

def material(name, color, roughness=.54, specular=.22):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.diffuse_color = (*color, 1)
    shader = m.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Base Color'].default_value = m.diffuse_color
    shader.inputs['Specular IOR Level'].default_value = specular
    shader.inputs['Roughness'].default_value = roughness
    return m, shader

def collection(scene, name):
    c = bpy.data.collections.new(name)
    scene.collection.children.link(c)
    return c

def put(c, name, data):
    o = bpy.data.objects.new(name, data)
    c.objects.link(o)
    return o

def aim(o, pos, target):
    o.location = pos
    o.rotation_euler = (Vector(target) - Vector(pos)).to_track_quat('-Z','Y').to_euler()

def stage(s):
    c = collection(s, 'Studio  /  柔光棚')
    s.render.engine = 'CYCLES'
    s.cycles.use_denoising = True
    s.cycles.max_bounces = 5
    s.cycles.diffuse_bounces = 3
    s.cycles.glossy_bounces = 3
    s.cycles.sample_clamp_indirect = 4
    s.cycles.adaptive_threshold = .018
    s.cycles.seed = 31
    s.render.image_settings.file_format = 'PNG'
    s.render.image_settings.color_mode = 'RGB'
    s.render.resolution_percentage = 100
    s.render.film_transparent = False
    s.view_settings.view_transform = 'Khronos PBR Neutral'
    s.view_settings.look = 'None'
    s.view_settings.exposure = -.28
    s.world = bpy.data.worlds.new('Soft blue fill')
    s.world.use_nodes = True
    bg = s.world.node_tree.nodes.get('Background')
    bg.inputs[0].default_value = (.70,.80,1.,1.)
    bg.inputs[1].default_value = .35
    m = bpy.data.meshes.new('Seamless')
    m.from_pydata([(-300,-300,0),(300,-300,0),(300,300,0),(-300,300,0)],[],[(0,1,2,3)])
    floor = put(c, 'Seamless', m)
    mat,shader = material('Porcelain', (.359,.426,.492), .81, .11)
    shader.inputs['Emission Color'].default_value = (.49,.604,.73,1)
    shader.inputs['Emission Strength'].default_value = .61
    # Keep the studio backdrop bright to camera while limiting floor bounce.
    nodes=mat.node_tree.nodes
    links=mat.node_tree.links
    ao=nodes.new('ShaderNodeAmbientOcclusion')
    ao.inputs['Distance'].default_value=.385
    ao.samples=4
    ao.location=(-694,416)
    reflection=nodes.new('ShaderNodeLightPath')
    reflection.location=(-706,-117)
    mult=nodes.new('ShaderNodeMath')
    mult.operation='MULTIPLY'
    mult.location=(-410,41)
    links.new(ao.outputs['AO'],mult.inputs[0])
    links.new(reflection.outputs['Is Camera Ray'],mult.inputs[1])
    links.new(mult.outputs[0],shader.inputs['Emission Strength'])
    m.materials.append(mat)
    def softbox(name, pos, size, power, col):
        d = bpy.data.lights.new(name, 'AREA')
        d.shape='DISK'
        d.energy=power
        d.size=size
        d.color=col
        aim(put(c,name,d),pos,(0,0,1.1))
    softbox('Apricot', (3.55,2.93,5.25),3.3,500,(1,.91,.78))
    softbox('Fill', (-3.1,2.6,3.7),3.5,168,(.80,.9,1.))
    softbox('Edge',(-2.2,-3.1,4.4),2.6,439,(1,.95,.89))
    cam = s.camera = put(c, 'Proof', bpy.data.cameras.new('Proof'))
    cam.data.type = 'ORTHO'
    return floor

def frame(s, w, h, width, z, angle=0, pitch=3, y=0, x=0):
    s.render.resolution_x,s.render.resolution_y = w,h
    cam = s.camera
    cam.data.ortho_scale = width*max(1,h/w)
    a,b = radians(angle),radians(pitch)
    target = Vector((x,y,z))
    aim(cam, target+Vector((sin(a)*cos(b), cos(a)*cos(b), sin(b)))*10, target)

def metal(s):
    prefs=bpy.context.preferences.addons['cycles'].preferences
    if 'METAL' in [t[0] for t in prefs.get_device_types(bpy.context)]:
        prefs.compute_device_type='METAL'
        prefs.refresh_devices()
        for dev in prefs.devices:
            dev.use = dev.type=='METAL'
        if any(d.use for d in prefs.devices):
            s.cycles.device='GPU'

def render(s, path, samples):
    s.cycles.samples=samples
    s.render.filepath=str(path)
    bpy.ops.render.render(write_still=True,scene=s.name)
