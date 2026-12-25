"""Turns the downloaded scenery into light models for phones: assets/world/*.glb.

Usage: blender -b --python tools/blender/build_world.py -- <download folder> <assets/world> <props|kits|street|cliffs>
Trees and plants come from build_trees.py.
"""
import math
import sys
import bpy
import numpy as np
from mathutils import Matrix, Vector

SOURCE, RESULT, WHAT = sys.argv[-3:]


def empty():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def meshes():
    return [o for o in bpy.data.objects if o.type == "MESH" and len(o.data.polygons)]


def shrink_images(size):
    for i in bpy.data.images:
        if i.size[0] > size:
            i.scale(size, max(1, size * i.size[1] // i.size[0]))


def join(objects):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        if o.data.users > 1:
            o.data = o.data.copy()
        world = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = world
        o.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(objects) > 1:
        bpy.ops.object.join()
    return bpy.context.view_layer.objects.active


def lighter(o, faces):
    have = len(o.data.polygons)
    if have > faces:
        bpy.context.view_layer.objects.active = o
        less = o.modifiers.new("less", "DECIMATE")
        less.ratio = faces / have
        bpy.ops.object.modifier_apply(modifier="less")


def on_ground(o, turn=0.0, scale=1.0):
    o.data.transform(Matrix.Rotation(math.radians(turn), 4, "Z") @ Matrix.Scale(scale, 4))
    c = np.array([v.co for v in o.data.vertices])
    low, high = c.min(0), c.max(0)
    o.data.transform(Matrix.Translation((-(low[0] + high[0]) / 2, -(low[1] + high[1]) / 2, -low[2])))
    return high - low


def save(name, objects, alpha=False):
    for o in list(bpy.data.objects):
        if o not in objects:
            bpy.data.objects.remove(o)
    print("@", name, sum(len(o.data.polygons) for o in objects), [m.name for o in objects for m in o.data.materials])
    bpy.ops.export_scene.gltf(filepath=f"{RESULT}/{name}.glb", export_animations=False,
                              export_image_format="AUTO" if alpha else "JPEG", export_image_quality=88)


def prop(name, folder, faces, size=1024, pick="", turn=0.0, scale=1.0):
    empty()
    bpy.ops.import_scene.gltf(filepath=f"{SOURCE}/ph/{folder}/{folder}.gltf")
    chosen = [o for o in meshes() if pick in o.name]
    if name == "rock_b":
        chosen = chosen[:1]
    o = join(chosen)
    lighter(o, faces)
    print("  size", [round(float(x), 2) for x in on_ground(o, turn, scale)])
    shrink_images(size)
    o.name = name
    save(name, [o])


def props():
    prop("crate", "wooden_crate_02", 900)
    prop("army_crate", "old_military_crate", 1600)
    prop("army_box", "wooden_military_crate", 1800)
    prop("ammo_box", "ammo_box", 900, 512)
    prop("medical_box", "medical_box", 900, 512)
    prop("barrel", "Barrel_01", 900)
    prop("barrier", "concrete_road_barrier", 900)
    prop("rock_a", "rock_09", 900, scale=10.0)
    prop("rock_b", "rock_07", 900, scale=7.0)
    prop("log", "dead_tree_trunk", 1400)
    prop("stump", "tree_stump_01", 1200)
    prop("generator", "portable_generator", 3000)
    prop("covered_car", "covered_car", 3500)
    prop("tyre", "old_tyre", 700, 512)
    prop("grenade", "stick_grenade", 900, 512)
    # Shipping containers, long side along x
    for number, name in enumerate(["container", "container_painted_1", "container_painted_2"]):
        empty()
        bpy.ops.wm.open_mainfile(filepath=f"{SOURCE}/env/container-0/x/container.blend", use_scripts=False)
        o = bpy.data.objects[name]
        picture = {"container": "container", "container_painted_1": "container_painted",
                   "container_painted_2": "container_painted"}[name]
        base = f"{SOURCE}/env/container-0/x/textures/"
        on_ground(o)
        m = bpy.data.materials.new(name + "_m")
        m.use_nodes = True
        n, l = m.node_tree.nodes, m.node_tree.links
        out = next(x for x in n if x.type == "BSDF_PRINCIPLED")
        t = n.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(base + picture + ".png")
        l.new(t.outputs[0], out.inputs["Base Color"])
        b = n.new("ShaderNodeTexImage")
        b.image = bpy.data.images.load(base + "container_norm.png")
        b.image.colorspace_settings.name = "Non-Color"
        k = n.new("ShaderNodeNormalMap")
        l.new(b.outputs[0], k.inputs["Color"])
        l.new(k.outputs[0], out.inputs["Normal"])
        out.inputs["Roughness"].default_value = 0.6
        out.inputs["Metallic"].default_value = 0.15
        o.data.materials.clear()
        o.data.materials.append(m)
        shrink_images(1024)
        if number < 2:
            save(["container", "container_red"][number], [o])
    # Jeep: the wheels stay apart, so they can turn
    empty()
    bpy.ops.import_scene.fbx(filepath=f"{SOURCE}/veh/lowpoly-soviet-jeep/x/GAZ 67.fbx")
    bpy.context.view_layer.update()
    wheels = [o for o in meshes() if o.name.startswith("wheel")]
    body = join([o for o in meshes() if not o.name.startswith("wheel")])
    body.name = "Body"
    kept = [body]
    for o in wheels:
        o = join([o])
        c = np.array([v.co for v in o.data.vertices])
        middle = Vector((c.min(0) + c.max(0)) / 2)
        o.data.transform(Matrix.Translation(-middle))
        o.matrix_world = Matrix.Translation(middle)
        o.name = "Wheel" + o.name[-2:]
        kept.append(o)
    save("jeep", kept)


# --- Meshes as arrays, for build_trees.py ---------------------------------------------------------------------

def arrays(o):
    m = o.data
    m.calc_loop_triangles()
    co = np.empty(len(m.vertices) * 3, "f")
    m.vertices.foreach_get("co", co)
    tri = np.empty(len(m.loop_triangles) * 3, "i")
    m.loop_triangles.foreach_get("vertices", tri)
    loops = np.empty(len(m.loop_triangles) * 3, "i")
    m.loop_triangles.foreach_get("loops", loops)
    mat = np.empty(len(m.loop_triangles), "i")
    m.loop_triangles.foreach_get("material_index", mat)
    uv = np.empty(len(m.loops) * 2, "f")
    m.uv_layers[0].data.foreach_get("uv", uv)
    w = np.array(o.matrix_world)
    co = co.reshape(-1, 3) @ w[:3, :3].T + w[:3, 3]
    return co, tri.reshape(-1, 3), uv.reshape(-1, 2)[loops].reshape(-1, 3, 2), mat


def built(name, co, tri, uv, mat, materials):
    used, new = np.unique(tri, return_inverse=True)
    m = bpy.data.meshes.new(name)
    m.from_pydata(co[used].tolist(), [], new.reshape(-1, 3).tolist())
    layer = m.uv_layers.new(name="UVMap")
    layer.data.foreach_set("uv", uv.reshape(-1).astype("f"))
    for x in materials:
        m.materials.append(x)
    m.polygons.foreach_set("material_index", mat.astype("i"))
    o = bpy.data.objects.new(name, m)
    bpy.context.scene.collection.objects.link(o)
    return o


# --- Building sets --------------------------------------------------------------

def flat(o, degrees):
    """Melts faces that lie in one plane, and keeps the edges of the picture."""
    bpy.context.view_layer.objects.active = o
    less = o.modifiers.new("flat", "DECIMATE")
    less.decimate_type = "DISSOLVE"
    less.angle_limit = math.radians(degrees)
    less.delimit = {"UV", "MATERIAL", "SHARP"}
    bpy.ops.object.modifier_apply(modifier="flat")
    corners = o.modifiers.new("corners", "TRIANGULATE")
    bpy.ops.object.modifier_apply(modifier=corners.name)


def kit(name, folder, parts, turn, angle):
    """All parts in one file, so that they share their pictures. The first object of a part is the
    wall; its middle on the ground becomes the origin."""
    empty()
    bpy.ops.import_scene.gltf(filepath=f"{SOURCE}/ph/{folder}/{folder}.gltf")
    kept = []
    for part, names in parts.items():
        copies = []
        for n in names.split():
            old = bpy.data.objects.get(f"{folder}_{n}") or bpy.data.objects[n]
            new = old.copy()
            new.data = old.data.copy()
            bpy.context.collection.objects.link(new)
            new.parent = None
            new.matrix_world = old.matrix_world
            copies.append(new)
        bpy.context.view_layer.update()
        first = np.array([copies[0].matrix_world @ v.co for v in copies[0].data.vertices])
        low, high = first.min(0), first.max(0)
        o = join(copies)
        depth = (low[1] + high[1]) / 2 if name == "fort" else 0.0
        o.data.transform(Matrix.Translation((-(low[0] + high[0]) / 2, -depth, -round(low[2]))))
        o.data.transform(Matrix.Rotation(math.radians(0 if part in ("Corner", "Tower") else turn), 4, "Z"))
        flat(o, angle)
        o.name = o.data.name = part
        c = np.array([v.co for v in o.data.vertices])
        print("@ part", part, len(o.data.polygons), c.min(0).round(2), c.max(0).round(2))
        kept.append(o)
    for m in bpy.data.materials:
        if "glass" in m.name:  # Dark and shiny instead of see-through, which phones draw slowly.
            nodes = m.node_tree.nodes
            nodes.clear()
            shader = nodes.new("ShaderNodeBsdfPrincipled")
            shader.inputs["Base Color"].default_value = (0.03, 0.04, 0.05, 1.0)
            shader.inputs["Roughness"].default_value = 0.12
            m.node_tree.links.new(shader.outputs[0], nodes.new("ShaderNodeOutputMaterial").inputs[0])
    shrink_images(1024)
    save(name, kept)


def kits():
    kit("fort", "modular_fort_01", {
        "Wall": "wall_thick_straight_01", "Slits": "wall_thin_straight_02", "Thin": "wall_thin_straight_01",
        "Short": "wall_thin_straight_04", "Gate": "wall_thin_gate_01", "Corner": "wall_thick_corner_01",
        "Arcade": "wall_walkway_straight_01", "Tower": "tower_round", "End": "wall_thick_end_02"}, 90, 1)
    kit("flats", "modular_urban_apartments_facade", {
        "Door": "wall_door_centered_small_01 door_centered_small_01",
        "Front": "wall_window_centered_double_01 window_centered_double_01",
        "Window": "wall_window_centered_small_02 window_centered_small_02",
        "Double": "wall_window_centered_large_02 window_centered_large_02",
        "Blank": "wall_standard_standard_01", "Crown": "crown_standard_standard_01",
        "Foot": "dado_standard_standard_01"}, 0, 5)
    kit("factory", "modular_factory_facade", {
        "Gate": "wall_door_garage_centered_01 door_garage_centered_01",
        "Door": "wall_door_centered_small_01 door_centered_small_01",
        "Window": "wall_window_centered_large_01 window_centered_large_01",
        "High": "wall_window_centered_medium_04 window_centered_medium_04",
        "Blank": "wall_standard_standard_01", "Crown": "crown_standard_standard_01",
        "Foot": "dado_standard_standard_01"}, 0, 5)


def street():
    prop("boulder", "namaqualand_boulder_02", 1600)
    prop("quiver_tree", "quiver_tree_01", 5000)
    prop("quiver_bush", "quiver_tree_02", 2200)
    prop("cannon", "cannon_01", 2200)
    prop("sack", "cement_bag", 500, 512)
    prop("lamp", "street_lamp_01", 1600, 512)
    prop("bench", "modular_street_seating", 1500, 512)
    prop("trash_can", "metal_trash_can", 1500, 512)
    prop("trash_bag", "trashbag", 700, 512)
    prop("hydrant", "fire_hydrant", 1000, 512, pick="aged")
    prop("power_box", "utility_box_01", 900, 512)
    prop("road_block", "concrete_road_barrier_02", 1000, 512)
    prop("compressor", "old_military_compressor", 2600, 512)

def cliffs():
    """Rock faces for the edge of a map, open at the back, and three boulders that share a picture."""
    for name, folder, faces, scale, turn, parts in (
            ("cliff_a", "rock_face_02", 1000, 2.0, 0.0, None), ("cliff_b", "mountainside", 1200, 0.72, 0.0, None),
            ("cliff_c", "rock_face_01", 1000, 1.3, 0.0, None),
            ("rock_c", "rock_moss_set_01", 420, 1.25, 0.0, {"A": "rock01", "B": "rock04", "C": "rock06"})):
        empty()
        bpy.ops.import_scene.gltf(filepath=f"{SOURCE}/ph/{folder}/{folder}.gltf")
        kept = []
        for title, pick in (parts or {name: ""}).items():
            o = join([o for o in meshes() if pick in o.name and o not in kept])
            # The file splits the corners along the edges of its picture; apart, they would leave cracks.
            if o.data.has_custom_normals:
                bpy.ops.mesh.customdata_custom_splitnormals_clear()
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.ops.mesh.select_all(action="SELECT")
            bpy.ops.mesh.remove_doubles(threshold=0.0001)
            bpy.ops.object.mode_set(mode="OBJECT")
            lighter(o, faces)
            print("@size", name, title, [round(float(x), 2) for x in on_ground(o, turn, scale)], len(o.data.polygons))
            for p in o.data.polygons:
                p.use_smooth = True
            o.name = o.data.name = title
            kept.append(o)
        for m in bpy.data.materials:  # The game makes stone matt; no picture for that.
            if m.node_tree:
                for n in m.node_tree.nodes:
                    if n.type == "BSDF_PRINCIPLED":
                        for socket in ("Roughness", "Metallic"):
                            for link in list(n.inputs[socket].links):
                                m.node_tree.links.remove(link)
                        n.inputs["Metallic"].default_value, n.inputs["Roughness"].default_value = 0.0, 1.0
        shrink_images(1024)
        save(name, kept)


if __name__ == "__main__":
    globals()[WHAT]()
