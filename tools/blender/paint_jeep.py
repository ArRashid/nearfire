"""Bakes the ten plain colours of the jeep into its corners, with shade in the nooks and dust below, so
that it takes one material and real glass instead of ten draw calls.

Usage: blender -b --python tools/blender/paint_jeep.py -- <jeep.glb of build_world.py props> <result.glb>
"""
import sys
import bpy
import numpy as np

SOURCE, RESULT = sys.argv[-2:]
DUST = np.array([0.15, 0.12, 0.08])
# Linear colours by the end of the material's name.
PAINT = {
    "khaki": (0.066, 0.062, 0.027), "black metal": (0.022, 0.022, 0.021), "rubber": (0.02, 0.018, 0.016),
    "black plastic": (0.014, 0.014, 0.015), "clear metal": (0.2, 0.2, 0.19), "red light": (0.2, 0.02, 0.02),
    "untransparent glass": (0.24, 0.24, 0.21), "leather": (0.074, 0.054, 0.04), "white light": (0.3, 0.3, 0.27),
}


def material(name, color, roughness, metallic=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = False
    out = m.node_tree.nodes["Principled BSDF"]
    out.inputs["Base Color"].default_value = (*color, 1.0)
    out.inputs["Roughness"].default_value = roughness
    out.inputs["Metallic"].default_value = metallic
    return m


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SOURCE)
parts = [o for o in bpy.data.objects if o.type == "MESH"]
bpy.ops.mesh.primitive_plane_add(size=12)
floor = bpy.context.object
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 48
scene.world = bpy.data.worlds.new("world")
scene.world.light_settings.distance = 0.9
steel = material("jeep", (1, 1, 1), 0.62)
colour = steel.node_tree.nodes.new("ShaderNodeVertexColor")
colour.layer_name = "Color"
steel.node_tree.links.new(colour.outputs[0], steel.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
glass = material("jeep_glass", (0.32, 0.36, 0.36), 0.08)
glass.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = 0.22
glass.surface_render_method = "BLENDED"

for o in parts:
    mesh = o.data
    layer = mesh.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
    mesh.color_attributes.active_color = layer
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.bake(type="AO", target="VERTEX_COLORS")
    count = len(mesh.loops)
    shade = np.empty(count * 4, "f")
    layer.data.foreach_get("color", shade)
    shade = shade.reshape(-1, 4)[:, 0]
    names = [m.name for m in mesh.materials]
    paint = np.ones((count, 4), "f")
    normal = o.matrix_world.to_3x3().inverted().transposed()
    clear = []
    for face in mesh.polygons:
        name = names[face.material_index]
        clear.append(name.endswith("67 glass"))
        base = next((np.array(c) for end, c in PAINT.items() if name.endswith(end)), np.ones(3))
        for i in face.loop_indices:
            at = o.matrix_world @ mesh.vertices[mesh.loops[i].vertex_index].co
            up = max((normal @ mesh.corner_normals[i].vector).normalized().z, 0.0)
            dust = min(max(0.75 - at.z, 0.0) * 0.55 + up * 0.1, 0.45)
            dust *= 0.75 + 0.25 * np.sin(at.x * 7.0 + at.y * 5.0 + at.z * 9.0)
            paint[i, :3] = (base * (1 - dust) + DUST * dust) * (0.3 + 0.75 * shade[i])
    paint[:, :3][np.repeat(clear, [f.loop_total for f in mesh.polygons])] = 1.0
    layer.data.foreach_set("color", paint.ravel())
    mesh.materials.clear()
    mesh.materials.append(steel)
    if any(clear):
        mesh.materials.append(glass)
    mesh.polygons.foreach_set("material_index", np.array(clear, "i"))
    while mesh.uv_layers:
        mesh.uv_layers.remove(mesh.uv_layers[0])

bpy.data.objects.remove(floor)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=RESULT, export_format="GLB", use_selection=True, export_vertex_color="ACTIVE",
                          export_all_vertex_colors=False, export_animations=False)
