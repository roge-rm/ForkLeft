"""Shared materials, mesh helpers, tires, AO bake and export for the ForkLeft trucks.

Imported by compact.py and mini.py. Everything is in Godot truck metres (x right, y up,
z back). Importing this resets Blender to an empty scene.
"""

import math
import os

import bmesh
import bpy
from mathutils import Matrix, Vector


# ---------------------------------------------------------------- materials


def srgb(hex_colour):
    out = []
    for i in (0, 2, 4):
        c = int(hex_colour[i:i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return out + [1.0]


def material(name, colour, roughness, metallic=0.0, emission=0.0, specular=0.5):
    made = bpy.data.materials.new(name)
    made.use_nodes = True
    shader = made.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = srgb(colour)
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Specular IOR Level"].default_value = specular
    if emission > 0.0:
        shader.inputs["Emission Color"].default_value = srgb(colour)
        shader.inputs["Emission Strength"].default_value = emission
    return made


bpy.ops.wm.read_factory_settings(use_empty=True)
SCENE = bpy.context.scene

YELLOW = material("yellow_enamel", "F2AC18", 0.32)
CREAM = material("cream_enamel", "E6D4AE", 0.36)
DARK = material("dark_steel", "37383C", 0.55)
RUBBER = material("rubber", "232220", 0.88, specular=0.3)
VINYL = material("seat_vinyl", "26272B", 0.5)
ORANGE = material("fork_orange", "D9531A", 0.42)
STEEL = material("steel", "A3A6A8", 0.32, metallic=0.6)
GLASS = material("lamp_glass", "F5F0E0", 0.12, emission=0.6)
AMBER = material("amber", "FFA20A", 0.2, emission=0.8)


# ---------------------------------------------------------------- mesh helpers


def mesh_object(name, verts, faces, mat=None, closed=True):
    data = bpy.data.meshes.new(name)
    data.from_pydata([tuple(v) for v in verts], [], [tuple(f) for f in faces])
    data.validate()
    if closed:
        bm = bmesh.new()
        bm.from_mesh(data)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(data)
        bm.free()
    data.update()
    obj = bpy.data.objects.new(name, data)
    SCENE.collection.objects.link(obj)
    if mat is not None:
        data.materials.append(mat)
    return obj


def box(name, centre, size, mat=None):
    cx, cy, cz = centre
    hx, hy, hz = (s * 0.5 for s in size)
    verts = [(cx + sx * hx, cy + sy * hy, cz + sz * hz) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
    faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    return mesh_object(name, verts, faces, mat)


def prism(name, outline, x0, x1, mat=None):
    """(z, y) outline pushed across x from x0 to x1."""
    n = len(outline)
    verts = [(x0, y, z) for z, y in outline] + [(x1, y, z) for z, y in outline]
    faces = [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    faces += [tuple(reversed(range(n))), tuple(range(n, 2 * n))]
    return mesh_object(name, verts, faces, mat)


def cylinder(name, centre, radius, length, axis="x", segs=24, mat=None, radius2=None):
    """Closed cylinder or cone along a main axis."""
    radius2 = radius if radius2 is None else radius2
    c = Vector(centre)
    ring = []
    for end, r in ((-0.5, radius), (0.5, radius2)):
        for k in range(segs):
            a = math.tau * k / segs
            u, v, w = math.cos(a) * r, math.sin(a) * r, end * length
            p = {"x": (w, u, v), "y": (u, w, v), "z": (u, v, w)}[axis]
            ring.append(c + Vector(p))
    faces = [(k, (k + 1) % segs, segs + (k + 1) % segs, segs + k) for k in range(segs)]
    faces += [tuple(reversed(range(segs))), tuple(range(segs, 2 * segs))]
    return mesh_object(name, ring, faces, mat)


def fillet(corners, closed=False, step=math.pi / 16):
    """Points through 2D corners (a, b, radius), rounding each corner by its radius."""
    points = []
    count = len(corners)
    for i, (a, b, radius) in enumerate(corners):
        here = Vector((a, b))
        ends = not closed and (i == 0 or i == count - 1)
        if radius <= 0.0 or ends:
            points.append(here)
            continue
        before = Vector(corners[(i - 1) % count][:2])
        after = Vector(corners[(i + 1) % count][:2])
        u = (before - here).normalized()
        v = (after - here).normalized()
        half = math.acos(max(-1.0, min(1.0, u.dot(v)))) * 0.5
        if half > math.pi * 0.5 - 0.01:
            points.append(here)
            continue
        reach = min(radius / math.tan(half), 0.45 * min((before - here).length, (after - here).length))
        r = reach * math.tan(half)
        centre = here + (u + v).normalized() * r / math.sin(half)
        start = here + u * reach - centre
        end = here + v * reach - centre
        a0 = math.atan2(start.y, start.x)
        sweep = math.atan2(end.y, end.x) - a0
        sweep = (sweep + math.pi) % math.tau - math.pi
        steps = max(2, math.ceil(abs(sweep) / step))
        for s in range(steps + 1):
            t = a0 + sweep * s / steps
            points.append(centre + Vector((math.cos(t), math.sin(t))) * r)
    return [(p.x, p.y) for p in points]


def rounded_rect(width, height, radius, steps=3):
    """Closed 2D section centred on the origin, counter-clockwise."""
    radius = min(radius, width * 0.5 - 1e-4, height * 0.5 - 1e-4)
    hw, hh = width * 0.5 - radius, height * 0.5 - radius
    points = []
    for cx, cy, a0 in ((hw, hh, 0.0), (-hw, hh, 0.5 * math.pi), (-hw, -hh, math.pi), (hw, -hh, 1.5 * math.pi)):
        for s in range(steps + 1):
            a = a0 + 0.5 * math.pi * s / steps
            points.append((cx + math.cos(a) * radius, cy + math.sin(a) * radius))
    return points


def sweep(name, path, section, mat=None, side=Vector((1, 0, 0)), caps=True, closed=False):
    """Tube along a 3D path. `section` is a list of (u, v) points, u along `side`, or a
    function of the path index giving one."""
    n = len(path)
    rings = []
    prev = None
    for i in range(n):
        if closed:
            t = path[(i + 1) % n] - path[i - 1]
        else:
            t = path[min(i + 1, n - 1)] - path[max(i - 1, 0)]
        t.normalize()
        s = side if prev is None else prev
        s = (s - t * s.dot(t)).normalized()
        prev = s
        normal = t.cross(s)
        sec = section(i) if callable(section) else section
        rings.append([path[i] + s * u + normal * v for u, v in sec])
    m = len(rings[0])
    verts = [v for ring in rings for v in ring]
    faces = []
    for i in range(n if closed else n - 1):
        a, b = i * m, ((i + 1) % n) * m
        faces += [(a + j, a + (j + 1) % m, b + (j + 1) % m, b + j) for j in range(m)]
    if caps and not closed:
        faces += [tuple(reversed(range(m))), tuple(range((n - 1) * m, n * m))]
    return mesh_object(name, verts, faces, mat)


def lathe(name, profile, segs, mat=None, centre=Vector((0, 0, 0)), start=0.0, span=math.tau):
    """Revolves (r, y) points around Y. Faces point right of the walking direction in (r, y)."""
    full = abs(span - math.tau) < 1e-6
    count = segs if full else segs + 1
    verts = []
    for k in range(count):
        a = start + span * k / segs
        for r, y in profile:
            verts.append(centre + Vector((r * math.cos(a), y, r * math.sin(a))))
    m = len(profile)
    faces = []
    for k in range(segs):
        a, b = k * m, ((k + 1) % count) * m
        faces += [(a + i, a + i + 1, b + i + 1, b + i) for i in range(m - 1)]
    return mesh_object(name, verts, faces, mat, closed=False)


def apply_modifiers(obj):
    graph = bpy.context.evaluated_depsgraph_get()
    data = bpy.data.meshes.new_from_object(obj.evaluated_get(graph), preserve_all_data_layers=True, depsgraph=graph)
    old = obj.data
    obj.modifiers.clear()
    obj.data = data
    bpy.data.meshes.remove(old)


def bevel(obj, width, segments=2, angle=40.0):
    mod = obj.modifiers.new("bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    mod.angle_limit = math.radians(angle)
    mod.harden_normals = False
    apply_modifiers(obj)
    return obj


def triangles(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def decimate(obj, target):
    count = triangles(obj)
    if count > target:
        mod = obj.modifiers.new("decimate", "DECIMATE")
        mod.ratio = target / count
        apply_modifiers(obj)


def decimate_smooth(obj, target):
    """Decimates, keeping the smooth normals of the dense surface."""
    obj.data.shade_smooth()
    dense = obj.copy()
    dense.data = obj.data.copy()
    SCENE.collection.objects.link(dense)
    decimate(obj, target)
    obj.data.shade_smooth()
    mod = obj.modifiers.new("normals", "DATA_TRANSFER")
    mod.object = dense
    mod.use_loop_data = True
    mod.data_types_loops = {"CUSTOM_NORMAL"}
    mod.loop_mapping = "POLYINTERP_NEAREST"
    apply_modifiers(obj)
    bpy.data.objects.remove(dense)


def join(name, parts):
    parts = [p for p in parts if p is not None]
    for part in parts:
        if not part.data.has_custom_normals:
            smooth_shading(part)
    with bpy.context.temp_override(active_object=parts[0], object=parts[0], selected_objects=parts,
            selected_editable_objects=parts):
        bpy.ops.object.join()
    parts[0].name = name
    parts[0].data.name = name
    return parts[0]


def cut(obj, cutters):
    for cutter in cutters:
        mod = obj.modifiers.new("cut", "BOOLEAN")
        mod.operation = "DIFFERENCE"
        mod.solver = "EXACT"
        mod.object = cutter
        apply_modifiers(obj)
        bpy.data.objects.remove(cutter)
    return obj


def soften(obj, voxel, iterations, factor=0.7, target=None, shape=None):
    """Union of the overlapping pieces in `obj`, edges rounded by smoothing. `shape`
    moves the vertices before smoothing."""
    mod = obj.modifiers.new("remesh", "REMESH")
    mod.mode = "VOXEL"
    mod.voxel_size = voxel
    mod.adaptivity = 0.0
    if shape is not None:
        apply_modifiers(obj)
        displace(obj, shape)
    if iterations > 0:
        smooth = obj.modifiers.new("smooth", "SMOOTH")
        smooth.factor = factor
        smooth.iterations = iterations
    apply_modifiers(obj)
    if target:
        decimate(obj, target)
    return obj


def smooth_shading(obj, angle=35.0):
    obj.data.shade_smooth()
    obj.data.set_sharp_from_angle(angle=math.radians(angle))


def remesh_solid(name, pieces, voxel, iterations, mat, target, cutters=(), factor=0.7, shape=None):
    solid = join(name, pieces)
    if cutters:
        soften(solid, voxel, 0)
        cut(solid, list(cutters))
    soften(solid, voxel, iterations, factor, shape=shape)
    solid.data.materials.clear()
    solid.data.materials.append(mat)
    return solid


def displace(obj, func):
    for v in obj.data.vertices:
        v.co = func(Vector(v.co))
    obj.data.update()


def densify(points, step):
    """Splits long straight runs of a 2D path so tapers along it stay smooth."""
    out = [points[0]]
    for a, b in zip(points, points[1:]):
        length = math.dist(a, b)
        pieces = max(1, math.ceil(length / step))
        for k in range(1, pieces + 1):
            t = k / pieces
            out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
    return out


# ---------------------------------------------------------------- tires (hub frame, axle +Y facing out)


def tire(radius, width, lugs, rim_mat=CREAM, phase=0.18, both_faces=False):
    """Tire in the hub frame. `phase` turns the tread in lug pitches; with 0 and an even
    lug count a tread corner sits on +x and -x, so the mesh is exactly 2 * radius across.
    `both_faces` puts the rim on the inner face too, for a centred wheel."""
    half = width * 0.5
    bead = radius * 0.62
    parts = []
    # Carcass walked inner face, tread, outer face so normals point out.
    carcass = [(bead, -half + 0.012), (radius * 0.86, -half), (radius * 0.915, -half + 0.03),
        (radius * 0.915, half - 0.03), (radius * 0.86, half), (bead, half - 0.012)]
    parts.append(lathe("carcass", carcass, 40, RUBBER))
    # Block tread in two staggered rows, wrapping onto the shoulder.
    pitch = math.tau / lugs
    for row in (-1.0, 1.0):
        for k in range(lugs):
            a0 = pitch * (k + (0.5 if row > 0 else 0.0)) + pitch * phase
            span = pitch * 0.64
            inner, outer = 0.014, half + 0.004
            profile = [(radius * 0.9, inner), (radius, inner), (radius, outer - 0.02), (radius - 0.03, outer),
                (radius * 0.84, outer)]
            if row < 0:
                profile = [(r, -y) for r, y in reversed(profile)]
            ring = lathe("lug", profile + [profile[0]], 3, RUBBER, start=a0, span=span)
            # Close the ends of the block.
            bm = bmesh.new()
            bm.from_mesh(ring.data)
            bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
            bmesh.ops.holes_fill(bm, edges=bm.edges, sides=0)
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            bm.to_mesh(ring.data)
            bm.free()
            parts.append(ring)
    parts = [parts[0], join("lugs", parts[1:])]
    faces = (1.0, -1.0) if both_faces else (1.0,)
    for face in faces:
        # Rim dished in from the sidewall with a raised lip, then the dark hub and bolts.
        rim = [(radius * 0.36, half - 0.05), (radius * 0.50, half - 0.045), (radius * 0.53, half - 0.03),
            (radius * 0.57, half - 0.022), (radius * 0.60, half - 0.03), (bead + 0.004, half - 0.012)][::-1]
        if face < 0:
            rim = [(r, -y) for r, y in reversed(rim)]
        parts.append(lathe("rim", rim, 32, rim_mat))
        if not both_faces:
            back = [(radius * 0.36, -half + 0.05), (bead + 0.004, -half + 0.012)]
            parts.append(lathe("rim_back", back, 24, rim_mat))
        parts.append(cylinder("hub", (0.0, face * (half - 0.06), 0.0), radius * 0.36, 0.03, "y", 28, rim_mat))
        parts.append(cylinder("hub_boss", (0.0, face * (half - 0.042), 0.0), radius * 0.20, 0.05, "y", 20, DARK))
        parts.append(cylinder("hub_cap", (0.0, face * (half - 0.012), 0.0), radius * 0.11, 0.022, "y", 16, DARK))
        for k in range(6):
            a = math.tau * k / 6
            parts.append(cylinder("bolt", (math.cos(a) * radius * 0.28, face * (half - 0.034),
                math.sin(a) * radius * 0.28), radius * 0.03, 0.02, "y", 6, STEEL))
    return parts


# ---------------------------------------------------------------- AO bake and export


def bake_ao(targets, context, distance, samples=48, floor=0.42):
    SCENE.render.engine = "CYCLES"
    SCENE.cycles.device = "CPU"
    SCENE.cycles.samples = samples
    SCENE.render.bake.target = "VERTEX_COLORS"
    if SCENE.world is None:
        SCENE.world = bpy.data.worlds.new("world")
    SCENE.world.light_settings.distance = distance
    shown = set(targets) | set(context)
    for obj in SCENE.objects:
        obj.hide_render = obj not in shown
        obj.select_set(obj in targets)
    for obj in targets:
        attr = obj.data.color_attributes.get("AO") or obj.data.color_attributes.new("AO", "FLOAT_COLOR", "CORNER")
        obj.data.color_attributes.active_color = attr
        if hasattr(obj.data.attributes, "default_color_name"):
            obj.data.attributes.default_color_name = "AO"
    bpy.context.view_layer.objects.active = targets[0]
    bpy.ops.object.bake(type="AO")
    for obj in targets:
        attr = obj.data.color_attributes["AO"]
        for item in attr.data:
            ao = item.color[0]
            shade = floor + (1.0 - floor) * ao ** 0.8
            item.color = (shade, shade, shade, 1.0)
    for obj in SCENE.objects:
        obj.hide_render = False
        obj.select_set(False)


def place(obj, matrix):
    """Copy of `obj` moved by `matrix`, for bake context only."""
    copy = obj.copy()
    copy.data = obj.data.copy()
    copy.data.transform(matrix)
    SCENE.collection.objects.link(copy)
    return copy


def hub_matrix(hub, right=False):
    # Hub frame: local Y is the axle, pointing out on the left wheel.
    turn = Matrix(((0, -1, 0, 0), (1, 0, 0, 0), (0, 0, 1, 0), (0, 0, 0, 1)))
    if right:
        turn = turn @ Matrix.Rotation(math.pi, 4, "X")
    return Matrix.Translation(hub) @ turn


def steering_wheel(centre, tilt, radius, column_length, mat_column=DARK, mat_wheel=VINYL):
    """Column, rim, boss, two spokes and a spinner knob. `tilt` leans the column back
    about x; the wheel sits on the column top at `centre`."""
    parts = []
    column = Matrix.Rotation(tilt, 4, "X")
    axis = column @ Vector((0, 1, 0))
    centre = Vector(centre)
    parts.append(cylinder("column", (0, 0, 0), 0.032, column_length, "y", 16, mat_column))
    parts[-1].data.transform(Matrix.Translation(centre - axis * (column_length * 0.5 + 0.01)) @ column)
    ring_path = []
    for k in range(40):
        a = math.tau * k / 40
        ring_path.append(centre + column @ Vector((math.cos(a) * radius, 0.0, math.sin(a) * radius)))
    ring_section = [(math.cos(a) * 0.017, math.sin(a) * 0.017) for a in (math.tau * j / 10 for j in range(10))]
    parts.append(sweep("wheel", ring_path, ring_section, mat_wheel, side=axis, caps=False, closed=True))
    parts.append(cylinder("boss", (0, 0, 0), 0.05, 0.05, "y", 16, mat_wheel))
    parts[-1].data.transform(Matrix.Translation(centre) @ column)
    for a in (0.0, math.pi):
        spoke = box("spoke", (radius * 0.5, 0.0, 0.0), (radius, 0.014, 0.03), mat_wheel)
        spoke.data.transform(Matrix.Translation(centre) @ column @ Matrix.Rotation(a, 4, "Y"))
        parts.append(spoke)
    knob = cylinder("knob", (0, 0, 0), 0.016, 0.06, "y", 10, mat_wheel)
    knob.data.transform(Matrix.Translation(centre + column @ Vector((radius / 1.4, 0.03, radius / 1.4))) @ column)
    parts.append(knob)
    return parts


def seat(move=None, width=1.0, height=1.0):
    """Vinyl bucket seat with bolsters, side wings, headrest and armrests on a dark base.
    `move` shifts it, `width` scales it across and `height` scales it up from the cushion base."""
    pieces = []
    cushion = fillet([(-0.14, 0.355, 0.0), (-0.16, 0.425, 0.04), (0.31, 0.44, 0.03), (0.33, 0.355, 0.0)], closed=True)
    pieces.append(prism("cushion", cushion, -0.235, 0.235))
    back = fillet([(0.30, 0.40, 0.0), (0.34, 0.90, 0.07), (0.475, 0.91, 0.06), (0.465, 0.40, 0.0)], closed=True)
    pieces.append(prism("back", back, -0.235, 0.235))
    for s in (-1.0, 1.0):
        bolster = fillet([(-0.13, 0.40, 0.0), (-0.15, 0.468, 0.03), (0.30, 0.478, 0.03), (0.31, 0.40, 0.0)], closed=True)
        pieces.append(prism("bolster", bolster, s * 0.165, s * 0.25))
        # Side wings of the backrest reach forward round the operator.
        wing = fillet([(0.25, 0.46, 0.0), (0.27, 0.80, 0.05), (0.42, 0.82, 0.03), (0.42, 0.46, 0.0)], closed=True)
        pieces.append(prism("wing", wing, s * 0.175, s * 0.262))
    # Headrest band across the top of the backrest.
    head = fillet([(0.33, 0.80, 0.0), (0.335, 0.965, 0.06), (0.48, 0.965, 0.05), (0.47, 0.80, 0.0)], closed=True)
    pieces.append(prism("head", head, -0.205, 0.205))
    scaled = move is not None or width != 1.0 or height != 1.0
    if scaled:
        base = Matrix.Translation((0.0, 0.355, 0.0))
        shift = (Matrix.Translation(move or Vector()) @ base @ Matrix.Diagonal((width, height, 1.0, 1.0))
            @ base.inverted())
        for piece in pieces:
            piece.data.transform(shift)
    vinyl = remesh_solid("Seat", pieces, 0.007, 12, VINYL, None, factor=0.6)
    decimate_smooth(vinyl, 1800)
    parts = [vinyl, bevel(box("seat_base", (0.0, 0.345, 0.10), (0.50, 0.04, 0.46), DARK), 0.008, 1)]
    for s in (-1.0, 1.0):
        # Armrest loops either side of the cushion.
        path = [Vector((s * 0.285, y, z)) for z, y in fillet([(0.38, 0.60, 0.0), (0.04, 0.60, 0.08),
            (0.00, 0.44, 0.0)])]
        parts.append(sweep("arm", path, rounded_rect(0.05, 0.05, 0.02, 2), VINYL))
        parts.append(bevel(box("belt", (s * 0.252, 0.405, 0.06), (0.02, 0.05, 0.045), ORANGE), 0.004, 1))
    if scaled:
        for part in parts[1:]:
            part.data.transform(shift)
    return parts


def export(out):
    """Turns the Godot-frame meshes to Blender's frame and writes every object to `out`."""
    # glTF is Y-up: turn the Godot-frame meshes so they export unchanged.
    to_blender = Matrix.Rotation(math.radians(90.0), 4, "X")
    total = 0
    for obj in SCENE.objects:
        obj.data.transform(to_blender)
        obj.data.update()
        total += triangles(obj)
        print("part %-10s %6d triangles, %d materials" % (obj.name, triangles(obj), len(obj.data.materials)))
    print("total %d triangles" % total)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_vertex_color="ACTIVE",
        export_all_vertex_colors=False, export_yup=True, export_apply=False, export_normals=True,
        export_texcoords=False, export_tangents=False, use_selection=False, export_cameras=False,
        export_lights=False)
    print("wrote", out)
