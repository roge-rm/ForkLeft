"""Hair, facial hair, headwear and workwear for the operator bodies. operator.py calls `dress`.

Clothes are shells offset out from the low-poly body along its normals, so they carry the
body's skin weights and every shape key, and stay layered in any pose: shirt 10 mm, trousers
13 mm (over the shirt hem), boots 22 mm, vest 24 mm. Body faces under them are dropped.
Hair, hats and glasses are built round the head from rays cast at it, once per shape key,
and are skinned to the head bone. Beards are thin shells offset from the head mesh.

Frame: Blender, after operator.py's turn: x is the character's right, +y forward, z up.
Lengths are metres in that frame.
"""

import math

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

# Material name -> colour, roughness, specular. The game tints these by name.
MATERIALS = {
    "skin": ("EAC1A3", 0.62, 0.5),
    "eye_white": ("F2EEE6", 0.3, 0.5),
    "iris": ("2A211C", 0.15, 0.5),
    "hair": ("292522", 0.85, 0.15),
    "stubble": ("B89A88", 0.9, 0.1),
    "workwear": ("34465B", 0.85, 0.2),
    "trousers": ("222C38", 0.85, 0.2),
    "vest": ("DCD346", 0.7, 0.3),
    "reflective": ("CDD0CE", 0.35, 0.6),
    "boots": ("2D302F", 0.6, 0.3),
    "hat": ("E3B02B", 0.45, 0.5),
    "glasses": ("2B2A28", 0.4, 0.5),
}

HAIR_STYLES = ("Short", "Cropped", "TiedBack", "Shaved", "Long", "Bob")
# Hair is flattened to this under a hat (the `under_hat` shape key).
FLAT = 0.004


def srgb(hex_colour):
    out = []
    for i in (0, 2, 4):
        c = int(hex_colour[i:i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return out + [1.0]


def get_material(name):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    colour, roughness, specular = MATERIALS[name]
    made = bpy.data.materials.new(name)
    made.use_nodes = True
    shader = made.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = srgb(colour)
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Specular IOR Level"].default_value = specular
    return made


def smoothstep(x):
    x = np.clip(x, 0.0, 1.0)
    return x * x * (3.0 - 2.0 * x)


# ---------------------------------------------------------------- shells


def triangles_of(faces):
    tris = []
    for f in faces:
        for k in range(1, len(f) - 1):
            tris.append((f[0], f[k], f[k + 1]))
    return np.array(tris, dtype=int)


def vertex_normals(co, tris):
    a, b, c = co[tris[:, 0]], co[tris[:, 1]], co[tris[:, 2]]
    fn = np.cross(b - a, c - a)
    n = np.zeros_like(co)
    for k in range(3):
        np.add.at(n, tris[:, k], fn)
    length = np.linalg.norm(n, axis=1, keepdims=True)
    return n / np.maximum(length, 1e-12)


class Source:
    """A mesh the shells are offset from: positions per shape, faces and skin weights."""

    def __init__(self, shapes, faces, weights):
        self.shapes = shapes
        self.faces = [tuple(f) for f in faces]
        self.weights = weights
        tris = triangles_of(self.faces)
        self.normals = {k: vertex_normals(v, tris) for k, v in shapes.items()}


class Shell:
    """Vertices as weighted mixes of source vertices plus an offset along the source normal,
    so cutting faces and per shape positions stay exact."""

    def __init__(self, source):
        self.source = source
        self.combos = []
        self.offsets = []
        self.faces = []
        self.tags = []

    def add(self, combo, offset):
        self.combos.append(combo)
        self.offsets.append(offset)
        return len(self.combos) - 1

    @staticmethod
    def region(source, faces, offset, tag):
        shell = Shell(source)
        index = {}
        for f in faces:
            out = []
            for v in source.faces[f]:
                if v not in index:
                    index[v] = shell.add({v: 1.0}, offset)
                out.append(index[v])
            shell.faces.append(out)
            shell.tags.append(tag)
        return shell

    def packed(self):
        k = max(len(c) for c in self.combos)
        idx = np.zeros((len(self.combos), k), dtype=int)
        w = np.zeros((len(self.combos), k))
        for i, c in enumerate(self.combos):
            for j, (s, x) in enumerate(c.items()):
                idx[i, j] = s
                w[i, j] = x
        return idx, w

    def values(self, per_source):
        idx, w = self.packed()
        v = np.asarray(per_source)[idx]
        return (v * (w if v.ndim == 2 else w[:, :, None])).sum(axis=1)

    def positions(self, shape):
        idx, w = self.packed()
        p = (self.source.shapes[shape][idx] * w[:, :, None]).sum(axis=1)
        n = (self.source.normals[shape][idx] * w[:, :, None]).sum(axis=1)
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
        return p + n * np.array(self.offsets)[:, None]

    def weights(self):
        return self.values(self.source.weights)

    def clip(self, field, keep_negative=False):
        """Cuts faces along field = 0 (field given per source vertex). Keeps the positive
        side, or both sides with the negative faces' tags marked `keep_negative`."""
        fv = list(self.values(field))
        cache = {}

        def mid(a, b):
            key = (min(a, b), max(a, b))
            if key not in cache:
                t = fv[a] / (fv[a] - fv[b])
                combo = {}
                for s, x in self.combos[a].items():
                    combo[s] = combo.get(s, 0.0) + x * (1.0 - t)
                for s, x in self.combos[b].items():
                    combo[s] = combo.get(s, 0.0) + x * t
                combo = {s: x for s, x in combo.items() if x > 1e-6}
                offset = self.offsets[a] * (1.0 - t) + self.offsets[b] * t
                cache[key] = self.add(combo, offset)
                fv.append(0.0)
            return cache[key]

        faces, tags, sides = [], [], []
        for f, tag in zip(self.faces, self.tags):
            vals = [fv[v] for v in f]
            if min(vals) >= 0.0:
                faces.append(f), tags.append(tag), sides.append(True)
                continue
            if max(vals) < 0.0:
                if keep_negative:
                    faces.append(f), tags.append(tag), sides.append(False)
                continue
            pos, neg = [], []
            for k in range(len(f)):
                a, b = f[k], f[(k + 1) % len(f)]
                (pos if fv[a] >= 0.0 else neg).append(a)
                if (fv[a] >= 0.0) != (fv[b] >= 0.0):
                    m = mid(a, b)
                    pos.append(m)
                    neg.append(m)
            if len(pos) >= 3:
                faces.append(pos), tags.append(tag), sides.append(True)
            if keep_negative and len(neg) >= 3:
                faces.append(neg), tags.append(tag), sides.append(False)
        self.faces, self.tags = faces, tags
        return sides

    def boundary(self):
        directed = set()
        for f in self.faces:
            for k in range(len(f)):
                directed.add((f[k], f[(k + 1) % len(f)]))
        return [(a, b) for a, b in directed if (b, a) not in directed], directed

    def hem(self, inner):
        """Turns every open edge in to `inner` (an offset under the source surface), so you
        can't see into the gap between the shell and the body."""
        edges, _ = self.boundary()
        tag_of = {}
        for f, tag in zip(self.faces, self.tags):
            for k in range(len(f)):
                tag_of[(f[k], f[(k + 1) % len(f)])] = tag
        down = {}
        for a, b in edges:
            for v in (a, b):
                if v not in down:
                    down[v] = self.add(dict(self.combos[v]), inner)
            self.faces.append([b, a, down[a], down[b]])
            self.tags.append(tag_of[(a, b)])


# ---------------------------------------------------------------- objects


def make_object(name, rig, keys, shapes, faces, tags, weights=None, extra_keys=None):
    """A skinned mesh with one shape key per name in `keys` (plus `extra_keys`).
    `shapes` maps "rest" and each key name to an (n, 3) array; `weights` is (n, bones)
    in rig bone order, or None for the head bone alone."""
    bones = [b.name for b in rig.data.bones]
    # Drop vertices no face uses.
    used = sorted({v for f in faces for v in f})
    remap = {old: new for new, old in enumerate(used)}
    faces = [[remap[v] for v in f] for f in faces]
    shapes = {k: np.asarray(v)[used] for k, v in shapes.items()}
    if weights is not None:
        weights = np.asarray(weights)[used]
    rest = shapes["rest"]
    data = bpy.data.meshes.new(name)
    data.from_pydata(rest.tolist(), [], [tuple(f) for f in faces])
    names = [t for t in MATERIALS if t in set(tags)]
    for t in names:
        data.materials.append(get_material(t))
    data.polygons.foreach_set("material_index", [names.index(t) for t in tags])
    data.shade_smooth()
    data.update()
    obj = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = rig
    if weights is None:
        weights = np.zeros((len(rest), len(bones)))
        weights[:, bones.index("head")] = 1.0
    for bone in bones:
        obj.vertex_groups.new(name=bone)
    for v, row in enumerate(weights):
        top = [t for t in np.argsort(row)[::-1][:4] if row[t] > 0.01]
        total = sum(row[t] for t in top)
        for t in top:
            obj.vertex_groups[t].add([v], float(row[t] / total), "REPLACE")
    used = {g.group for v in data.vertices for g in v.groups}
    for k in sorted(set(range(len(bones))) - used, reverse=True):
        obj.vertex_groups.remove(obj.vertex_groups[k])
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = rig
    obj.shape_key_add(name="Basis")
    for key_name in list(keys) + list(extra_keys or []):
        key = obj.shape_key_add(name=key_name)
        key.data.foreach_set("co", np.asarray(shapes[key_name]).ravel())
        key.value = 0.0
    return obj


def shell_object(name, rig, keys, shell, extra=None):
    shapes = {k: shell.positions(k) for k in ["rest"] + list(keys)}
    return make_object(name, rig, keys, shapes, shell.faces, shell.tags, shell.weights())


# ---------------------------------------------------------------- clothes


def bone_head(rig, name):
    return np.array(rig.data.bones[name].head_local)


def bone_tail(rig, name):
    return np.array(rig.data.bones[name].tail_local)


def body_clothes(rig, keys, body, body_faces, head_faces):
    """Shirt, trousers, boots and vest from the body proxy, and the Body mesh that is left
    (hands and a plug at the neck seam)."""
    bones = [b.name for b in rig.data.bones]
    rest = body.shapes["rest"]
    x, y, z = rest[:, 0], rest[:, 1], rest[:, 2]

    def group(test):
        cols = [k for k, b in enumerate(bones) if test(b)]
        return body.weights[:, cols].sum(axis=1)

    arm = group(lambda b: b.split("_")[0] in ("upperarm", "lowerarm", "hand", "thumb", "index", "middle",
        "ring", "pinky"))
    leg = group(lambda b: b.split("_")[0] in ("thigh", "calf", "foot", "ball"))
    torso = 1.0 - arm - leg
    kind = np.argmax(np.stack([torso, arm, leg], axis=1), axis=1)
    upper = group(lambda b: b.startswith("upperarm"))

    waist = bone_head(rig, "spine_01")[2]
    clavicle = bone_head(rig, "clavicle_l")[2]
    neck = bone_head(rig, "neck_01")
    ankle = bone_head(rig, "foot_l")[2]
    boot_top = ankle + 0.09
    # The neck seam (where the head mesh starts) zigzags; the collar runs level just above it.
    seam = {v for f in body_faces for v in body.faces[f]} & {v for f in head_faces for v in body.faces[f]}
    collar_z = max(z[v] for v in seam) + 0.006
    # Along each forearm, elbow 0 to wrist 1.
    cuff = np.zeros(len(rest))
    for s, side in (("_l", x < 0), ("_r", x >= 0)):
        elbow, wrist = bone_head(rig, "lowerarm" + s), bone_head(rig, "hand" + s)
        u = wrist - elbow
        cuff[side] = ((rest[side] - elbow) @ u) / (u @ u)

    no = -np.ones(len(rest))
    # Hems clear of the hip and ankle creases, where skinning would pull them through.
    shirt_f = np.where(kind == 0, np.minimum(z - (waist - 0.03), collar_z - z), np.where(kind == 1, 0.86 - cuff, no))
    trousers_f = np.where(kind == 0, (waist + 0.012) - z, np.where(kind == 2, z - (boot_top - 0.035), no))
    boots_f = np.where(kind == 2, boot_top - z, no)
    # Vest: down over the waistband, round the neck with a V in front, clear of the arms.
    across = np.hypot(x, y - neck[1])
    collar = np.maximum(across - 0.072, (clavicle - 0.03) - z)
    v_bottom = clavicle - 0.11
    v_neck = np.where(y > neck[1] + 0.02, np.maximum(np.abs(x) - 0.072 * smoothstep((z - v_bottom) /
        (clavicle + 0.02 - v_bottom)), v_bottom - z), 1.0)
    vest_f = np.where(kind == 0, np.minimum.reduce([z - (waist - 0.065), collar, v_neck, (0.35 - upper) * 0.1,
        collar_z - 0.01 - z]), no)

    body_set = set(body_faces)
    fields = {"Shirt": shirt_f, "Trousers": trousers_f, "Boots": boots_f, "Vest": vest_f}

    def inside(f, field):
        return min(field[v] for v in body.faces[f]) >= 0.0

    made = {}
    plan = (("Shirt", "workwear", 0.010), ("Trousers", "trousers", 0.013), ("Boots", "boots", 0.022),
        ("Vest", "vest", 0.024))
    for name, tag, offset in plan:
        field = fields[name]
        faces = [f for f in list(body_faces) + list(head_faces) if max(field[v] for v in body.faces[f]) >= 0.0]
        shell = Shell.region(body, faces, offset, tag)
        shell.clip(field)
        if name == "Vest":
            # Two reflective strips each side, front and back, over the shoulders.
            band = np.abs(x)
            sides = shell.clip(band - 0.074, keep_negative=True)
            shell.tags = ["reflective" if s else t for s, t in zip(sides, shell.tags)]
            sides = shell.clip(0.100 - band, keep_negative=True)
            shell.tags = [t if s else "vest" for s, t in zip(sides, shell.tags)]
        if name == "Trousers":
            # A thicker waistband, so the tucked shirt stays under it when the hips bend.
            band = smoothstep((shell.values(z) - (waist - 0.07)) / 0.03)
            shell.offsets = list(np.array(shell.offsets) + 0.004 * band)
        if name == "Boots":
            # Shafts open out a little to the top, clear of the trouser legs at the ankle.
            shell.offsets = list(np.array(shell.offsets) + 0.007 * smoothstep((shell.values(z) - (ankle + 0.02)) / 0.06))
        shell.hem(-0.004)
        made[name] = shell

    # Boot soles flat at the bottom of the foot.
    floor = rest[kind == 2][:, 2].min()

    # Body: faces not wholly inside a garment, plus a plug over the neck seam so the
    # collar is closed when the head layer is hidden.
    kept = [f for f in body_faces if not any(inside(f, fl) for fl in fields.values() if fl is not vest_f)]
    shell = Shell.region(body, kept, 0.0, "skin")
    neck_edges = set()
    for f in body_faces:
        verts = body.faces[f]
        for k in range(len(verts)):
            neck_edges.add((verts[k], verts[(k + 1) % len(verts)]))
    head_verts = {v for f in head_faces for v in body.faces[f]}
    ring = [(a, b) for a, b in neck_edges if (b, a) not in neck_edges and a in head_verts and b in head_verts]
    ring_verts = sorted({v for e in ring for v in e})
    index = {}
    for v in ring_verts:
        index[v] = shell.add({v: 1.0}, -0.002)
    centre = shell.add({v: 1.0 / len(ring_verts) for v in ring_verts}, -0.002)
    for a, b in ring:
        shell.faces.append([centre, index[b], index[a]])
        shell.tags.append("skin")

    objects = {}
    for name in ("Shirt", "Trousers", "Boots", "Vest"):
        sh = made[name]
        shapes = {k: sh.positions(k) for k in ["rest"] + list(keys)}
        if name == "Boots":
            for k in shapes:
                shapes[k][:, 2] = np.maximum(shapes[k][:, 2], floor - 0.004)
        objects[name] = make_object(name, rig, keys, shapes, sh.faces, sh.tags, sh.weights())
    objects["Body"] = shell_object("Body", rig, keys, shell)
    return objects, collar_z


# ---------------------------------------------------------------- head frame


class HeadFrame:
    """Landmarks on the rest head and ray casts at each shaped head."""

    def __init__(self, head, aux):
        data = head.data
        self.keys = {"rest": np.array([v.co[:] for v in data.vertices])}
        for kb in data.shape_keys.key_blocks[1:]:
            self.keys[kb.name] = np.array([v.co[:] for v in kb.data])
        self.polys = [tuple(p.vertices) for p in data.polygons]
        mats = [m.name for m in data.materials]
        index = [p.material_index for p in data.polygons]
        rest = self.keys["rest"]
        self.mat_verts = {}
        for name in mats:
            k = mats.index(name)
            self.mat_verts[name] = np.array(sorted({v for p, m in zip(self.polys, index) if m == k for v in p}))
        self.skin_polys = [p for p, m in zip(self.polys, index) if mats[m] == "skin"]
        eyes = np.concatenate([self.mat_verts["eye_white"], self.mat_verts["iris"]])
        self.eye_verts = {"l": eyes[rest[eyes, 0] < 0], "r": eyes[rest[eyes, 0] >= 0]}
        eye = rest[eyes].mean(axis=0)
        brows = rest[self.mat_verts["hair"]]
        band = rest[np.abs(rest[:, 2] - eye[2]) < 0.02]
        self.centre = np.array([0.0, (band[:, 1].min() + eye[1]) * 0.5, eye[2] + 0.01])
        self.eye = eye
        self.brow_top = brows[:, 2].max()
        self.brow_y = brows[:, 1].max()
        lips = rest[aux["lips"] > 0.5]
        self.mouth = lips.mean(axis=0)
        self.lip_top = lips[:, 2].max()
        self.lip_bottom = lips[:, 2].min()
        self.mouth_half = np.abs(lips[:, 0]).max()
        ears = rest[aux["ears"] > 0.5]
        self.ear_top = ears[:, 2].max()
        self.ear_bottom = ears[:, 2].min()
        self.ear_y = ears[:, 1].mean()
        self.ear_x = np.abs(ears[:, 0]).max()
        mid = rest[np.abs(rest[:, 0]) < 0.006]
        nose = mid[(mid[:, 2] > self.lip_top) & (mid[:, 2] < eye[2]) & (mid[:, 1] > eye[1] - 0.03)]
        tip = nose[np.argmax(nose[:, 1])]
        under = nose[(nose[:, 2] < tip[2]) & (nose[:, 1] < tip[1] - 0.012)]
        self.nose_bottom = under[:, 2].max() if len(under) else tip[2] - 0.012
        chin = mid[(mid[:, 2] < self.lip_bottom) & (mid[:, 2] > self.lip_bottom - 0.09) & (mid[:, 1] > eye[1] - 0.06)]
        self.chin = chin[np.argmax(chin[:, 1])]
        self.neck_z = rest[:, 2].min()
        self._bvh = {}

    def elevation(self, p):
        d = np.asarray(p) - self.centre
        return math.degrees(math.atan2(d[2], math.hypot(d[0], d[1])))

    def bvh(self, shape):
        if shape not in self._bvh:
            self._bvh[shape] = BVHTree.FromPolygons(self.keys[shape].tolist(), self.polys)
        return self._bvh[shape]

    def radius(self, shape, d, origin=None):
        """Distance from `origin` (the head centre) out to the outermost head surface along d."""
        o = Vector(self.centre if origin is None else origin)
        d = Vector(d).normalized()
        hit = self.bvh(shape).ray_cast(o + d * 0.4, -d, 0.4)
        if hit[0] is None:
            return 0.0
        return (hit[0] - o).length

    def eyes(self, shape):
        co = self.keys[shape]
        return {s: co[v].mean(axis=0) for s, v in self.eye_verts.items()}


def direction(theta, phi):
    """theta 0 is forward (+y), 90 the character's right (+x); phi is elevation, degrees."""
    t, p = math.radians(theta), math.radians(phi)
    return np.array([math.sin(t) * math.cos(p), math.cos(t) * math.cos(p), math.sin(p)])


def around(theta, front, temple, side, back):
    """A value that runs front (0), temple (45), side (90) to back (180), smoothly."""
    a = abs(theta)
    if a <= 45.0:
        return front + (temple - front) * float(smoothstep(a / 45.0))
    if a <= 90.0:
        return temple + (side - temple) * float(smoothstep((a - 45.0) / 45.0))
    return side + (back - side) * float(smoothstep((a - 90.0) / 90.0))


def orient(faces, verts, centre, sample):
    """Flips every face if face `sample` points in towards `centre`."""
    f = faces[sample]
    a, b, c = (verts[f[0]], verts[f[1]], verts[f[2]])
    n = np.cross(b - a, c - a)
    if n @ (np.mean([verts[v] for v in f], axis=0) - centre) < 0.0:
        return [list(reversed(f)) for f in faces]
    return faces


# ---------------------------------------------------------------- hair


def hair_style(name, hf):
    """Hairline elevations (front, temple, side, back), thickness (crown, front, side, back),
    and for hanging styles the opening angle, bottom height, flare and thickness."""
    brow = hf.elevation((0.0, hf.brow_y, hf.brow_top))
    ear = hf.elevation((hf.ear_x, hf.ear_y, hf.ear_top))
    s = {"line": (brow + 20.0, brow + 23.0, ear + 7.0, -36.0), "thick": (0.020, 0.015, 0.009, 0.010),
        "edge": 0.45, "skirt": None, "bun": False, "quiff": 0.012, "burn": 9.0}
    if name == "Cropped":
        s.update(line=(brow + 24.0, brow + 25.0, ear + 7.0, -32.0), thick=(0.007, 0.007, 0.005, 0.006), quiff=0.0,
            edge=0.6, burn=6.0)
    elif name == "Shaved":
        s.update(line=(brow + 24.0, brow + 25.0, ear + 7.0, -32.0), thick=(0.0028,) * 4, quiff=0.0, edge=1.0,
            burn=4.0)
    elif name == "TiedBack":
        s.update(line=(brow + 27.0, brow + 25.0, ear + 7.0, -34.0), thick=(0.008, 0.005, 0.007, 0.010), quiff=0.0,
            edge=0.6, bun=True, burn=4.0)
    elif name == "Long":
        s.update(line=(brow + 24.0, brow + 20.0, ear + 4.0, -20.0), thick=(0.018, 0.012, 0.016, 0.017), burn=0.0,
            quiff=0.004, skirt={"open": 72.0, "side": hf.collar + 0.01, "back": hf.collar - 0.015,
            "flare": 0.22, "thick": 0.016, "curl": 0.0})
    elif name == "Bob":
        s.update(line=(brow + 7.0, brow + 12.0, ear + 6.0, -10.0), thick=(0.019, 0.016, 0.016, 0.017), burn=0.0,
            edge=0.7, quiff=0.0, skirt={"open": 60.0, "side": max(hf.mouth[2] - 0.022, hf.collar + 0.03),
            "back": max(hf.mouth[2] - 0.03, hf.collar + 0.025),
            "flare": 0.14, "thick": 0.018, "curl": 0.012})
    return s


def hat_band(hf, theta):
    """Elevation of a hat's lower edge round the head."""
    brow = hf.elevation((0.0, hf.brow_y, hf.brow_top))
    ear = hf.elevation((hf.ear_x, hf.ear_y, hf.ear_top))
    return around(theta, brow + 7.0, brow + 8.0, ear + 7.0, -6.0)


def hair_mesh(name, hf, shape, flat=False):
    """Positions and faces of one hair style on one shaped head. The topology only depends
    on the style, so every shape gives matching vertices."""
    style = hair_style(name, hf)
    skirt = style["skirt"]
    N, R = 36, 7
    K = 4 if skirt else 0
    C = hf.centre
    thetas = [-180.0 + 360.0 * j / N for j in range(N)]
    in_skirt = [bool(skirt) and abs(t) >= skirt["open"] for t in thetas]
    verts, faces = [], []
    O, I = {}, {}

    def thickness(theta, t, phi):
        crown, front, side, back = style["thick"]
        rim = around(theta, front, (front + side) * 0.5, side, back)
        th = crown + (rim - crown) * t
        th *= style["edge"] + (1.0 - style["edge"]) * (1.0 - t ** 3)
        th += style["quiff"] * math.exp(-(theta / 35.0) ** 2) * math.sin(math.pi * min(t * 1.2, 1.0))
        if flat:
            band = hat_band(hf, theta)
            w = float(smoothstep((phi - (band - 10.0)) / 10.0))
            th = th + (min(th, FLAT) - th) * w
        return th

    def scalp(theta, t):
        line = around(theta, *style["line"]) - style["burn"] * math.exp(-((abs(theta) - 70.0) / 8.0) ** 2)
        phi = 90.0 - t * (90.0 - line)
        d = direction(theta, phi)
        r = hf.radius(shape, d)
        return C + d * (r + thickness(theta, t, phi)), C + d * (r - 0.003)

    pole_d = np.array([0.0, 0.0, 1.0])
    verts.append(C + pole_d * (hf.radius(shape, pole_d) + thickness(0.0, 0.0, 90.0)))
    for i in range(1, R + 1):
        for j, theta in enumerate(thetas):
            out, inner = scalp(theta, i / R)
            O[i, j] = len(verts)
            verts.append(out)
            if i == R:
                I[i, j] = len(verts)
                verts.append(inner)
    if skirt:
        for j, theta in enumerate(thetas):
            if not in_skirt[j]:
                continue
            top = verts[O[R, j]]
            h = np.array([math.sin(math.radians(theta)), math.cos(math.radians(theta)), 0.0])
            bottom = skirt["back"] + (skirt["side"] - skirt["back"]) * float(smoothstep((180.0 - abs(theta)) / 90.0))
            step = (top[2] - bottom) / K

            def widest(zk):
                # Head surface out from the axis, the most over a row's height (ears).
                return max(hf.radius(shape, h, np.array([C[0], C[1], zk + dz])) for dz in
                    (-0.5 * step, 0.0, 0.5 * step, step))

            r_top = (top - C)[:2] @ h[:2]
            r_top = max(r_top, widest(top[2] - 0.5 * step) + 0.008)
            verts[O[R, j]] = np.array([C[0], C[1], top[2]]) + h * r_top
            for k in range(1, K + 1):
                f = k / K
                zk = top[2] + (bottom - top[2]) * f
                axis = np.array([C[0], C[1], zk])
                surface = widest(zk)
                # Wider near the shirt collar, which sits 10 mm out from the neck.
                gap = 0.006 + 0.026 * float(smoothstep((hf.collar + 0.05 - zk) / 0.03))
                r = max(r_top * (1.0 + skirt["flare"] * math.sin(f * math.pi * 0.5)), surface + gap)
                if k == K:
                    r = max(r - skirt["curl"], surface + 0.004)
                r_in = max(surface + 0.003, r - skirt["thick"])
                O[R + k, j] = len(verts)
                verts.append(axis + h * r)
                I[R + k, j] = len(verts)
                verts.append(axis + h * r_in)

    for j in range(N):
        j2 = (j + 1) % N
        faces.append([0, O[1, j], O[1, j2]])
        for i in range(1, R + K):
            if (i + 1, j) in O and (i + 1, j2) in O:
                faces.append([O[i, j], O[i + 1, j], O[i + 1, j2], O[i, j2]])
    faces = orient(faces, verts, C, len(faces) // 2)
    outer = list(faces)
    # Inside of the hanging part, then every open edge bridged to the inside.
    for j in range(N):
        j2 = (j + 1) % N
        for i in range(R, R + K):
            if (i + 1, j) in I and (i + 1, j2) in I:
                cell = [O[i, j], O[i + 1, j], O[i + 1, j2], O[i, j2]]
                ref = next(f for f in outer if set(f) == set(cell))
                inv = {O[a]: I[a] for a in ((i, j), (i + 1, j), (i + 1, j2), (i, j2))}
                faces.append([inv[v] for v in reversed(ref)])
    to_inner = {O[k]: I[k] for k in I}
    directed = {(f[k], f[(k + 1) % len(f)]) for f in outer for k in range(len(f))}
    for a, b in directed:
        if (b, a) not in directed:
            faces.append([b, a, to_inner[a], to_inner[b]])

    if style["bun"]:
        bun_faces, bun_verts = bun(hf, shape, len(verts))
        verts.extend(bun_verts)
        faces.extend(bun_faces)
    return np.array(verts), faces


def bun(hf, shape, start):
    """A low bun at the back of the head, below where a hat sits."""
    d = direction(180.0, -24.0)
    r = hf.radius(shape, d)
    radius = 0.030
    centre = hf.centre + d * (r + radius * 0.55)
    rings, segs = 6, 12
    verts = [centre + np.array([0.0, 0.0, 0.9 * radius])]
    for i in range(1, rings):
        a = math.pi * i / rings
        for j in range(segs):
            b = 2.0 * math.pi * j / segs
            verts.append(centre + np.array([math.sin(a) * math.cos(b), math.sin(a) * math.sin(b) * 0.85,
                math.cos(a) * 0.9]) * radius)
    verts.append(centre + np.array([0.0, 0.0, -0.9 * radius]))
    bottom = len(verts) - 1
    faces = []
    for j in range(segs):
        j2 = (j + 1) % segs
        faces.append([0, 1 + j, 1 + j2])
        faces.append([bottom, 1 + (rings - 2) * segs + j2, 1 + (rings - 2) * segs + j])
        for i in range(rings - 2):
            faces.append([1 + i * segs + j, 1 + (i + 1) * segs + j, 1 + (i + 1) * segs + j2, 1 + i * segs + j2])
    faces = fix_winding(faces, verts, centre)
    return [[v + start for v in f] for f in faces], verts


# ---------------------------------------------------------------- hats


def lathe(columns):
    """Faces joining a ring of polylines; each polyline starts (and may end) on the axis.
    Polylines are lists of vertex indices, all the same length."""
    faces = []
    n = len(columns)
    for j in range(n):
        a, b = columns[j], columns[(j + 1) % n]
        for k in range(len(a) - 1):
            quad = [a[k], a[k + 1], b[k + 1], b[k]]
            out = []
            for v in quad:
                if v not in out:
                    out.append(v)
            if len(out) >= 3:
                faces.append(out)
    return faces


def envelope(r_need, passes=14):
    """Smooths a grid of radii (rows, columns) outwards: never below `r_need`."""
    r = r_need.copy()
    for _ in range(passes):
        blur = r.copy()
        blur[1:-1] = (r[:-2] + r[1:-1] * 2.0 + r[2:]) * 0.25
        blur = (np.roll(blur, 1, axis=1) + blur * 2.0 + np.roll(blur, -1, axis=1)) * 0.25
        r = np.maximum(r_need, blur)
    return r


def dome(hf, shape, clearance, rows, cols, lift=0.0):
    """Smooth dome radii over the hair flattened under a hat, from the crown down to the
    hat band. Returns thetas, row elevations per column and radii."""
    thetas = [-180.0 + 360.0 * j / cols for j in range(cols)]
    phis = np.zeros((rows + 1, cols))
    need = np.zeros((rows + 1, cols))
    for j, theta in enumerate(thetas):
        band = hat_band(hf, theta) + lift
        for i in range(rows + 1):
            phi = 90.0 - (90.0 - band) * i / rows
            phis[i, j] = phi
            need[i, j] = hf.radius(shape, direction(theta, phi)) + FLAT + clearance
    need[0, :] = need[0, :].max()
    return thetas, phis, envelope(need)


def hard_hat(hf, shape):
    rows, cols = 7, 28
    thetas, phis, r = dome(hf, shape, 0.012, rows, cols)
    C = hf.centre
    verts, columns = [], []
    for j, theta in enumerate(thetas):
        col = []
        h = np.array([math.sin(math.radians(theta)), math.cos(math.radians(theta)), 0.0])
        peak = 0.012 + 0.036 * math.exp(-(theta / 36.0) ** 2)
        for i in range(rows + 1):
            d = direction(theta, phis[i, j])
            rr = r[i, j]
            # A raised ridge front to back over the crown.
            side = abs(math.sin(math.radians(theta)) * math.cos(math.radians(phis[i, j]))) * rr
            rr += 0.005 * math.exp(-(side / 0.018) ** 2) * float(smoothstep((phis[i, j] - 20.0) / 30.0))
            col.append(len(verts))
            verts.append(C + d * rr)
        rim = verts[col[-1]]
        lip = rim + h * peak + np.array([0.0, 0.0, -0.006 - 0.008 * peak / 0.048])
        for p in (lip, lip + np.array([0.0, 0.0, -0.006]), rim + np.array([0.0, 0.0, -0.007])):
            col.append(len(verts))
            verts.append(p)
        for i in range(rows, -1, -1):
            d = direction(theta, phis[i, j])
            col.append(len(verts))
            verts.append(C + d * (r[i, j] - 0.007) + (np.array([0.0, 0.0, -0.007]) if i == rows else 0.0))
        columns.append(col)
    pole_out, pole_in = columns[0][0], columns[0][-1]
    for col in columns:
        col[0], col[-1] = pole_out, pole_in
    faces = lathe(columns)
    return np.array(verts), orient(faces, verts, C, 3)


def cap(hf, shape):
    rows, cols = 8, 28
    thetas, phis, r = dome(hf, shape, 0.003, rows, cols, lift=1.0)
    C = hf.centre
    verts, columns = [], []
    for j, theta in enumerate(thetas):
        col = []
        for i in range(rows + 1):
            col.append(len(verts))
            verts.append(C + direction(theta, phis[i, j]) * r[i, j])
        d = direction(theta, phis[rows, j])
        col.append(len(verts))
        verts.append(C + d * (hf.radius(shape, d) - 0.003))
        columns.append(col)
    pole = columns[0][0]
    for col in columns:
        col[0] = pole
    faces = orient(lathe(columns), verts, C, 3)
    # Visor: a half disc out in front of the band, sloping down a little.
    vis = []
    span = 62.0
    steps = 12
    for k in range(steps + 1):
        theta = -span + 2.0 * span * k / steps
        band = hat_band(hf, theta) + 1.0
        d = direction(theta, band)
        root = C + d * (hf.radius(shape, d) + FLAT + 0.002)
        h = np.array([math.sin(math.radians(theta)), math.cos(math.radians(theta)), 0.0])
        reach = 0.006 + 0.068 * math.sqrt(max(0.0, 1.0 - (theta / (span + 4.0)) ** 2))
        mid = root + h * reach * 0.5 + np.array([0.0, 0.0, -0.004])
        tip = root + h * reach + np.array([0.0, 0.0, -0.014])
        down = np.array([0.0, 0.0, -0.006])
        ring = []
        for p in (root - h * 0.004, mid, tip, tip + down, mid + down, root + down - h * 0.004):
            ring.append(len(verts))
            verts.append(p)
        vis.append(ring)
    visor = []
    for k in range(steps):
        a, b = vis[k], vis[k + 1]
        for m in range(5):
            visor.append([a[m], b[m], b[m + 1], a[m + 1]])
    # The middle top face points up; the rest follow it, and the ends point out sideways.
    f = visor[(steps // 2) * 5]
    p = [np.asarray(verts[v]) for v in f]
    if np.cross(p[1] - p[0], p[2] - p[0])[2] < 0.0:
        visor = [list(reversed(f)) for f in visor]
    middle = np.mean([verts[v] for ring in vis for v in ring], axis=0)
    visor += fix_winding([list(vis[0]), list(vis[-1])], verts, middle)
    faces += visor
    # Button on the crown.
    top = verts[columns[0][0]]
    centre = len(verts)
    verts.append(top + np.array([0.0, 0.0, 0.007]))
    ring = []
    for k in range(8):
        a = 2.0 * math.pi * k / 8
        ring.append(len(verts))
        verts.append(top + np.array([math.cos(a) * 0.008, math.sin(a) * 0.008, -0.001]))
    for k in range(8):
        faces.append([centre, ring[k], ring[(k + 1) % 8]])
    return np.array(verts), faces[:len(faces) - 8] + fix_winding(faces[-8:], verts, C)


def fix_winding(faces, verts, centre):
    """Faces turned to point away from `centre` one by one (for small loose parts)."""
    out = []
    for f in faces:
        p = [np.asarray(verts[v]) for v in f]
        n = np.zeros(3)
        for k in range(len(p)):
            n += np.cross(p[k], p[(k + 1) % len(p)])
        out.append(list(reversed(f)) if n @ (np.mean(p, axis=0) - centre) < 0.0 else f)
    return out


# ---------------------------------------------------------------- glasses


def tube(verts, faces, points, half_w, half_h, closed=False):
    """Square section bar along points, kept upright (section edges along z)."""
    rings = []
    n = len(points)
    for k, p in enumerate(points):
        a = points[(k - 1) % n] if (closed or k > 0) else p
        b = points[(k + 1) % n] if (closed or k < n - 1) else p
        t = np.asarray(b) - np.asarray(a)
        t /= np.linalg.norm(t)
        up = np.array([0.0, 0.0, 1.0])
        side = np.cross(t, up)
        if np.linalg.norm(side) < 1e-6:
            side = np.array([1.0, 0.0, 0.0])
        side /= np.linalg.norm(side)
        up = np.cross(side, t)
        ring = []
        for sx, sy in ((1, 1), (-1, 1), (-1, -1), (1, -1)):
            ring.append(len(verts))
            verts.append(np.asarray(p) + side * sx * half_w + up * sy * half_h)
        rings.append(ring)
    count = n if closed else n - 1
    for k in range(count):
        a, b = rings[k], rings[(k + 1) % n]
        axis = (np.asarray(points[k]) + np.asarray(points[(k + 1) % n])) * 0.5
        for m in range(4):
            faces += fix_winding([[a[m], a[(m + 1) % 4], b[(m + 1) % 4], b[m]]], verts, axis)
    if not closed:
        for ring, other in ((rings[0], points[1]), (rings[-1], points[-2])):
            faces += fix_winding([list(ring)], verts, np.asarray(other))


def glasses(hf, shape):
    eyes = hf.eyes(shape)
    co = hf.keys[shape]
    verts, faces = [], []
    lens = {}
    for s, sign in (("l", -1.0), ("r", 1.0)):
        e = eyes[s]
        near = co[(np.abs(co[:, 0] - e[0]) < 0.024) & (np.abs(co[:, 2] - e[2]) < 0.022)]
        front = near[:, 1].max() + 0.008
        half_w = min(0.023, abs(e[0]) - 0.008)
        half_h = 0.016
        centre = np.array([e[0], front, e[2] + 0.001])
        ring = []
        for k in range(16):
            a = 2.0 * math.pi * k / 16
            c, sn = math.cos(a), math.sin(a)
            # Rounded rectangle (superellipse).
            px = math.copysign(abs(c) ** 0.6, c) * half_w
            pz = math.copysign(abs(sn) ** 0.6, sn) * half_h
            ring.append(centre + np.array([px, -0.002 * (px / half_w) ** 2 * sign * sign, pz]))
        tube(verts, faces, ring, 0.0022, 0.0018, closed=True)
        lens[s] = (centre, half_w, half_h)
    (cl, wl, _), (cr, wr, _) = lens["l"], lens["r"]
    bridge = [cl + np.array([wl, 0.0, 0.006]), (cl + cr) * 0.5 + np.array([0.0, 0.002, 0.009]),
        cr + np.array([-wr, 0.0, 0.006])]
    tube(verts, faces, bridge, 0.0018, 0.0018)
    for s, sign in (("l", -1.0), ("r", 1.0)):
        c, w, _ = lens[s]
        hinge = c + np.array([sign * (w + 0.002), -0.003, 0.005])
        ear = np.array([sign * hf.ear_x, hf.ear_y + 0.004, hf.ear_top - 0.006])
        points = []
        for k in range(6):
            f = k / 5
            p = hinge + (ear - hinge) * f
            out = np.array([sign, 0.0, 0.0])
            surface = hf.radius(shape, out, np.array([0.0, p[1], p[2]]))
            if f > 0.0:
                p[0] = sign * max(abs(p[0]), surface + 0.004)
            points.append(p)
        tube(verts, faces, points, 0.0016, 0.0022)
    return np.array(verts), faces


# ---------------------------------------------------------------- facial hair


def facial_hair(rig, keys, hf, head_source):
    rest = head_source.shapes["rest"]
    x, y, z = rest[:, 0], rest[:, 1], rest[:, 2]
    ax = np.abs(x)
    lips = head_source.aux["lips"]
    front = y - (hf.ear_y + 0.004)
    lip_gap = (0.35 - lips) * 0.04
    u = smoothstep((ax - hf.mouth_half) / (hf.ear_x - 0.012 - hf.mouth_half))
    cheek = (hf.mouth[2] + 0.012) + ((hf.ear_top - 0.022) - (hf.mouth[2] + 0.012)) * u ** 1.3
    tash = np.where(ax < hf.mouth_half + 0.008, hf.nose_bottom - 0.003, -1.0)
    upper = np.maximum(cheek, tash) - z
    lower = z - ((hf.chin[2] - 0.032) + ((hf.ear_bottom - 0.012) - (hf.chin[2] - 0.032)) * u)
    beard = np.minimum.reduce([front, upper, lower, lip_gap])
    droop = smoothstep((ax - hf.mouth_half * 0.5) / (hf.mouth_half * 0.7)) * 0.004
    moustache = np.minimum.reduce([(hf.nose_bottom - 0.002) - z, z - (hf.lip_top - 0.004 - droop),
        (hf.mouth_half + 0.004) - ax, lip_gap, front])
    out = {}
    plan = (("Stubble", np.maximum(beard - 0.004, moustache), 0.0009, 0.0009, "stubble"),
        ("Beard_Short", np.maximum(beard, moustache), 0.0065, 0.010, "hair"),
        ("Moustache", moustache, 0.0065, 0.004, "hair"))
    faces = list(range(len(head_source.faces)))
    for name, field, thick, soft, tag in plan:
        chosen = [f for f in faces if max(field[v] for v in head_source.faces[f]) >= 0.0]
        shell = Shell.region(head_source, chosen, 0.0, tag)
        shell.clip(field)
        fv = shell.values(field)
        shell.offsets = list(thick * (0.35 + 0.65 * smoothstep(fv / soft)))
        if name != "Stubble":
            shell.hem(-0.001)
        out[name] = shell_object(name, rig, keys, shell)
    return out


# ---------------------------------------------------------------- all together


def head_source_of(head):
    data = head.data
    bones = None
    shapes = {"rest": np.array([v.co[:] for v in data.vertices])}
    for kb in data.shape_keys.key_blocks[1:]:
        shapes[kb.name] = np.array([v.co[:] for v in kb.data])
    mats = [m.name for m in data.materials]
    skin = [tuple(p.vertices) for p in data.polygons if mats[p.material_index] == "skin"]
    return shapes, skin


def dress(rig, keys, body, body_faces, head_faces, head, kind):
    """Builds every garment and head item for one body. `body` is a Source over the proxy
    body (all faces), `body_faces`/`head_faces` its faces below and above the neck cut and
    `head` the smoothed Head object with aux_* vertex groups. Returns name -> object."""
    bones = [b.name for b in rig.data.bones]
    objects, collar_z = body_clothes(rig, keys, body, body_faces, head_faces)

    # Head mesh as a source: positions per key, skin faces, weights and the aux groups.
    shapes, skin = head_source_of(head)
    weights = np.zeros((len(shapes["rest"]), len(bones)))
    aux = {"lips": np.zeros(len(shapes["rest"])), "ears": np.zeros(len(shapes["rest"])),
        "scalp": np.zeros(len(shapes["rest"]))}
    names = {g.index: g.name for g in head.vertex_groups}
    for v in head.data.vertices:
        for g in v.groups:
            n = names[g.group]
            if n.startswith("aux_"):
                aux[n[4:]][v.index] = g.weight
            elif n in bones:
                weights[v.index, bones.index(n)] = g.weight
    for n in list(aux):
        if "aux_" + n in head.vertex_groups:
            head.vertex_groups.remove(head.vertex_groups["aux_" + n])
    head_source = Source(shapes, skin, weights)
    head_source.aux = aux
    hf = HeadFrame(head, aux)
    hf.collar = collar_z
    print("%s head frame centre %s eye %s brow %.3f mouth %s nose %.3f chin %s ears top %.3f x %.3f y %.3f" % (
        kind, np.round(hf.centre, 3), np.round(hf.eye, 3), hf.brow_top, np.round(hf.mouth, 3), hf.nose_bottom,
        np.round(hf.chin, 3), hf.ear_top, hf.ear_x, hf.ear_y))

    all_shapes = ["rest"] + list(keys)
    for style in HAIR_STYLES:
        shapes = {}
        faces = None
        for k in all_shapes:
            shapes[k], faces = hair_mesh(style, hf, k)
        shapes["under_hat"], _ = hair_mesh(style, hf, "rest", flat=True)
        # Shaved is a buzz cut: the stubble colour (skin and hair mixed) reads better than hair.
        tag = "stubble" if style == "Shaved" else "hair"
        objects["Hair_" + style] = make_object("Hair_" + style, rig, keys, shapes, faces, [tag] * len(faces),
            extra_keys=["under_hat"])
    for name, maker, tag in (("HardHat", hard_hat, "hat"), ("Cap", cap, "hat"), ("Glasses", glasses, "glasses")):
        shapes = {}
        for k in all_shapes:
            shapes[k], faces = maker(hf, k)
        objects[name] = make_object(name, rig, keys, shapes, faces, [tag] * len(faces))
    if kind == "man":
        objects.update(facial_hair(rig, keys, hf, head_source))
    return objects
