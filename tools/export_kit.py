"""Bake and export the inventory case for Build 42.

Run from the repository root, with the Blender file open in background mode.

    blender -b art/RadioTowerKit.blend --python-exit-code 1 -P tools/export_kit.py

The original scene stays on disk. The atlas uses six orthographic projections
of the fully detailed kit, so the small stencil and fittings do not need to
be built from triangles in the dropped model.
"""

import math
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

import bpy
import numpy as np
from io_scene_fbx.encode_bin import FBXElem
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[1] / "RadioMast" / "42" / "media"
MODEL = ROOT / "models_X/WorldItems/RadioMastKit_Ground.fbx"
TEX = ROOT / "textures/WorldItems/RadioMastKit_Ground.png"
MODEL.parent.mkdir(parents=True, exist_ok=True)
TEX.parent.mkdir(parents=True, exist_ok=True)
s = bpy.context.scene
source = [o for o in s.objects if o.type == "MESH"]
assert len(source) > 20, "Open the RadioTowerKit source file before export"
cam = s.camera
center = Vector((0, -0.045, 0.432))
# Normal, right, up in the render, atlas rectangle measured from bottom left.
views = [
    ((0, 0, 1), (1, 0, 0), (0, 1, 0), (0, 0, 256, 184)),
    ((0, 0, -1), (1, 0, 0), (0, -1, 0), (256, 0, 256, 184)),
    ((0, -1, 0), (1, 0, 0), (0, 0, 1), (0, 184, 256, 152)),
    ((0, 1, 0), (-1, 0, 0), (0, 0, 1), (256, 184, 256, 152)),
    ((1, 0, 0), (0, 1, 0), (0, 0, 1), (0, 336, 256, 176)),
    ((-1, 0, 0), (0, -1, 0), (0, 0, 1), (256, 336, 256, 176)),
]
views = [(Vector(n), Vector(r), Vector(u), box) for n, r, u, box in views]
s.render.resolution_percentage = 100
s.render.image_settings.file_format = "PNG"
s.render.image_settings.color_mode = "RGBA"
s.render.film_transparent = True
s.cycles.samples = 8
s.cycles.use_denoising = False
s.cycles.max_bounces = 2
s.view_settings.view_transform = "Standard"
s.view_settings.look = "None"
s.view_settings.exposure = 0
s.world.node_tree.nodes.get("Background").inputs[1].default_value = 0.3
for light in [o for o in s.objects if o.type == "LIGHT"]:
    light.hide_render = True
# Bake paint, stencilling and a short-range contact shadow into the albedo.
for mat in {obj.active_material for obj in source}:
    nt = mat.node_tree
    shader = nt.nodes.get("Principled BSDF")
    ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
    ao.inputs["Distance"].default_value = 0.11
    ao.samples = 6
    paint = shader.inputs["Base Color"]
    if paint.is_linked:
        nt.links.new(paint.links[0].from_socket, ao.inputs["Color"])
    else:
        ao.inputs["Color"].default_value = paint.default_value
    emission = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(ao.outputs["Color"], emission.inputs["Color"])
    emission.inputs["Strength"].default_value = 1.12
    nt.links.new(emission.outputs[0], nt.nodes.get("Material Output").inputs["Surface"])

atlas = np.zeros((512, 512, 4), dtype=np.float32)
atlas[:] = (0.025, 0.031, 0.024, 1)
with TemporaryDirectory() as tmp:
    for idx, (n, right, up, box) in enumerate(views):
        x, y, w, h = box
        scale = 1.92 if idx < 4 else 1.5
        cam.data.ortho_scale = scale
        cam.location = center + n * 5
        cam.rotation_euler = Matrix([right, up, n]).transposed().to_euler()
        s.render.resolution_x = w * 2
        s.render.resolution_y = h * 2
        s.render.filepath = str(Path(tmp) / f"face{idx}.png")
        bpy.ops.render.render(write_still=True)
        img = bpy.data.images.load(s.render.filepath)
        pixels = np.array(img.pixels[:], dtype="f").reshape(2 * h, 2 * w, 4)
        pixels = pixels.reshape(h, 2, w, 2, 4).mean(axis=(1, 3))
        # Extend colours into gutters to prevent dark mip seams.
        for _ in range(5):
            empty = pixels[:, :, 3] < 0.05
            for axis, step in ((0, 1), (0, -1), (1, 1), (1, -1)):
                adjacent = np.roll(pixels, step, axis=axis)
                ok = empty & (adjacent[:, :, 3] > 0.1)
                pixels[ok] = adjacent[ok]
                empty[ok] = False
        block = atlas[y : y + h, x : x + w]
        opaque = pixels[:, :, 3] > 0.05
        block[opaque, :3] = pixels[opaque, :3]
        bpy.data.images.remove(img)
image = bpy.data.images.new("RadioMastKit_Ground", 512, 512, alpha=False)
image.pixels.foreach_set(atlas.ravel())
image.filepath_raw = str(TEX)
image.file_format = "PNG"
image.save()

# Keep the shell, armour, latches and handle clear in silhouette. Slim paint,
# grips and identification marks are represented by the baked projections.
parts = (
    "Shell",
    "Skid rim",
    "Neoprene seal",
    "Lid",
    "Corner shoe",
    "Armoured upright",
    "Stacking shoe",
    "Stacking key",
    "Outer skid",
    "Lid rib",
    "Latch bed",
    "Lock keeper",
    "Over-centre latch",
    "Bale",
    "Handle socket",
    "Handle link",
    "Grip",
    "Spring retainer",
    "End grip lug",
    "Lid hinge",
    "Whip",
    "End carry handle",
)
vs, faces = [], []
for obj in source:
    title = obj.name[3:].split(".")[0]
    if title not in parts:
        continue
    j = len(vs)
    # Omit bevels and simplify round handgrips to octagons.
    if title in {"Whip", "End carry handle"}:
        r = obj.dimensions.x * 0.5
        length = obj.dimensions.z
        for z in [-length / 2, length / 2]:
            for i in range(8):
                a = i * math.pi / 4
                vs.append(
                    obj.matrix_world @ Vector((r * math.cos(a), r * math.sin(a), z))
                )
        faces += [tuple(range(j + 7, j - 1, -1)), tuple(range(j + 8, j + 16))]
        for i in range(8):
            a, b = j + i, j + (i + 1) % 8
            faces.append((a, b, b + 8, a + 8))
    else:
        vs.extend(obj.matrix_world @ pt.co for pt in obj.data.vertices)
        faces.extend(tuple(j + i for i in poly.vertices) for poly in obj.data.polygons)
mesh = bpy.data.meshes.new("RadioMastKit_Ground")
mesh.from_pydata(vs, [], faces)
mesh.update()
uv = mesh.uv_layers.new(name="UVMap")
for poly in mesh.polygons:
    index = max(range(6), key=lambda i: views[i][0].dot(poly.normal))
    normal, right, up, (x, y, w, h) = views[index]
    scale = 1.92 if index < 4 else 1.5
    for j in poly.loop_indices:
        pt = mesh.vertices[mesh.loops[j].vertex_index].co - center
        u = (x + w / 2 + w * right.dot(pt) / scale) / 512
        v = (y + h / 2 + w * up.dot(pt) / scale) / 512
        assert 0 < u < 1 and 0 < v < 1
        uv.data[j].uv = (u, v)
for pt in mesh.vertices:
    pt.co = (pt.co - Vector((0, -0.045, -0.004))) * 22.0
mesh.update()
assert len(mesh.loop_triangles) < 1150
assert min(pt.co.z for pt in mesh.vertices) >= 0
target = bpy.data.objects.new(mesh.name, mesh)
s.collection.objects.link(target)
material = bpy.data.materials.new("RadioMastKit_Ground")
material.use_nodes = True
tex = material.node_tree.nodes.new("ShaderNodeTexImage")
tex.image = image
material.node_tree.links.new(
    tex.outputs["Color"],
    material.node_tree.nodes.get("Principled BSDF").inputs["Base Color"],
)
mesh.materials.append(material)
bpy.ops.object.select_all(action="DESELECT")
target.select_set(True)
bpy.context.view_layer.objects.active = target
# Vanilla protective cases are Z-up in mesh space with a 1/12 node
# transform to Y-up in Assimp. The script supplies the remaining scale.
target.scale = (1 / 12,) * 3
# The FBX writer normally includes absolute workstation paths in three
# metadata fields. Limit that metadata to asset names for the public pack.
original = FBXElem.add_string_unicode


def asset_names(element, value):
    if value in {bpy.data.filepath, str(MODEL.parent / TEX.name), str(TEX)}:
        value = Path(value).name
    original(element, value)


with patch.object(FBXElem, "add_string_unicode", asset_names):
    bpy.ops.export_scene.fbx(
        filepath=str(MODEL),
        use_selection=True,
        object_types={"MESH"},
        global_scale=0.01,
        apply_unit_scale=True,
        axis_forward="-Z",
        axis_up="Y",
        use_triangles=True,
        bake_anim=False,
        path_mode="STRIP",
        use_mesh_modifiers=False,
        mesh_smooth_type="FACE",
        colors_type="NONE",
    )
print(
    "Case exported",
    len(mesh.loop_triangles),
    "triangles",
    len(mesh.vertices),
    "vertices",
)
