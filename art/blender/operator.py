"""Operator bodies for ForkLeft: a man and a woman built from MPFB (MakeHuman CC0 assets).

Run headless from the repo root with a Blender that has MPFB, user extensions on:
    heavy build /opt/blender-4.3/blender -b -P art/blender/operator.py -- [man] [woman] [check] [preview]

With no body named it builds both, unless only `preview` is given. `check` prints how far
inner layers poke through outer ones in both poses. `preview` renders the exported glbs to
$FORKLEFT_PREVIEWS/operator-*.png (build/previews by default).

Each glb holds an armature `Skeleton` (MPFB game engine rig, 53 bones) with skinned meshes:
`Body` (hands and a neck plug), `Head` (head, neck, eyes and brows), the clothes (`Shirt`,
`Trousers`, `Boots`, `Vest`) and the head items (`Hair_*`, `HardHat`, `Cap`, `Glasses`, and
`Stubble`, `Beard_Short`, `Moustache` on the man), all made in operator_outfit.py. The game
shows the ones it wants; head items go on the head render layer. Every mesh carries the
same shape keys in slim/heavy style pairs, 0 to 1 each; hair also has `under_hat`, which
flattens it under the hard hat or cap. Actions `seated` and `standing` are one-frame poses.

Godot frame: x right, y up, -z forward. Rest is a standing A-pose with the feet on y = 0.
`seated` puts the hips at (0, 0.50, 0.20), the back upright and the hands in a loose grip
in front of the chest. `standing` keeps the feet on y = 0 with the hands forward at about
waist height.
"""

import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import operator_outfit as outfit  # noqa: E402

from bl_ext.blender_org.mpfb.entities.clothes.mhclo import Mhclo
from bl_ext.blender_org.mpfb.entities.objectproperties import HumanObjectProperties
from bl_ext.blender_org.mpfb.services.humanservice import HumanService
from bl_ext.blender_org.mpfb.services.locationservice import LocationService
from bl_ext.blender_org.mpfb.services.targetservice import TargetService

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MODELS = os.path.join(ROOT, "art", "models")
PREVIEWS = os.environ.get("FORKLEFT_PREVIEWS", os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "build", "previews"))
TARGETS = LocationService.get_mpfb_data("targets")
ASSETS = os.path.expanduser("~/.config/blender/4.3/extensions/.user/blender_org/mpfb/data")


# ---------------------------------------------------------------- materials (as common.py)


def srgb(hex_colour):
    out = []
    for i in (0, 2, 4):
        c = int(hex_colour[i:i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return out + [1.0]


def material(name, colour, roughness, specular=0.5):
    made = bpy.data.materials.new(name)
    made.use_nodes = True
    shader = made.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = srgb(colour)
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Specular IOR Level"].default_value = specular
    return made


# ---------------------------------------------------------------- body settings

# Head material slots (colours in operator_outfit.MATERIALS). Brows share the hair material.
SLOTS = ["skin", "eye_white", "iris", "hair"]

BODIES = {
    "man": {"macro": {"gender": 1.0, "age": 0.5, "muscle": 0.55, "weight": 0.55},
        "proxy": "male1591", "scale": 0.84, "lean": 2.0,
        "brows": "eyebrow004", "style": {"eyebrows/eyebrows-angle-up": 1.0, "eyebrows/eyebrows-trans-up": 0.4, "eyes/l-eye-scale-incr": 0.15,
            "eyes/r-eye-scale-incr": 0.15}},
    "woman": {"macro": {"gender": 0.0, "age": 0.5, "muscle": 0.5, "weight": 0.5, "cupsize": 0.5},
        "proxy": "female1605", "scale": 0.88, "lean": 2.0,
        "brows": "eyebrow006", "style": {"eyebrows/eyebrows-angle-down": 0.3, "chin/chin-width-decr": 0.3, "mouth/mouth-upperlip-volume-incr": 0.3,
            "mouth/mouth-lowerlip-volume-incr": 0.3, "eyes/l-eye-scale-incr": 0.15, "eyes/r-eye-scale-incr": 0.15}},
}

# Baked into both bodies: a larger head, eyes and hands, slightly longer arms and a
# shorter neck, for the chunky look of the trucks.
STYLE = {
    "head/head-scale-vert-incr": 0.45,
    "head/head-scale-horiz-incr": 0.45,
    "head/head-scale-depth-incr": 0.4,
    "hands/l-hand-scale-incr": 0.5,
    "hands/r-hand-scale-incr": 0.5,
    "arms/measure-upperarm-length-incr": 0.5,
    "arms/measure-lowerarm-length-incr": 0.5,
    "eyes/l-eye-scale-incr": 0.5,
    "eyes/r-eye-scale-incr": 0.5,
    "eyes/l-eye-height2-decr": 0.25,
    "eyes/r-eye-height2-decr": 0.25,
    "mouth/mouth-angles-up": 0.8,
    "eyebrows/eyebrows-trans-up": 0.3,
    "nose/nose-scale-horiz-decr": 0.35,
    "nose/nose-scale-vert-decr": 0.2,
    "nose/nose-scale-depth-decr": 0.5,
    "nose/nose-point-width-decr": 0.3,
    "neck/measure-neck-height-decr": 0.3,
}

# Shape key pairs: name -> MPFB targets and weights. `build_*` comes from the weight macro.
FEATURES = {
    "face_narrow": {"head/head-scale-horiz-decr": 0.8, "head/head-fat-decr": 0.4},
    "face_wide": {"head/head-scale-horiz-incr": 0.8, "head/head-fat-incr": 0.4},
    "jaw_narrow": {"chin/chin-width-decr": 1.0, "chin/chin-bones-decr": 0.6},
    "jaw_wide": {"chin/chin-width-incr": 1.0, "chin/chin-bones-incr": 0.6},
    "cheeks_hollow": {"cheek/l-cheek-volume-decr": 1.0, "cheek/r-cheek-volume-decr": 1.0,
        "cheek/l-cheek-bones-decr": 0.5, "cheek/r-cheek-bones-decr": 0.5},
    "cheeks_full": {"cheek/l-cheek-volume-incr": 1.0, "cheek/r-cheek-volume-incr": 1.0,
        "cheek/l-cheek-bones-incr": 0.5, "cheek/r-cheek-bones-incr": 0.5},
    "nose_small": {"nose/nose-scale-horiz-decr": 0.8, "nose/nose-scale-vert-decr": 0.6,
        "nose/nose-scale-depth-decr": 0.7},
    "nose_large": {"nose/nose-scale-horiz-incr": 0.8, "nose/nose-scale-vert-incr": 0.6,
        "nose/nose-scale-depth-incr": 0.7, "nose/nose-volume-incr": 0.5},
    "eyes_small": {"eyes/l-eye-scale-decr": 1.0, "eyes/r-eye-scale-decr": 1.0},
    "eyes_large": {"eyes/l-eye-scale-incr": 1.0, "eyes/r-eye-scale-incr": 1.0},
    "brow_low": {"eyebrows/eyebrows-trans-down": 1.0, "eyebrows/eyebrows-angle-down": 0.5},
    "brow_high": {"eyebrows/eyebrows-trans-up": 1.0, "eyebrows/eyebrows-angle-up": 0.5},
    "lips_thin": {"mouth/mouth-upperlip-volume-decr": 1.0, "mouth/mouth-lowerlip-volume-decr": 1.0},
    "lips_full": {"mouth/mouth-upperlip-volume-incr": 1.0, "mouth/mouth-lowerlip-volume-incr": 1.0},
}
BUILD = {"build_slim": 0.0, "build_heavy": 1.0}
# Eyeball scale and the iris half angle in degrees: big dark irises with a little white.
EYEBALL = 1.08
IRIS = 48.0


def target_path(name):
    return os.path.join(TARGETS, name + ".target.gz")


# ---------------------------------------------------------------- scene


def clear_scene():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj)
    for pool in (bpy.data.meshes, bpy.data.armatures, bpy.data.actions, bpy.data.materials,
            bpy.data.cameras, bpy.data.lights, bpy.data.images, bpy.data.shape_keys):
        for item in list(pool):
            if item.users == 0 or pool is not bpy.data.shape_keys:
                try:
                    pool.remove(item)
                except (AttributeError, RuntimeError, ReferenceError):
                    pass
    bpy.ops.outliner.orphans_purge(do_recursive=True)


def mix(basemesh):
    """Basemesh vertex positions with all shape keys mixed, as an (n, 3) array."""
    key = basemesh.shape_key_add(name="mix", from_mix=True)
    co = np.empty(len(key.data) * 3)
    key.data.foreach_get("co", co)
    basemesh.shape_key_remove(key)
    return co.reshape(-1, 3)


class Fitted:
    """An MPFB proxy or clothes mesh: its faces and a fit to any basemesh shape."""

    def __init__(self, path):
        self.mhclo = Mhclo()
        self.mhclo.load(path)
        obj = self.mhclo.load_mesh(bpy.context)
        self.faces = [tuple(p.vertices) for p in obj.data.polygons]
        data = obj.data
        bpy.data.objects.remove(obj)
        bpy.data.meshes.remove(data)
        verts = self.mhclo.verts
        count = len(verts)
        self.refs = np.array([verts[i]["verts"] for i in range(count)])
        self.weights = np.array([verts[i]["weights"] for i in range(count)], dtype=float)
        self.offsets = np.array([tuple(verts[i]["offsets"]) for i in range(count)], dtype=float)

    def fit(self, base):
        # Same sum as MPFB's ClothesService.fit_clothes_to_human, over numpy arrays.
        m = self.mhclo
        size = np.ones(3)
        if m.x_scale:
            x = abs(base[m.x_scale[0], 0] - base[m.x_scale[1], 0]) / m.x_scale[2]
            y = abs(base[m.y_scale[0], 2] - base[m.y_scale[1], 2]) / m.y_scale[2]
            z = abs(base[m.z_scale[0], 1] - base[m.z_scale[1], 1]) / m.z_scale[2]
            size = np.array([x, z, y])
        return (self.weights[:, :, None] * base[self.refs]).sum(axis=1) + self.offsets * size

    def carry(self, values):
        """Per basemesh vertex values carried to this mesh's vertices."""
        return (self.weights[:, :, None] * values[self.refs]).sum(axis=1)


def group_weights(basemesh, names):
    """(n, len(names)) array of basemesh vertex group weights."""
    out = np.zeros((len(basemesh.data.vertices), len(names)))
    index = {basemesh.vertex_groups[n].index: k for k, n in enumerate(names) if n in basemesh.vertex_groups}
    for v in basemesh.data.vertices:
        for g in v.groups:
            k = index.get(g.group)
            if k is not None:
                out[v.index, k] = g.weight
    return out


# ---------------------------------------------------------------- build


def smooth_head(obj):
    """One Catmull-Clark level on the head and each of its shape keys. The open neck edge
    is creased hard so it stays on the body's neck ring."""
    import bmesh
    data = obj.data
    keys = [(k.name, np.array([v.co[:] for v in k.data])) for k in data.shape_keys.key_blocks]
    obj.shape_key_clear()
    bm = bmesh.new()
    bm.from_mesh(data)
    edge_crease = data.attributes.new("crease_edge", "FLOAT", "EDGE")
    vert_crease = data.attributes.new("crease_vert", "FLOAT", "POINT")
    for e in bm.edges:
        if e.is_boundary:
            edge_crease.data[e.index].value = 1.0
            for v in e.verts:
                vert_crease.data[v.index].value = 1.0
    bm.free()
    mod = obj.modifiers.new("subdivide", "SUBSURF")
    mod.levels = mod.render_levels = 1
    mod.use_creases = True
    obj.modifiers.move(len(obj.modifiers) - 1, 0)
    armature = obj.modifiers["Armature"]
    armature.show_viewport = False
    smooth = []
    for name, co in keys:
        data.vertices.foreach_set("co", co.ravel())
        data.update()
        graph = bpy.context.evaluated_depsgraph_get()
        made = bpy.data.meshes.new_from_object(obj.evaluated_get(graph), preserve_all_data_layers=True,
            depsgraph=graph)
        smooth.append((name, made))
    obj.modifiers.remove(mod)
    armature.show_viewport = True
    old = obj.data
    obj.data = smooth[0][1]
    old.name = "unused"
    obj.data.name = obj.name
    for attr in ("crease_edge", "crease_vert"):
        if attr in obj.data.attributes:
            obj.data.attributes.remove(obj.data.attributes[attr])
    obj.data.shade_smooth()
    for name, made in smooth:
        key = obj.shape_key_add(name=name)
        co = np.empty(len(made.vertices) * 3)
        made.vertices.foreach_get("co", co)
        key.data.foreach_set("co", co)
        key.value = 0.0




def build(kind):
    spec = BODIES[kind]
    clear_scene()
    macro = TargetService.get_default_macro_info_dict()
    macro.update(spec["macro"])
    basemesh = HumanService.create_human(scale=0.1, macro_detail_dict=macro)
    style = dict(STYLE)
    for name, weight in spec["style"].items():
        style[name] = style.get(name, 0.0) + weight
    for name, weight in style.items():
        TargetService.load_target(basemesh, target_path(name), weight=weight, name="style_" + name.split("/")[1])
    needed = sorted({t for combo in FEATURES.values() for t in combo})
    for name in needed:
        TargetService.load_target(basemesh, target_path(name), weight=0.0, name="feat_" + name.split("/")[1])
    rig = HumanService.add_builtin_rig(basemesh, "game_engine")

    # Basemesh shapes: the base, each feature pair and the build range.
    base = mix(basemesh)
    keys = basemesh.data.shape_keys.key_blocks
    shapes = {}
    for key_name, combo in FEATURES.items():
        for name, weight in combo.items():
            keys["feat_" + name.split("/")[1]].value = weight
        shapes[key_name] = mix(basemesh)
        for name in combo:
            keys["feat_" + name.split("/")[1]].value = 0.0
    for key_name, value in BUILD.items():
        HumanObjectProperties.set_value("weight", value, entity_reference=basemesh)
        TargetService.reapply_macro_details(basemesh, remove_zero_weight_targets=False)
        shapes[key_name] = mix(basemesh)
    HumanObjectProperties.set_value("weight", spec["macro"]["weight"], entity_reference=basemesh)
    TargetService.reapply_macro_details(basemesh, remove_zero_weight_targets=False)
    assert np.abs(mix(basemesh) - base).max() < 1e-5

    # Fitted pieces: the low-poly proxy body, low-poly eyes and the eyebrow cards.
    pieces = [
        ("body", Fitted(os.path.join(ASSETS, "proxymeshes", spec["proxy"], spec["proxy"] + ".proxy"))),
        ("eyes", Fitted(os.path.join(ASSETS, "eyes", "low-poly", "low-poly.mhclo"))),
        ("brows", Fitted(os.path.join(ASSETS, "eyebrows", spec["brows"], spec["brows"] + ".mhclo"))),
    ]
    bones = [b.name for b in rig.data.bones]
    weights = group_weights(basemesh, bones)

    # One vertex list for all pieces, then faces with a slot each.
    starts, offset = {}, 0
    for name, piece in pieces:
        starts[name] = offset
        offset += len(piece.refs)

    def coords(shape):
        out = []
        for name, piece in pieces:
            co = piece.fit(shape)
            if name == "eyes":
                # Eyeballs a little larger about their centres so they fill the sockets.
                for side in (co[:, 0] > 0, co[:, 0] <= 0):
                    centre = co[side].mean(axis=0)
                    co[side] = centre + (co[side] - centre) * EYEBALL
            out.append(co)
        return np.concatenate(out)

    all_weights = np.concatenate([piece.carry(weights) for _, piece in pieces])
    rest = coords(base)
    faces, slots = [], []
    slot = {name: k for k, name in enumerate(SLOTS)}
    body = dict(pieces)["body"]
    for f in body.faces:
        faces.append(tuple(i + starts["body"] for i in f))
        slots.append(slot["skin"])
    eyes = dict(pieces)["eyes"]
    eye_rest = rest[starts["eyes"]:starts["eyes"] + len(eyes.refs)]
    for f in eyes.faces:
        centre = eye_rest[list(f)].mean(axis=0)
        side = eye_rest[:, 0] > 0 if centre[0] > 0 else eye_rest[:, 0] <= 0
        ball = eye_rest[side].mean(axis=0)
        out = Vector(centre - ball).normalized()
        # MPFB humans face -y before the turn below.
        iris = out.dot(Vector((0, -1, 0))) > math.cos(math.radians(IRIS))
        faces.append(tuple(i + starts["eyes"] for i in f))
        slots.append(slot["iris"] if iris else slot["eye_white"])
    for f in dict(pieces)["brows"].faces:
        faces.append(tuple(i + starts["brows"] for i in f))
        slots.append(slot["hair"])

    # Head mesh: every face from the base of the neck up, plus eyes and brows. The cut sits
    # low so the smoothed head meets the body under a collar.
    cut_z = rig.data.bones["neck_01"].head_local.z - 0.01
    head_faces = [k for k, f in enumerate(faces) if slots[k] != slot["skin"]
        or rest[list(f), 2].mean() > cut_z]
    head_set = set(head_faces)
    body_faces = [k for k in range(len(faces)) if k not in head_set]

    # Turn to face +y (Godot -z) and scale to the seat. Bones get the same transform.
    s = spec["scale"]
    turn = np.array([[-s, 0, 0], [0, -s, 0], [0, 0, s]])
    rig.matrix_world = Matrix(((-s, 0, 0, 0), (0, -s, 0, 0), (0, 0, s, 0), (0, 0, 0, 1)))
    with bpy.context.temp_override(active_object=rig, selected_editable_objects=[rig], selected_objects=[rig]):
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    mats = [outfit.get_material(n) for n in SLOTS]
    keys = list(FEATURES) + list(BUILD)
    shape_coords = {name: coords(shape) @ turn.T for name, shape in shapes.items()}
    rest = rest @ turn.T
    # Lips, ears and scalp areas, carried onto the head for placing hair and beards.
    aux_names = ["lips", "ears", "scalp"]
    aux = np.concatenate([piece.carry(group_weights(basemesh, aux_names)) for _, piece in pieces])

    used = sorted({i for k in head_faces for i in faces[k]})
    remap = {old: new for new, old in enumerate(used)}
    data = bpy.data.meshes.new("Head")
    data.from_pydata(rest[used].tolist(), [], [tuple(remap[i] for i in faces[k]) for k in head_faces])
    for m in mats:
        data.materials.append(m)
    data.polygons.foreach_set("material_index", [slots[k] for k in head_faces])
    data.shade_smooth()
    data.update()
    head = bpy.data.objects.new("Head", data)
    bpy.context.scene.collection.objects.link(head)
    head.parent = rig
    # Skin weights, at most four bones a vertex.
    for bone in bones:
        head.vertex_groups.new(name=bone)
    for new, old in enumerate(used):
        row = all_weights[old]
        top = np.argsort(row)[::-1][:4]
        top = [t for t in top if row[t] > 0.01]
        total = sum(row[t] for t in top)
        for t in top:
            head.vertex_groups[t].add([new], float(row[t] / total), "REPLACE")
    for k, name in enumerate(aux_names):
        group = head.vertex_groups.new(name="aux_" + name)
        for new, old in enumerate(used):
            if aux[old, k] > 0.01:
                group.add([new], float(aux[old, k]), "REPLACE")
    mod = head.modifiers.new("Armature", "ARMATURE")
    mod.object = rig
    head.shape_key_add(name="Basis")
    for key_name in keys:
        # Every key goes on every mesh, even where it moves nothing, so the game can set
        # them by name on any of them.
        key = head.shape_key_add(name=key_name)
        key.data.foreach_set("co", shape_coords[key_name][used].ravel())
        key.value = 0.0
    empty = set(range(len(bones))) - {g.group for v in data.vertices for g in v.groups}
    for k in sorted(empty, reverse=True):
        head.vertex_groups.remove(head.vertex_groups[k])
    smooth_head(head)

    # Body, clothes, hair and the rest on the proxy body and the smoothed head.
    count = len(body.refs)
    source = outfit.Source(dict({"rest": rest[:count]}, **{k: shape_coords[k][:count] for k in keys}),
        body.faces, all_weights[:count])
    body_count = len(body.faces)
    items = outfit.dress(rig, keys, source, body_faces, [k for k in head_faces if k < body_count], head, kind)
    made = [head] + list(items.values())

    for obj in list(bpy.data.objects):
        if obj not in made and obj is not rig:
            bpy.data.objects.remove(obj)
    rig.name = rig.data.name = "Skeleton"
    return rig, made


# ---------------------------------------------------------------- poses


def godot(x, y, z):
    """Godot point in Blender's frame (the glTF export turns it back)."""
    return Vector((x, -z, y))


def update():
    bpy.context.view_layer.update()


def turn(pb, axis, degrees):
    """Turns a pose bone about an armature space axis through its head."""
    m = pb.matrix.copy()
    pivot = m.translation.copy()
    r = Matrix.Rotation(math.radians(degrees), 4, Vector(axis))
    pb.matrix = Matrix.Translation(pivot) @ r @ Matrix.Translation(-pivot) @ m
    update()


def move(pb, delta):
    m = pb.matrix.copy()
    m.translation += Vector(delta)
    pb.matrix = m
    update()


def empty(name, at):
    obj = bpy.data.objects.new(name, None)
    obj.location = at
    bpy.context.scene.collection.objects.link(obj)
    return obj


def ik(rig, bone, target, pole=None, chain=2, pole_angle=-90.0):
    pb = rig.pose.bones[bone]
    c = pb.constraints.new("IK")
    c.target = empty(bone + "_target", target)
    if pole is not None:
        c.pole_target = empty(bone + "_pole", pole)
        c.pole_angle = math.radians(pole_angle)
    c.chain_count = chain
    return c


def bake_constraints(rig):
    """Keeps the constrained pose and removes the constraints and their empties."""
    update()
    order = []
    def walk(bone):
        order.append(bone.name)
        for child in bone.children:
            walk(child)
    for bone in rig.data.bones:
        if bone.parent is None:
            walk(bone)
    saved = {n: rig.pose.bones[n].matrix.copy() for n in order}
    targets = set()
    for pb in rig.pose.bones:
        for c in list(pb.constraints):
            targets.update(o for o in (getattr(c, "target", None), getattr(c, "pole_target", None)) if o)
            pb.constraints.remove(c)
    for name in order:
        rig.pose.bones[name].matrix = saved[name]
        update()
    for obj in targets:
        bpy.data.objects.remove(obj)


def frame(a, b):
    """Rotation matrix with columns along `a`, `b` made square to it, and their cross."""
    a = Vector(a).normalized()
    b = (Vector(b) - a * Vector(b).dot(a)).normalized()
    return Matrix((a, b, a.cross(b))).transposed()


def rest_matrix(rig, name):
    return rig.data.bones[name].matrix_local.copy()


def hand_frame(rig, s, rest):
    """Hand direction (wrist to middle knuckle) and across (index to pinky knuckle)."""
    get = (lambda n: rest_matrix(rig, n).translation) if rest else (lambda n: joint(rig, n))
    return get("middle_01" + s) - get("hand" + s), get("pinky_01" + s) - get("index_01" + s)


def grip(rig, side, point, forward, down):
    """Turns a hand so the fingers run along `forward` with the palm towards `down`, and
    returns how far its palm is from `point`."""
    s = "_l" if side < 0 else "_r"
    hand = rig.pose.bones["hand" + s]
    forward = Vector(forward).normalized()
    down = (Vector(down) - forward * Vector(down).dot(forward)).normalized()
    across = forward.cross(down) * (-side)
    turn_to = frame(forward, across) @ frame(*hand_frame(rig, s, True)).inverted()
    m = turn_to.to_4x4() @ rest_matrix(rig, "hand" + s)
    m.translation = hand.matrix.translation
    hand.matrix = m
    update()
    # Palm centre sits between the wrist and the middle knuckle, a little palm side.
    palm = joint(rig, "hand" + s).lerp(joint(rig, "middle_01" + s), 0.7) + down * 0.02
    return point - palm


def palm(rig, side, down):
    """Palm centre: between the wrist and the middle knuckle, a little to the palm side."""
    s = "_l" if side < 0 else "_r"
    return joint(rig, "hand" + s).lerp(joint(rig, "middle_01" + s), 0.7) + Vector(down).normalized() * 0.02


def close_hand(rig, side, down):
    """Loose grip: fingers drawn together and curled, the thumb wrapped round the front."""
    s = "_l" if side < 0 else "_r"
    n = Vector(down).normalized()

    def flat(v):
        return (v - n * v.dot(n)).normalized()

    mid = flat(joint(rig, "middle_02" + s) - joint(rig, "middle_01" + s))
    for finger in ("index", "ring", "pinky"):
        d = flat(joint(rig, finger + "_02" + s) - joint(rig, finger + "_01" + s))
        angle = math.degrees(math.atan2(n.dot(d.cross(mid)), d.dot(mid)))
        turn(rig.pose.bones[finger + "_01" + s], n, angle * 0.8)
    for finger, bends in (("index", (52.0, 66.0, 42.0)), ("middle", (58.0, 68.0, 42.0)),
            ("ring", (62.0, 68.0, 42.0)), ("pinky", (66.0, 66.0, 42.0))):
        d = flat(joint(rig, finger + "_02" + s) - joint(rig, finger + "_01" + s))
        hinge = d.cross(n).normalized()
        for k, a in enumerate(bends):
            turn(rig.pose.bones["%s_0%d%s" % (finger, k + 1, s)], hinge, a)
    # Thumb tip onto the side of the curled index finger.
    index = joint(rig, "index_02" + s).lerp(joint(rig, "index_03" + s), 0.4)
    middle = joint(rig, "middle_02" + s).lerp(joint(rig, "middle_03" + s), 0.4)
    ahead = flat(joint(rig, "middle_01" + s) - joint(rig, "hand" + s))
    for name in ("thumb_01", "thumb_02", "thumb_03"):
        rig.pose.bones[name + s].lock_ik_y = True
    ik(rig, "thumb_03" + s, index.lerp(middle, 0.35) + ahead * 0.012, chain=3)
    bake_constraints(rig)


def reach(rig, side, point, forward, down, pole):
    """Arm IK so the palm lands on `point`, then the grip."""
    s = "_l" if side < 0 else "_r"
    for _ in range(4):
        error = grip(rig, side, point, forward, down)
        ik(rig, "lowerarm" + s, joint(rig, "hand" + s) + error, pole)
        bake_constraints(rig)
    error = grip(rig, side, point, forward, down)
    close_hand(rig, side, down)
    return error.length


def plant(rig, s):
    """Foot back to its rest angle, flat on the floor."""
    foot = rig.pose.bones["foot" + s]
    m = rest_matrix(rig, "foot" + s)
    m.translation = foot.matrix.translation
    foot.matrix = m
    rig.pose.bones["ball" + s].matrix_basis = Matrix()
    update()


def keyframe(rig, name):
    action = bpy.data.actions.new(name)
    action.use_fake_user = True
    rig.animation_data_create()
    rig.animation_data.action = action
    for pb in rig.pose.bones:
        pb.rotation_mode = "QUATERNION"
        for path in ("location", "rotation_quaternion", "scale"):
            pb.keyframe_insert(path, frame=1, group=pb.name)
    # Unassigned again, or the next pose is evaluated on top of this action.
    rig.animation_data.action = None
    return action


def reset_pose(rig):
    for pb in rig.pose.bones:
        pb.matrix_basis = Matrix()
    update()


def joint(rig, name):
    return rig.pose.bones[name].matrix.translation.copy()


# Seated in the TruckArt/Operator frame: hips on the cushion, feet on the floor plate.
HIPS = (0.0, 0.50, 0.20)
ANKLE = (0.15, 0.375, -0.47)
# Palm centres from each shoulder joint (Blender frame, x inwards): seated 3 cm in, 16 cm
# down and forward until the shoulder to palm distance is 88% of the arm's length (elbows
# bent about 130 degrees); standing 30 cm forward at waist height. Milestone 3 moves them
# with IK.
SEATED_REACH = (0.03, 0.88, -0.16)
STANDING_REACH = (0.03, 0.30)


def arm_length(rig, s):
    bones = rig.data.bones
    hand = bones["hand" + s].head_local.lerp(bones["middle_01" + s].head_local, 0.7)
    return bones["upperarm" + s].length + bones["lowerarm" + s].length + (hand - bones["hand" + s].head_local).length


def blender_to_godot(p):
    return Vector((p.x, p.z, -p.y))


def hand_report(rig, name, downs):
    out = []
    for side, s in ((-1.0, "_l"), (1.0, "_r")):
        p = blender_to_godot(palm(rig, side, downs[s]))
        upper = joint(rig, "lowerarm" + s) - joint(rig, "upperarm" + s)
        lower = joint(rig, "hand" + s) - joint(rig, "lowerarm" + s)
        bend = 180.0 - math.degrees(upper.angle(lower))
        out.append("%s palm (%.3f, %.3f, %.3f) elbow %.0f deg" % (s[1], p.x, p.y, p.z, bend))
    return name + ": " + ", ".join(out)


def arms(rig, reach_to, forward, down):
    """Both hands to their targets (functions of the shoulder joint) in the loose grip."""
    errors, downs = {}, {}
    for side, s in ((-1.0, "_l"), (1.0, "_r")):
        shoulder = joint(rig, "upperarm" + s)
        point = reach_to(shoulder, side)
        pole = shoulder + Vector((side * 0.35, -0.25, -0.45))
        downs[s] = down(side)
        errors[s[1]] = reach(rig, side, point, forward(side), downs[s], pole)
    return errors, downs


def pose_seated(rig, lean):
    reset_pose(rig)
    pb = rig.pose.bones
    hips = (joint(rig, "thigh_l") + joint(rig, "thigh_r")) * 0.5
    move(pb["pelvis"], godot(*HIPS) - hips)
    # Pelvis rolled back on the cushion and the back upright against the seat, leaning
    # back by `lean` degrees; head level and looking ahead.
    turn(pb["pelvis"], (1, 0, 0), 12.0)
    for name in ("spine_01", "spine_02", "spine_03"):
        turn(pb[name], (1, 0, 0), -(12.0 - lean) / 3.0)
    turn(pb["neck_01"], (1, 0, 0), -lean * 0.4)
    turn(pb["head"], (1, 0, 0), -lean * 0.6)
    # Shoulders a little forward towards the controls.
    turn(pb["clavicle_l"], (0, 0, 1), -9.0)
    turn(pb["clavicle_r"], (0, 0, 1), 9.0)

    for side in (-1.0, 1.0):
        s = "_l" if side < 0 else "_r"
        ik(rig, "calf" + s, godot(side * ANKLE[0], ANKLE[1], ANKLE[2]), godot(side * 0.35, 1.4, -0.6))
    bake_constraints(rig)
    plant(rig, "_l")
    plant(rig, "_r")

    def to(shoulder, side):
        x, share, d = SEATED_REACH
        span = share * arm_length(rig, "_l" if side < 0 else "_r")
        return shoulder + Vector((-side * x, math.sqrt(span * span - x * x - d * d), d))
    errors, downs = arms(rig, to, lambda side: Vector((-side * 0.25, 1.0, -0.12)),
        lambda side: Vector((-side * 0.5, 0.0, -1.0)))
    print(hand_report(rig, "seated", downs))
    return errors


def pose_standing(rig):
    reset_pose(rig)
    pb = rig.pose.bones
    turn(pb["spine_02"], (1, 0, 0), -3.0)
    turn(pb["neck_01"], (1, 0, 0), 3.0)
    waist = joint(rig, "spine_02").z + 0.02

    def to(shoulder, side):
        x, f = STANDING_REACH
        return Vector((shoulder.x - side * x, shoulder.y + f, waist))
    errors, downs = arms(rig, to, lambda side: Vector((-side * 0.2, 1.0, -0.15)),
        lambda side: Vector((-side * 0.5, 0.0, -1.0)))
    print(hand_report(rig, "standing", downs))
    return errors


# ---------------------------------------------------------------- export


def triangles(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


BODY_ITEMS = ("Body", "Head", "Shirt", "Trousers", "Boots", "Vest")


def export(kind):
    rig, meshes = build(kind)
    for pb in rig.pose.bones:
        pb.rotation_mode = "QUATERNION"
    seated = pose_seated(rig, BODIES[kind]["lean"])
    keyframe(rig, "seated")
    standing = pose_standing(rig)
    keyframe(rig, "standing")
    reset_pose(rig)
    counts = {}
    for obj in meshes:
        counts[obj.name] = triangles(obj)
        keys = [k.name for k in obj.data.shape_keys.key_blocks[1:]]
        print("%s %-12s %5d triangles, %d bones, surfaces %s, %d keys" % (kind, obj.name, counts[obj.name],
            len(obj.vertex_groups), " ".join(m.name for m in obj.data.materials), len(keys)))
    hair = max(v for k, v in counts.items() if k.startswith("Hair_"))
    print("%s outfit body, head, clothes and the largest hair: %d triangles" % (kind,
        sum(counts[k] for k in BODY_ITEMS) + hair))
    print("%s reach error seated %s standing %s" % (kind, {k: round(v, 3) for k, v in seated.items()},
        {k: round(v, 3) for k, v in standing.items()}))
    if "check" in ARGS:
        check(rig, {o.name: o for o in meshes})
    out = os.path.join(MODELS, "operator_%s.glb" % kind)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, export_apply=False,
        export_texcoords=False, export_normals=True, export_tangents=False, export_cameras=False,
        export_lights=False, use_selection=False, export_skins=True, export_morph=True,
        export_morph_normal=True, export_animations=True, export_animation_mode="ACTIONS",
        export_force_sampling=True, export_def_bones=False, export_rest_position_armature=True,
        export_vertex_color="NONE")
    print("wrote", out)


# ---------------------------------------------------------------- poke-through check


def evaluated(obj):
    graph = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(graph)
    mesh = ev.to_mesh()
    co = np.array([v.co[:] for v in mesh.vertices])
    normals = np.array([v.normal[:] for v in mesh.vertices])
    polys = [tuple(p.vertices) for p in mesh.polygons]
    ev.to_mesh_clear()
    return co, normals, polys


def under(bvh, co, normals, reach=0.04):
    """True where a ray out along the vertex normal leaves through the outer mesh from
    inside (the vertex is under it). It passes through a thin shell's inside face first."""
    out = np.zeros(len(co), dtype=bool)
    for k in range(len(co)):
        d = Vector(normals[k])
        if d.length < 1e-6:
            continue
        p, left = Vector(co[k]) + d * 1e-4, reach
        for _ in range(3):
            hit = bvh.ray_cast(p, d, left)
            if hit[0] is None:
                break
            if hit[1].dot(d) > 0.0:
                out[k] = True
                break
            left -= hit[3]
            p = hit[0] + d * 1e-4
    return out


def inside_depth(bvh, co, reach=0.02):
    """How far each point is behind the nearest surface (0 if in front or far)."""
    out = np.zeros(len(co))
    for k, p in enumerate(co):
        hit = bvh.find_nearest(Vector(p), reach)
        if hit[0] is not None:
            out[k] = max(0.0, -(Vector(p) - hit[0]).dot(hit[1]))
    return out


def set_state(rig, meshes, action, keys, hat):
    rig.animation_data_create()
    rig.animation_data.action = bpy.data.actions[action] if action else None
    if action is None:
        reset_pose(rig)
    bpy.context.scene.frame_set(1)
    for obj in meshes.values():
        for k in obj.data.shape_keys.key_blocks[1:]:
            k.value = 1.0 if (k.name == "under_hat" and hat) else keys.get(k.name, 0.0)
    update()


def check(rig, meshes):
    """For each layer pair, finds the inner vertices that sit under the outer layer at rest
    and counts those that come out from under it in either pose, at the extremes of the
    build and face keys. Also counts sleeves inside the vest and hair inside the collar."""
    from mathutils.bvhtree import BVHTree
    pairs = [("Trousers", "Shirt", False), ("Vest", "Shirt", False), ("Vest", "Trousers", False),
        ("Boots", "Trousers", False), ("Shirt", "Body", False)]
    for name in meshes:
        if name.startswith("Hair_"):
            pairs += [(name, "Head", False), ("HardHat", name, True), ("Cap", name, True)]
    pairs += [("HardHat", "Head", True), ("Cap", "Head", True)]
    for name in ("Stubble", "Beard_Short", "Moustache"):
        if name in meshes:
            pairs.append((name, "Head", False))
    clashes = [("Vest", "Shirt"), ("Shirt", "Hair_Long"), ("Vest", "Hair_Long"), ("Shirt", "Hair_Bob"),
        ("Vest", "Hair_Bob"), ("Shirt", "Hair_TiedBack"), ("Vest", "Hair_TiedBack")]
    states = [(None, {})]
    for action in ("seated", "standing"):
        for keys in ({}, {"build_slim": 1.0}, {"build_heavy": 1.0},
                {"face_wide": 1.0, "jaw_wide": 1.0, "cheeks_full": 1.0, "build_heavy": 1.0},
                {"face_narrow": 1.0, "jaw_narrow": 1.0, "cheeks_hollow": 1.0, "build_slim": 1.0}):
            states.append((action, keys))
    covered, rest, results = {}, {}, {}
    for action, keys in states:
        cache = {}
        for hat in (False, True):
            set_state(rig, meshes, action, keys, hat)
            for name in meshes:
                cache[name, hat] = evaluated(meshes[name])
        for outer, inner, hat in pairs:
            o_co, _, o_polys = cache[outer, hat]
            i_co, i_n, _ = cache[inner, hat]
            bvh = BVHTree.FromPolygons(o_co.tolist(), o_polys)
            if action is None:
                covered[outer, inner] = np.where(under(bvh, i_co, i_n))[0]
                rest[inner] = i_co
                continue
            idx = covered[outer, inner]
            ok = under(bvh, i_co[idx], i_n[idx], 0.06)
            bad = idx[~ok]
            row = results.setdefault((outer, inner), [0, len(idx), ""])
            if len(bad) > row[0]:
                row[0] = len(bad)
                row[2] = "e.g. rest %s, %s %s" % (np.round(rest[inner][bad[0]], 3), action, keys)
        for outer, inner in clashes:
            if action is None:
                continue
            o_co, _, o_polys = cache[outer, False]
            i_co, _, _ = cache[inner, False]
            bvh = BVHTree.FromPolygons(o_co.tolist(), o_polys)
            depth = inside_depth(bvh, i_co)
            if inner == "Shirt":
                # Sleeves only (in the rest A-pose they hang clear of the body).
                r = rest["Shirt"]
                depth[(np.abs(r[:, 0]) < 0.2) | (r[:, 2] > 1.15)] = 0.0
            bad = np.where(depth > 0.002)[0]
            row = results.setdefault(("clash " + outer, inner), [0, 0, ""])
            if len(bad) > row[0]:
                row[0] = len(bad)
                worst = bad[np.argmax(depth[bad])]
                row[2] = "%.1f mm, rest %s, %s %s" % (depth[worst] * 1000.0, np.round(rest.get(inner,
                    cache[inner, False][0])[worst], 3), action, keys)
    set_state(rig, meshes, "seated", {}, False)
    co, _, _ = evaluated(meshes["Shirt"])
    for side, s in ((-1.0, "_l"), (1.0, "_r")):
        p = palm(rig, side, Vector((-side * 0.5, 0.0, -1.0)))
        chest = co[(np.abs(co[:, 0]) < 0.06) & (co[:, 2] > p.z) & (co[:, 2] < p.z + 0.3)][:, 1].max()
        print("CHECK seated %s palm %.3f m in front of the shirt front, %.3f m below the shoulder joint" % (
            s[1], p.y - chest, joint(rig, "upperarm" + s).z - p.z))
    for (outer, inner), (count, total, where) in sorted(results.items()):
        print("CHECK %-14s over %-14s %4d of %5d out %s" % (outer, inner, count, total, where))
    set_state(rig, meshes, None, {}, False)


# ---------------------------------------------------------------- preview


def load_operator(kind, at, action=None, keys=None, show=BODY_ITEMS, tints=None):
    """Imports an exported glb, moved by `at` (Godot frame), posed, with shape keys set and
    only the items in `show` rendered. Hair goes flat under a hat."""
    before = set(bpy.data.objects)
    actions = set(bpy.data.actions)
    bpy.ops.import_scene.gltf(filepath=os.path.join(MODELS, "operator_%s.glb" % kind))
    new = [o for o in bpy.data.objects if o not in before]
    imported = {a.name.split(".")[0].split("_")[0]: a for a in bpy.data.actions if a not in actions}
    rig = next(o for o in new if o.type == "ARMATURE")
    hat = any(h in show for h in ("HardHat", "Cap"))
    for obj in new:
        if obj.type == "MESH" and obj.name.split(".")[0] not in show:
            obj.hide_render = True
    rig.location = godot(*at)
    rig.animation_data_create()
    rig.animation_data.action = imported.get(action) if action else None
    if action is None:
        rig.animation_data.action = None
        reset_pose(rig)
    for obj in new:
        if obj.type == "MESH" and obj.data.shape_keys:
            for k in obj.data.shape_keys.key_blocks[1:]:
                k.value = 1.0 if (k.name == "under_hat" and hat) else (keys or {}).get(k.name, 0.0)
        if obj.type == "MESH" and tints:
            for slot in obj.material_slots:
                base = slot.material.name.split(".")[0]
                if base in tints:
                    made = slot.material.copy()
                    made.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = outfit.srgb(tints[base])
                    slot.material = made
    return rig


def stage(width, height, samples=48):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.render.resolution_x = width
    scene.render.resolution_y = height
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 10
    scene.view_settings.view_transform = "AgX"
    world = bpy.data.worlds.new("world")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.55, 0.6, 0.68, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.6
    scene.world = world
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 3.5
    sun.angle = math.radians(8)
    obj = bpy.data.objects.new("sun", sun)
    obj.rotation_euler = (math.radians(50), 0.0, math.radians(150))
    scene.collection.objects.link(obj)
    floor = bpy.data.meshes.new("floor")
    floor.from_pydata([(-20, -20, 0), (20, -20, 0), (20, 20, 0), (-20, 20, 0)], [], [(0, 1, 2, 3)])
    floor.materials.append(material("floor", "8A8C86", 0.8))
    scene.collection.objects.link(bpy.data.objects.new("floor", floor))


def camera(at, look, lens=50.0):
    cam = bpy.data.cameras.new("cam")
    cam.lens = lens
    obj = bpy.data.objects.new("cam", cam)
    obj.location = at
    obj.rotation_euler = (Vector(look) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.scene.camera = obj
    return obj


def shot(name):
    out = os.path.join(PREVIEWS, "operator-%s.png" % name)
    bpy.context.scene.render.filepath = out
    bpy.ops.render.render(write_still=True)
    print("rendered", out)


def stand_in_seat(at):
    """Seat block and red markers at the wheel knob and lever points, for the seated shots."""
    seat_mat = material("seat", "26272B", 0.5)
    mark = material("mark", "E0301E", 0.4)
    for centre, size in (((0.0, 0.40, 0.08), (0.48, 0.08, 0.50)), ((0.0, 0.66, 0.40), (0.48, 0.50, 0.12)),
            ((0.0, 0.31, -0.45), (0.80, 0.03, 0.50))):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=godot(*(Vector(centre) + Vector(at))))
        obj = bpy.context.active_object
        obj.scale = (size[0], size[2], size[1])
        obj.data.materials.append(seat_mat)
    for point in ((-0.124, 0.66, -0.40), (0.27, 0.655, -0.49)):
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.022, location=godot(*(Vector(point) + Vector(at))))
        bpy.context.active_object.data.materials.append(mark)


WORK = ("Body", "Head", "Shirt", "Trousers", "Boots")
# Four looks per body: items, shape keys and colours (as the game's choices).
LOOKS = {
    "man": [
        (WORK + ("Vest", "Hair_Short", "Stubble"), {}, {"hair": "553728", "skin": "D6A078", "stubble": "AA7E62"}),
        (WORK + ("Vest", "Hair_Cropped", "Beard_Short", "HardHat"), {"build_heavy": 1.0, "face_wide": 0.6},
            {"hair": "292522", "skin": "905A3E", "workwear": "9D5541", "trousers": "3A3F45", "vest": "F58432"}),
        (WORK + ("Hair_Shaved", "Moustache", "Cap", "Glasses"), {"build_slim": 1.0, "face_narrow": 0.6},
            {"hair": "B3A9A0", "skin": "EAC1A3", "workwear": "555F43", "hat": "34465B", "stubble": "D3BAA6"}),
        (WORK + ("Vest", "Hair_Long", "Glasses"), {"jaw_wide": 0.6, "nose_large": 0.6},
            {"hair": "BD8B50", "skin": "B97E57", "workwear": "37393E"}),
    ],
    "woman": [
        (WORK + ("Vest", "Hair_Bob"), {}, {"hair": "553728", "skin": "D6A078"}),
        (WORK + ("Vest", "Hair_TiedBack", "HardHat"), {"build_heavy": 1.0, "cheeks_full": 0.6},
            {"hair": "292522", "skin": "573527", "workwear": "9D5541", "vest": "F58432"}),
        (WORK + ("Hair_Long", "Cap", "Glasses"), {"build_slim": 1.0, "jaw_narrow": 0.6},
            {"hair": "BD8B50", "skin": "EAC1A3", "workwear": "555F43", "hat": "9D5541"}),
        (WORK + ("Vest", "Hair_Short", "Glasses"), {"face_wide": 0.5},
            {"hair": "B3A9A0", "skin": "B97E57", "workwear": "37393E"}),
    ],
}


def preview():
    os.makedirs(PREVIEWS, exist_ok=True)
    kinds = [k for k in ("man", "woman") if k in ARGS] or ["man", "woman"]
    # Four looks per body, seated and standing, front and three-quarter.
    for kind in kinds:
        for action in ("seated", "standing"):
            clear_scene()
            stage(1600, 900, 32)
            for k, (show, keys, tints) in enumerate(LOOKS[kind]):
                x = (k - 1.5) * 0.9
                load_operator(kind, (x, 0.0, 0.0), action, keys, show, tints)
                if action == "seated":
                    stand_in_seat((x, 0.0, 0.0))
            y = 0.75 if action == "seated" else 0.85
            camera(godot(0.0, y + 0.15, -5.4), godot(0.0, y, 0.0), 50)
            shot("%s-%s-front" % (kind, action))
            camera(godot(-3.2, y + 0.9, -4.4), godot(0.0, y, -0.1), 50)
            shot("%s-%s-threequarter" % (kind, action))
        # Seated from the side, and the hands.
        clear_scene()
        stage(1200, 900, 32)
        show, keys, tints = LOOKS[kind][0]
        load_operator(kind, (0.0, 0.0, 0.0), "seated", keys, show, tints)
        stand_in_seat((0.0, 0.0, 0.0))
        camera(godot(2.2, 0.9, -0.1), godot(0.0, 0.8, -0.05), 50)
        shot("%s-seated-side" % kind)
        camera(godot(-0.35, 1.05, -0.95), godot(0.0, 0.8, -0.35), 55)
        shot("%s-seated-hands" % kind)
        # Every hair style close up, bare and under the hard hat and the cap, front and back.
        for hat in ("", "HardHat", "Cap"):
            clear_scene()
            stage(1800, 560, 32)
            for k, style in enumerate(outfit.HAIR_STYLES):
                show = WORK + ("Vest", "Hair_" + style) + ((hat,) if hat else ())
                load_operator(kind, ((2.5 - k) * 0.40, 0.0, 0.0), None, {}, show, {"hair": "553728",
                    "stubble": "B08670"})
            top = 1.33 if kind == "man" else 1.29
            camera(godot(-0.5, top + 0.2, -3.3), godot(0.0, top - 0.03, 0.0), 50)
            shot("%s-hair%s" % (kind, "-" + hat.lower() if hat else ""))
            if not hat:
                camera(godot(0.7, top + 0.3, 3.3), godot(0.0, top - 0.03, 0.0), 50)
                shot("%s-hair-back" % kind)
        if kind == "man":
            clear_scene()
            stage(1400, 700, 32)
            for k, extra in enumerate((("Hair_Short", "Stubble"), ("Hair_Cropped", "Beard_Short"),
                    ("Hair_Short", "Moustache", "Glasses"))):
                load_operator(kind, ((1 - k) * 0.42, 0.0, 0.0), None, {}, WORK + extra, {"hair": "553728",
                    "stubble": "B08670"})
            camera(godot(-0.9, 1.40, -2.4), godot(0.0, 1.30, 0.0), 75)
            shot("man-faces")


def main():
    kinds = [k for k in ("man", "woman") if k in ARGS]
    if not kinds and "preview" not in ARGS:
        kinds = ["man", "woman"]
    for kind in kinds:
        export(kind)
    if "preview" in ARGS:
        preview()


if __name__ == "__main__":
    main()
