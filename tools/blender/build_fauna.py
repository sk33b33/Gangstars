"""Builds the neighbourhood's birds and animals: assets/models/animals/fauna.glb.

Run headless:  blender -b --factory-startup --python tools/blender/build_fauna.py
One root empty per species (pigeon, sparrow, gull, goose, hadeda, hen, rooster, cat, horse), laid out along X.
Each root has rigid child meshes named "<species>_<part>" whose ORIGIN is the joint the game turns: body, head (neck pivot),
wing_l, wing_r (shoulder), tail, and for walkers leg_l, leg_r (birds) or leg_fl/fr/bl/br (cat, horse), so the
game animates them with node rotations (no skeleton). Front = -Y in Blender = +Z in Godot, feet at Z = 0.
Materials by role: plumage (recoloured per animal), plumage_light, plumage_dark, beak, feet, eye, comb, skin.
"""
import math
import os

import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.environ.get("FAUNA_OUT") or os.path.join(ROOT, "assets", "models", "animals", "fauna.glb")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def srgb(hexs):
    h = hexs.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)


def mat(name, hexs, rough=0.8):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*srgb(hexs), 1.0)
    b.inputs["Roughness"].default_value = rough
    return m


M = {
    "plumage": mat("plumage", "#8a8f98"),
    "plumage_light": mat("plumage_light", "#d8d9d4"),
    "plumage_dark": mat("plumage_dark", "#4a4d55"),
    "beak": mat("beak", "#d9a441", 0.5),
    "feet": mat("feet", "#b4584a", 0.7),
    "eye": mat("eye", "#16120e", 0.3),
    "comb": mat("comb", "#c8312b", 0.6),
    "skin": mat("skin", "#c99a86", 0.8),
    "hoof": mat("hoof", "#2a2420", 0.6),
}


def prim(kind, loc, scale, material, rot=(0, 0, 0), seg=10):
    if kind == "sphere":
        bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=max(4, seg // 2), radius=1, location=loc)
    elif kind == "cyl":
        bpy.ops.mesh.primitive_cylinder_add(vertices=seg, radius=1, depth=2, location=loc)
    else:
        bpy.ops.mesh.primitive_cone_add(vertices=seg, radius1=1, radius2=0, depth=2, location=loc)
    o = bpy.context.active_object
    o.scale = scale
    o.rotation_euler = rot
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    o.data.materials.append(M[material])
    for p in o.data.polygons:
        p.use_smooth = True
    return o


def part(root, name, pieces, pivot):
    """Join `pieces` into one mesh named `name`, origin at `pivot`, parented under `root`."""
    bpy.ops.object.select_all(action="DESELECT")
    for p in pieces:
        p.select_set(True)
    bpy.context.view_layer.objects.active = pieces[0]
    bpy.ops.object.join()
    o = bpy.context.active_object
    o.name = root.name + "_" + name   # object names are global in Blender, so each part carries its species
    o.data.name = o.name
    bpy.context.scene.cursor.location = pivot
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    o.parent = root
    return o


def new_root(name, x):
    r = bpy.data.objects.new(name, None)
    scene.collection.objects.link(r)
    r.location = (x, 0, 0)
    return r


# ----------------------------------------------------------------------------- birds
def bird(name, x, *, length, height, neck, leg, wing, beak, tail, tail_up=0.0, comb=0.0, wattle=False, slim=False,
         beak_curve=0.0, eye_patch=False):
    """A standing bird of body `length`, belly `height` above the ground, neck `neck` long, leg `leg` long."""
    r = new_root(name, x)
    hip = leg
    b = length / 2
    body_h = b * (0.62 if slim else 0.78)
    body = [prim("sphere", (0, 0, hip + body_h * 0.7), (b * 0.55, b, body_h), "plumage")]
    body.append(prim("sphere", (0, -b * 0.35, hip + body_h * 0.82), (b * 0.5, b * 0.55, body_h * 0.85), "plumage_light"))
    part(r, "body", body, (0, 0, hip + body_h * 0.7))
    # head and neck turn at the base of the neck
    nb = (0, -b * 0.7, hip + body_h * 1.1)
    head = []
    if neck > 0.01:
        head.append(prim("cyl", (nb[0], nb[1] - neck * 0.12, nb[2] + neck * 0.5), (b * 0.2, b * 0.2, neck * 0.5), "plumage",
                         rot=(0.25, 0, 0), seg=8))
    hz = nb[2] + neck
    hy = nb[1] - neck * 0.25
    hr = b * 0.3
    head.append(prim("sphere", (0, hy, hz), (hr, hr * 1.1, hr), "plumage_dark" if eye_patch else "plumage", seg=8))
    head.append(prim("cone", (0, hy - hr - beak * 0.45, hz - beak * 0.05 - beak_curve * 0.1), (hr * 0.45, beak * 0.55, hr * 0.45), "beak",
                     rot=(-math.pi / 2 + beak_curve * 0.35, 0, 0), seg=6))
    for s in (1, -1):
        head.append(prim("sphere", (hr * 0.8 * s, hy - hr * 0.45, hz + hr * 0.25), (hr * 0.2, hr * 0.2, hr * 0.2), "eye", seg=6))
    if comb:
        head.append(prim("cone", (0, hy - hr * 0.1, hz + hr + comb * 0.4), (hr * 0.18, hr * 0.7, comb * 0.5), "comb", seg=5))
        if wattle:
            head.append(prim("sphere", (0, hy - hr - 0.01, hz - hr * 0.7), (hr * 0.16, hr * 0.2, hr * 0.4), "comb", seg=5))
    part(r, "head", head, nb)
    # wings fold along the body; they pivot at the shoulder and swing about the Y axis for flapping
    for side, nm in ((1, "wing_l"), (-1, "wing_r")):
        sh = (b * 0.46 * side, -b * 0.15, hip + body_h * 1.15)
        w = [prim("sphere", (sh[0] + side * 0.012, sh[1] + b * 0.55, sh[2] - body_h * 0.35), (0.012 + wing * 0.03, b * 0.85, body_h * 0.5), "plumage_dark" if wing > b else "plumage")]
        w.append(prim("sphere", (sh[0] + side * 0.02, sh[1] + b * 0.95, sh[2] - body_h * 0.3), (0.012 + wing * 0.025, b * 0.5, body_h * 0.3), "plumage_light"))
        part(r, nm, w, sh)
    # tail pivots at the rump
    tp = (0, b * 0.8, hip + body_h * 0.8)
    t = [prim("cone", (0, tp[1] + tail * 0.5, tp[2] + tail_up * tail * 0.4), (b * 0.28, tail * 0.5, 0.012 + b * 0.05), "plumage_dark",
              rot=(math.pi / 2 + tail_up * 0.9, 0, 0), seg=6)]
    part(r, "tail", t, tp)
    # legs (feet colour); they pivot at the hip and swing about X when walking
    if leg > 0.02:
        for side, nm in ((1, "leg_l"), (-1, "leg_r")):
            hp = (b * 0.22 * side, 0, hip)
            lg = [prim("cyl", (hp[0], 0, hip / 2), (0.008 + b * 0.025, 0.008 + b * 0.025, hip / 2), "feet", seg=5),
                  prim("sphere", (hp[0], -0.02 - b * 0.12, 0.012), (b * 0.12, b * 0.2, 0.012), "feet", seg=5)]
            part(r, nm, lg, hp)
    return r


# ----------------------------------------------------------------------------- quadrupeds
def quadruped(name, x, *, length, height, leg_h, head_len, neck_len, coat, ears="point", mane=False, tail_len=0.4, hoof=False):
    r = new_root(name, x)
    b = length / 2
    bh = height - leg_h
    cz = leg_h + bh * 0.55
    part(r, "body", [prim("sphere", (0, 0, cz), (bh * 0.52, b, bh * 0.6), coat),
                     prim("sphere", (0, -b * 0.45, cz + bh * 0.05), (bh * 0.5, b * 0.45, bh * 0.58), coat)], (0, 0, cz))
    nb = (0, -b * 0.85, cz + bh * 0.3)
    head = [prim("cyl", (0, nb[1] - neck_len * 0.25, nb[2] + neck_len * 0.4), (bh * 0.25, bh * 0.25, neck_len * 0.55), coat, rot=(0.55, 0, 0), seg=8)]
    hy = nb[1] - neck_len * 0.55
    hz = nb[2] + neck_len * 0.75
    head.append(prim("sphere", (0, hy - head_len * 0.45, hz - head_len * 0.15), (bh * 0.22, head_len * 0.55, bh * 0.2), coat, rot=(0.3, 0, 0), seg=8))
    head.append(prim("sphere", (0, hy - head_len * 0.95, hz - head_len * 0.35), (bh * 0.14, head_len * 0.25, bh * 0.13), "plumage_light", seg=6))
    for s in (1, -1):
        head.append(prim("sphere", (bh * 0.2 * s, hy - head_len * 0.25, hz + 0.01), (0.012 + bh * 0.02,) * 3, "eye", seg=6))
        head.append(prim("cone", (bh * 0.14 * s, hy - head_len * 0.05, hz + bh * 0.2), (bh * 0.09, bh * 0.05, bh * (0.2 if ears == "point" else 0.28)), coat, seg=4))
    if mane:
        for i in range(5):
            head.append(prim("sphere", (0, nb[1] - neck_len * 0.1 - i * neck_len * 0.08 + 0.1, nb[2] + neck_len * (0.7 - i * 0.12)),
                             (0.02, 0.07, bh * 0.14), "plumage_dark", seg=5))
    part(r, "head", head, nb)
    tp = (0, b * 0.95, cz + bh * 0.2)
    part(r, "tail", [prim("cone", (0, tp[1] + tail_len * 0.35, tp[2] + (0.15 if mane else 0.2) * tail_len), (bh * 0.07, tail_len * 0.5, bh * 0.07),
                          "plumage_dark" if mane else coat, rot=(math.pi / 2 - 0.9, 0, 0), seg=6)], tp)
    for nm, fy, sx in (("leg_fl", -b * 0.62, 1), ("leg_fr", -b * 0.62, -1), ("leg_bl", b * 0.62, 1), ("leg_br", b * 0.62, -1)):
        hp = (bh * 0.28 * sx, fy, leg_h + bh * 0.12)
        lg = [prim("cyl", (hp[0], fy, hp[2] / 2), (bh * 0.09, bh * 0.09, hp[2] / 2), coat, seg=6)]
        if hoof:
            lg.append(prim("cyl", (hp[0], fy, 0.04), (bh * 0.1, bh * 0.1, 0.04), "hoof", seg=6))
        else:
            lg.append(prim("sphere", (hp[0], fy - 0.02, 0.02), (bh * 0.11, bh * 0.15, 0.025), "plumage_light", seg=6))
        part(r, nm, lg, hp)
    return r


# ----------------------------------------------------------------------------- the species
bird("pigeon", 0, length=0.34, height=0.22, neck=0.06, leg=0.07, wing=0.24, beak=0.03, tail=0.12, slim=False)
bird("sparrow", 2, length=0.14, height=0.1, neck=0.025, leg=0.03, wing=0.1, beak=0.014, tail=0.06)
bird("gull", 4, length=0.55, height=0.4, neck=0.1, leg=0.1, wing=0.5, beak=0.07, tail=0.16, beak_curve=0.2)
bird("goose", 6, length=0.62, height=0.55, neck=0.2, leg=0.2, wing=0.4, beak=0.05, tail=0.1, eye_patch=True)
bird("hadeda", 8, length=0.6, height=0.55, neck=0.18, leg=0.2, wing=0.45, beak=0.17, tail=0.12, beak_curve=0.9, slim=True)
bird("hen", 10, length=0.4, height=0.36, neck=0.1, leg=0.1, wing=0.2, beak=0.03, tail=0.14, tail_up=0.5, comb=0.04)
bird("rooster", 12, length=0.5, height=0.5, neck=0.16, leg=0.16, wing=0.26, beak=0.04, tail=0.3, tail_up=0.9, comb=0.08, wattle=True)
quadruped("cat", 14, length=0.5, height=0.3, leg_h=0.14, head_len=0.1, neck_len=0.08, coat="plumage", tail_len=0.42)
quadruped("horse", 16, length=2.1, height=1.55, leg_h=0.85, head_len=0.6, neck_len=0.65, coat="plumage", ears="tall", mane=True, tail_len=0.9, hoof=True)

for o in scene.objects:
    if o.type == "MESH" and not o.data.uv_layers:
        o.data.uv_layers.new(name="UVMap")
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_apply=True)
print("WROTE", OUT, len([o for o in scene.objects if o.type == "MESH"]), "parts")
