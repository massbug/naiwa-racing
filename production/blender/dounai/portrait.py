"""Render a new transparent roster card from the adapted driver in Cycles."""
from pathlib import Path
import sys

import bpy
import numpy as np

sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'riders-v3'))
from studio import stage,frame,metal,render,material,put


def brown_iris(o, mat, shader):
    # Match the neutral gaze in iris.gdshader. The two domes use UV tiles 0, 2.
    uv = o.data.uv_layers.active
    size = 512
    y,x = np.mgrid[0:size,0:size]/size
    side = 1 if np.mean([u.uv[0] for u in uv.data])>1.5 else -1
    u = 1.527*(2*x-1+.137*side)
    v = 1.119*(2*y-1+.14)
    r = np.hypot(u,v)
    pixels = np.ones((size,size,4))
    pixels[:,:,:3] = [.80,.741,.644]
    pixels[r<.945,:3] = [.012,.008,.008]
    iris = (r<.853)&(r>.49)
    fibers = 1+.084*np.sin(90*np.arctan2(u,v)+2*r)
    pixels[iris,:3] = np.array([.204,.072,.022])*((1-v*.62)*fibers)[iris,None]
    pixels[r<.49,:3] = [.003,.002,.002]
    im = bpy.data.images.new(o.name,size,size,float_buffer=True)
    im.pixels.foreach_set(pixels.astype('f4').ravel())
    im.update()
    tex = mat.node_tree.nodes.new('ShaderNodeTexImage')
    tex.image = im
    mat.node_tree.links.new(tex.outputs[0],shader.inputs['Base Color'])


out = Path(sys.argv[sys.argv.index('--')+1]).resolve()
if out.exists() or out.suffix != '.png':
    raise ValueError('Choose an unused PNG path')
main = bpy.data.scenes[0]
bpy.context.window.scene = main
main.frame_set(1)
bpy.context.view_layer.update()
root = next(o for o in main.objects if o.get('node')=='Chassis3')
scene = bpy.data.scenes.new('Roster')
bpy.context.window.scene = scene
stage(scene).visible_camera = False
metal(scene)
scene.render.film_transparent = True
scene.render.image_settings.color_mode = 'RGBA'
scene.view_settings.view_transform = 'AgX'
scene.view_settings.look = 'AgX - Medium High Contrast'
scene.view_settings.exposure = .14
for o in root.children_recursive:
    if not o.name.startswith('DN') or o.get('role') in ('Cornea','Seated'):
        continue
    mesh = o.data.copy()
    target = put(scene.collection,o.name,mesh)
    target.matrix_world = root.matrix_world.inverted()@o.matrix_world
    iris = o.get('role')=='Iris'
    mat,shader = material(o.name,(1,1,1),.21 if iris else .51,.48 if iris else .22)
    mesh.materials.clear()
    mesh.materials.append(mat)
    if iris:
        brown_iris(o,mat,shader)
    else:
        color = mat.node_tree.nodes.new('ShaderNodeVertexColor')
        color.layer_name = 'Tint'
        mat.node_tree.links.new(color.outputs['Color'],shader.inputs['Base Color'])
    if o.get('role')=='Mouth':
        mesh.shape_keys.key_blocks['Laugh'].value = .49
    if o.get('role')=='Lids':
        mesh.shape_keys.key_blocks['Quarter'].value = .14
frame(scene,720,600,1.402,2.068,10,3,.081)
render(scene,out,24)
