"""Run inside Blender with the RadioMast source scene open. See art/README.md."""

import math
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils.bvhtree import BVHTree

w = Path(__file__).resolve().parents[1] / "art" / "cache"
w.mkdir(parents=True, exist_ok=True)
s = bpy.context.scene
pref = bpy.context.preferences.addons["cycles"].preferences
# Use OptiX if available, otherwise the machine's configured Cycles device.
try:
    pref.compute_device_type = "OPTIX"
    pref.get_devices()
    if any(d.type == "OPTIX" for d in pref.devices):
        for d in pref.devices:
            d.use = d.type == "OPTIX"
        s.cycles.device = "GPU"
    else:
        s.cycles.device = "CPU"
except (TypeError, RuntimeError):
    s.cycles.device = "CPU"
allcols = [
    next(c for c in s.collection.children if c.name.startswith(f"{i:02d} "))
    for i in range(1, 11)
]
base, site, frame, access, radio, head, console, ready, mail, rig = allcols
fittings = {
    name: next(c for c in s.collection.children if c.name.startswith(f"{n} "))
    for n, name in ((11, "military"), (12, "survivor"))
}
for c in fittings.values():
    c.hide_render = c.hide_viewport = True
basecam = next(
    ob for ob in rig.objects if ob.type == "CAMERA" and ob.name.startswith("01")
)
s.camera = basecam
ready.hide_render = False
ready.hide_viewport = False
mail.hide_viewport = True
mail.hide_render = True
s.render.resolution_x = 512
s.render.resolution_y = 1024
s.render.resolution_percentage = 400
s.cycles.samples = 40
s.cycles.adaptive_threshold = 0.019
s.render.use_persistent_data = True


def output(name):
    s.render.filepath = str(w / (name + ".png"))
    bpy.ops.render.render(write_still=True)


def vis(*cols):
    for c in allcols[:-1]:
        for o in c.objects:
            o.visible_camera = c in cols


def bvh_capture(extra=None):
    graph = bpy.context.evaluated_depsgraph_get()
    vs = []
    fs = []
    for c in ([extra] if extra else [site, frame, access, radio, head]):
        for o in c.objects:
            r = o.evaluated_get(graph)
            me = r.to_mesh()
            i = len(vs)
            vs.extend(r.matrix_world @ vertex.co for vertex in me.vertices)
            fs.extend(tuple(i + j for j in face.vertices) for face in me.polygons)
            r.to_mesh_clear()
    tree = BVHTree.FromPolygons(vs, fs)
    points = np.zeros((1024, 512, 3), dtype=np.float32)
    points.fill(np.nan)
    mat = basecam.matrix_world
    right = mat.to_3x3().col[0] / (64 * math.sqrt(2))
    up = mat.to_3x3().col[1] / (64 * math.sqrt(2))
    direction = -mat.to_3x3().col[2]
    for y in range(64, 1024):
        pt = basecam.location + (511.5 - y) * up - right * 255.5
        for x in range(512) if y >= 640 else range(125, 386):
            p = tree.ray_cast(pt + x * right, direction, 50)[0]
            if p:
                points[y, x, :] = p[:]
    print("Raycast surface pixels", np.isfinite(points[..., 0]).sum(), flush=True)
    suffix = "" if not extra else "_" + extra.name[:2]
    np.save(w / ("pos" + suffix + ".npy"), points)


def render_fittings():
    # Only the optional hardware is visible. Keep the truss casting shadows.
    vis()
    for name, extra in fittings.items():
        extra.hide_render = extra.hide_viewport = False
        bpy.context.view_layer.update()
        bvh_capture(extra)
        output(name)
        extra.hide_render = extra.hide_viewport = True


def cutaways():
    """Complement the visible surfaces with the braces behind each storey cut."""
    vis(site, frame, access, radio, head)
    s.render.resolution_percentage = 200
    s.cycles.samples = 14
    s.cycles.transparent_max_bounces = 56
    thresholds = []
    for material in bpy.data.materials:
        if not material.node_tree:
            continue
        nodes = material.node_tree.nodes
        link = material.node_tree.links.new
        out = next((n for n in nodes if n.type == "OUTPUT_MATERIAL"), None)
        if not out or not out.inputs["Surface"].links:
            continue
        source = out.inputs["Surface"].links[0].from_socket
        gate = nodes.new("ShaderNodeMath")
        gate.operation = "GREATER_THAN"
        pos = nodes.new("ShaderNodeNewGeometry")
        coords = nodes.new("ShaderNodeSeparateXYZ")
        mix = nodes.new("ShaderNodeMixShader")
        transparent = nodes.new("ShaderNodeBsdfTransparent")
        link(pos.outputs["Position"], coords.inputs[0])
        link(coords.outputs["Z"], gate.inputs[0])
        link(gate.outputs[0], mix.inputs[0])
        link(source, mix.inputs[1])
        link(transparent.outputs[0], mix.inputs[2])
        link(mix.outputs[0], out.inputs["Surface"])
        thresholds.append(gate.inputs[1])
    for i in [1, 2, 3]:
        for threshold in thresholds:
            threshold.default_value = i * math.sqrt(6)
        output(f"cut{i}")


if "--portrait-only" not in sys.argv:
    render_fittings()
    if "--fittings-only" in sys.argv:
        sys.exit(0)
    bvh_capture()
    vis(site, frame, access, radio, head)
    output("structure")
    vis(base)
    output("slabs")
    vis(console, ready)
    output("normal")
    ready.hide_render = True
    ready.hide_viewport = True
    mail.hide_viewport = False
    mail.hide_render = False
    vis(console, mail)
    output("alert")
    ready.hide_render = False
    ready.hide_viewport = False
    mail.hide_viewport = True
    mail.hide_render = True
    vis(*allcols)
    for c in allcols[1:-1]:
        c.hide_render = True
    output("bare")
    for c in allcols[1:-1]:
        c.hide_render = False
    mail.hide_render = True
# Full framed alternate portrait camera
vis(*allcols)
s.camera = next(
    ob for ob in rig.objects if ob.type == "CAMERA" and ob.name.startswith("03")
)
s.render.resolution_x = 640
s.render.resolution_y = 1024
s.render.resolution_percentage = 300
s.cycles.samples = 56
output("hero")
s.camera = next(
    ob for ob in rig.objects if ob.type == "CAMERA" and ob.name.startswith("02")
)
s.render.resolution_x = s.render.resolution_y = 1080
s.render.resolution_percentage = 100
output("close")
ready.hide_render = True
ready.hide_viewport = True
mail.hide_viewport = False
mail.hide_render = False
output("close_mail")

if "--portrait-only" not in sys.argv:
    s.camera = basecam
    s.render.resolution_x = 512
    s.render.resolution_y = 1024
    cutaways()
