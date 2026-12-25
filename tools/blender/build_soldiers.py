"""Turns the Rocketbox soldiers into assets/soldiers/*.glb: one mesh, one material, 52 bones, metres.

Usage: blender -b --python tools/blender/build_soldiers.py -- <download folder> <assets/soldiers>
The extra mesh "Arms" is what a player sees in first person.
"""
import bpy,sys,glob,os
import numpy as np
D,O=sys.argv[-2:]
BOX={'body':(0,0,1024,2048,0,1),'head':(1024,0,1024,1024,0,1),'helmet':(1024,1024,512,1024,0,1),'equipment':(1536,1024,512,1024,.5,1)}
FACE=('Eye','Lip','lip','Mouth','Cheek','Nose','Jaw','Tongue','Mass','Canin')
for d in sorted(glob.glob(D+'/people/Military*')):
    n=os.path.basename(d);k=n.replace('Military_','').lower()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=f'{d}/{n}.fbx')
    arm=next(o for o in bpy.data.objects if o.type=='ARMATURE');me=next(o for o in bpy.data.objects if o.type=='MESH')
    for a in list(bpy.data.actions): bpy.data.actions.remove(a)
    arm.animation_data_clear()
    for b in arm.pose.bones: b.matrix_basis.identity()
    for o in list(bpy.data.objects):
        if o not in (arm,me): bpy.data.objects.remove(o)
    m=me.data
    # drop knife and pistol
    import bmesh
    bm=bmesh.new();bm.from_mesh(m);keep=[any(p in x.name for p in BOX) for x in m.materials]
    bmesh.ops.delete(bm,geom=[f for f in bm.faces if not keep[f.material_index]],context='FACES')
    bmesh.ops.triangulate(bm,faces=bm.faces)
    uv=bm.loops.layers.uv[0]
    for f in bm.faces:
        p=next(p for p in BOX if p in m.materials[f.material_index].name);x,y,w,h,u0,u1=BOX[p]
        for l in f.loops:
            u=(l[uv].uv.x-u0)/(u1-u0);v=1-l[uv].uv.y
            u=min(max(u,.004),.996);v=min(max(v,.004),.996)
            l[uv].uv=((x+u*w)/2048,1-(y+v*h)/2048)
        f.material_index=0
    bm.to_mesh(m);bm.free()
    # face bones into the head
    head=me.vertex_groups['Bip01 Head'];hi=head.index
    for g in list(me.vertex_groups):
        if any(q in g.name for q in FACE):
            for v in m.vertices:
                for e in v.groups:
                    if e.group==g.index: head.add([v.index],e.weight,'ADD');break
            me.vertex_groups.remove(g)
    bpy.context.view_layer.objects.active=me;me.select_set(True)
    if len(m.polygons)>9000:
        mod=me.modifiers.new('d','DECIMATE');mod.ratio=9000/len(m.polygons);me.modifiers.move(len(me.modifiers)-1,0);bpy.ops.object.modifier_apply(modifier='d')
    bpy.ops.object.vertex_group_limit_total(group_select_mode='ALL',limit=4);bpy.ops.object.vertex_group_normalize_all(group_select_mode='ALL',lock_active=False)
    while len(m.materials): m.materials.pop()
    mat=bpy.data.materials.new('soldier');m.materials.append(mat)
    me.name=m.name='Body'
    # bones: no face, short names
    bpy.ops.object.select_all(action='DESELECT');bpy.context.view_layer.objects.active=arm;arm.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    for b in list(arm.data.edit_bones):
        if any(q in b.name for q in FACE) or 'Nub' in b.name: arm.data.edit_bones.remove(b)
    bpy.ops.object.mode_set(mode='OBJECT')
    for b in arm.data.bones: b.name=b.name.replace('Bip01 ','').replace(' ','_')
    # apply scale so the skeleton is in metres
    for o in (arm,me): o.select_set(True)
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    arm.name='Rig'
    # First person sees only the arms.
    bpy.ops.object.select_all(action='DESELECT');me.select_set(True);bpy.context.view_layer.objects.active=me
    bpy.ops.object.duplicate();arms=bpy.context.view_layer.objects.active;arms.name=arms.data.name='Arms'
    ids={g.index for g in arms.vertex_groups if any(q in g.name for q in('UpperArm','Forearm','Hand','Finger'))}
    arm_part=[sum(e.weight for e in v.groups if e.group in ids)>.6 for v in arms.data.vertices]
    bm=bmesh.new();bm.from_mesh(arms.data);bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm,geom=[v for v in bm.verts if not arm_part[v.index]],context='VERTS');bm.to_mesh(arms.data);bm.free()
    print('@',k,'arms',len(arms.data.polygons),len(m.polygons),len(arm.data.bones),[round(x,2) for x in me.dimensions],[round(min(v.co[i] for v in m.vertices),2) for i in range(3)])
    bpy.ops.export_scene.gltf(filepath=f'{O}/{k}.glb',export_animations=False,export_materials='PLACEHOLDER',export_apply=False,export_yup=True,export_tangents=False)
