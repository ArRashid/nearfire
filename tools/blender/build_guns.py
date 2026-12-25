"""Turns the downloaded guns into assets/arms/*.glb: metres, barrel along -Z, hand at the origin.

Usage: blender -b --python tools/blender/build_guns.py -- <download folder> <assets/arms>
"""
import math
import sys
import bpy
from mathutils import Matrix, Vector

SOURCE, RESULT = sys.argv[-2:]


def load(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if path.endswith(".blend"):
        bpy.ops.wm.open_mainfile(filepath=path, use_scripts=False)
    elif path.endswith(".fbx"):
        bpy.ops.import_scene.fbx(filepath=path)
    else:
        bpy.ops.import_scene.gltf(filepath=path)
    bpy.context.view_layer.update()


def picture(path, size, colour=True):
    image = bpy.data.images.load(path)
    if max(image.size) > size:
        image.scale(size * image.size[0] // max(image.size), size * image.size[1] // max(image.size))
    if not colour:
        image.colorspace_settings.name = "Non-Color"
    return image


def material(name, colour, normal, rough, metal=0.0, size=1024, tint=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    out = next(x for x in n if x.type == "BSDF_PRINCIPLED")

    def tex(path, is_colour):
        t = n.new("ShaderNodeTexImage")
        t.image = picture(path, size, is_colour)
        return t
    l.new(tex(colour, True).outputs[0], out.inputs["Base Color"])
    bump = n.new("ShaderNodeNormalMap")
    l.new(tex(normal, False).outputs[0], bump.inputs["Color"])
    l.new(bump.outputs[0], out.inputs["Normal"])
    if isinstance(rough, str):
        l.new(tex(rough, False).outputs[0], out.inputs["Roughness"])
    else:
        out.inputs["Roughness"].default_value = rough
    if isinstance(metal, str):
        l.new(tex(metal, False).outputs[0], out.inputs["Metallic"])
    else:
        out.inputs["Metallic"].default_value = metal
    return m


def baked(objects, turn, faces=None):
    """One mesh of the objects, with modifiers and transforms applied."""
    view = bpy.context.evaluated_depsgraph_get()
    made = []
    for o in objects:
        mesh = bpy.data.meshes.new_from_object(o.evaluated_get(view), preserve_all_data_layers=True, depsgraph=view)
        mesh.transform(turn @ o.matrix_world)
        if (turn @ o.matrix_world).determinant() < 0.0:
            mesh.flip_normals()
        new = bpy.data.objects.new(o.name, mesh)
        bpy.context.scene.collection.objects.link(new)
        made.append(new)
    bpy.ops.object.select_all(action="DESELECT")
    for o in made:
        o.select_set(True)
    bpy.context.view_layer.objects.active = made[0]
    if len(made) > 1:
        bpy.ops.object.join()
    result = bpy.context.view_layer.objects.active
    if faces and len(result.data.polygons) > faces:
        less = result.modifiers.new("less", "DECIMATE")
        less.ratio = faces / len(result.data.polygons)
        bpy.ops.object.modifier_apply(modifier="less")
    return result


def only(o, m):
    o.data.materials.clear()
    o.data.materials.append(m)
    for p in o.data.polygons:
        p.material_index = 0


def save(name, parts):
    for o in list(bpy.data.objects):
        if o not in parts.values():
            bpy.data.objects.remove(o)
    for title, o in parts.items():
        o.name = o.data.name = title
        o.parent = None
        o.matrix_world = Matrix()
        for p in o.data.polygons:
            p.use_smooth = True
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(40))
        o.select_set(False)
    ends = [v.co for o in parts.values() for v in o.data.vertices]
    print("@", name, sum(len(o.data.polygons) for o in parts.values()),
          [round(min(v[i] for v in ends), 3) for i in range(3)], [round(max(v[i] for v in ends), 3) for i in range(3)])
    bpy.ops.export_scene.gltf(filepath=f"{RESULT}/{name}.glb", export_animations=False, export_apply=True,
                              export_image_format="JPEG", export_image_quality=90)


def meshes(*names):
    return [bpy.data.objects[n] for n in names]


def turned(grip, degrees=0.0, scale=1.0):
    return Matrix.Rotation(math.radians(degrees), 4, "Z") @ Matrix.Scale(scale, 4) @ Matrix.Translation(-Vector(grip))


# Rifle
load(f"{SOURCE}/guns/m4a1-assault-rifle/x/M4A1/M4A1.fbx")
folder = f"{SOURCE}/guns/m4a1-assault-rifle/x/M4A1/M4A1_"
paint = material("rifle", folder + "Base_Color.png", folder + "Normal.png", folder + "Roughness.png", folder + "Metallic.png")
place = turned((0.0, -0.072, -0.075))
every = [o for o in bpy.data.objects if o.type == "MESH" and o.name != "Magazine"]
body, magazine = baked(every, place), baked(meshes("Magazine"), place)
only(body, paint)
only(magazine, paint)
save("rifle", {"Gun": body, "Magazine": magazine})

# Sniper
load(f"{SOURCE}/ph/bolt_action_rifle_7_62/bolt_action_rifle_7_62.gltf")
name = "bolt_action_rifle_7_62"
place = turned((-0.335, 0.0, -0.028), 90.0)
body = baked(meshes(name, name + "_scope", name + "_trigger", name + "_wrap"), place, 9000)
bolt = baked(meshes(name + "_bolt_a", name + "_bolt_b"), place, 1500)
save("sniper", {"Gun": body, "Bolt": bolt})

# Pistol
load(f"{SOURCE}/ph/service_pistol/service_pistol.gltf")
place = turned((-0.012, 0.0, -0.008), 90.0)
name = "service_pistol_"
body = baked(meshes(name + "pistol_a", name + "trigger_a", name + "hammer_a"), place, 3500)
slide = baked(meshes(name + "slide_a"), place, 1500)
save("pistol", {"Gun": body, "Slide": slide})

# Shotgun; the file has neither colours nor a layout for textures.
load(f"{SOURCE}/guns/benelli-m1/Benelli%20M1.blend")
place = turned((0.93, 0.0, -0.02), -90.0, 0.2575)
every = [o for o in bpy.data.objects if o.type == "MESH"]
wood = baked([o for o in every if o.name in ("Plane", "Plane.002")], place)
steel = baked([o for o in every if o.name not in ("Plane", "Plane.002")], place)
tex = f"{SOURCE}/tex/"
planks = material("wood", tex + "wood_table_worn_Diffuse.jpg", tex + "wood_table_worn_nor_gl.jpg", 0.55, size=512)
metal = material("steel", tex + "metal_plate_02_Diffuse.jpg", tex + "metal_plate_02_nor_gl.jpg", 0.42, 0.75, size=512)
for o, m in ((wood, planks), (steel, metal)):
    while o.data.uv_layers:
        o.data.uv_layers.remove(o.data.uv_layers[0])
    layer = o.data.uv_layers.new(name="UVMap")
    for p in o.data.polygons:
        flat = max(range(3), key=lambda i: abs(p.normal[i]))
        for i in p.loop_indices:
            v = o.data.vertices[o.data.loops[i].vertex_index].co
            layer.data[i].uv = (v.z * 3.0, v.y * 3.0) if flat == 0 else ((v.x * 3.0, v.y * 3.0) if flat == 2 else (v.x * 3.0, v.z * 3.0))
    only(o, m)
save("shotgun", {"Wood": wood, "Gun": steel})

# Scope for the rail of the other guns
load(f"{SOURCE}/guns/rifle-scope/scope.blend")
scope = baked(meshes("Scope"), turned((-0.004, 0.0, -0.026)))
save("scope", {"Scope": scope})
