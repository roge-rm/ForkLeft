"""LPG Counterbalance forklift for ForkLeft.

Run headless from the repo root:
    blender -b --factory-startup -P art/blender/counterbalance.py -- [output.glb]

Same frame and finish as compact.py: Godot truck metres (x right, y up, z back, ground at
y = -0.437), one mesh per part in the frame of the node it hangs on (see
art/kit/counterbalance_truck.gd), ambient occlusion baked into COLOR_0. The game does not
scale the Counterbalance. The yellow_enamel and graphite materials are the ones the rival
repaints.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *  # noqa: E402,F401,F403
import compact  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = ARGS[0] if ARGS else os.path.join(ROOT, "art", "models", "counterbalance.glb")

# The truck rests slightly nose down, so the hubs sit at different heights in its frame.
GROUND = -0.41
FRONT_R, FRONT_W = 0.28, 0.235
REAR_R, REAR_W = 0.21, 0.165
TRACK = 0.57
FRONT_HUB = Vector((-TRACK, -0.144, -0.74))
REAR_HUB = Vector((-TRACK, -0.181, 0.74))
# MastMount in the truck, and the carriage at its lowest fork height.
MAST = Vector((0.0, -0.40, -1.02))
CARRIAGE = MAST + Vector((0.0, 0.05, 0.0))
TINE = (0.11, 0.045, 1.04)
TINE_SPACING = 0.31
# Lift chain x and z in the mast frame, as CHAIN in counterbalance_truck.gd.
CHAIN_X, CHAIN_Z = 0.20, 0.075
# Drive tire arch: inner and outer radius of the fender round the tire.
ARCH_IN, ARCH_OUT = FRONT_R + 0.08, FRONT_R + 0.125

# Yellow body: half width, underside, top of the low front band, counterweight front, top and back.
SIDE = 0.585
BOTTOM = -0.29
STEP = -0.06
CW_FRONT, CW_TOP, REAR = 0.575, 0.60, 1.03
# Graphite hood under the seat, cab floor, top of the counterweight cap.
HOOD = 0.33
FLOOR = 0.27
CAP_TOP = 0.65
ROOF = 1.46
GUARD_X = 0.495
POST_Z = 0.59
TANK_AT = Vector((0.0, 0.83, 0.80))
TANK_R = 0.135

GRAPHITE = material("graphite", "4A4D53", 0.42)
RED = material("lamp_red", "C21E18", 0.2, emission=0.5)
TANK = material("tank_paint", "D8DADA", 0.38)

SWAP_XZ = Matrix(((0, 0, 1, 0), (0, 1, 0, 0), (1, 0, 0, 0), (0, 0, 0, 1)))
SWAP_XY = Matrix(((0, 1, 0, 0), (1, 0, 0, 0), (0, 0, 1, 0), (0, 0, 0, 1)))


def across(name, outline, z0, z1):
    """(x, y) outline pushed along z."""
    obj = prism(name, outline, z0, z1)
    obj.data.transform(SWAP_XZ)
    return obj


def plan(name, outline, y0, y1):
    """(x, z) outline pushed along y."""
    obj = prism(name, [(z, x) for x, z in outline], y0, y1)
    obj.data.transform(SWAP_XY)
    return obj


def intersect(solid, others):
    for other in others:
        mod = solid.modifiers.new("shape", "BOOLEAN")
        mod.operation = "INTERSECT"
        mod.solver = "EXACT"
        mod.object = other
        apply_modifiers(solid)
        bpy.data.objects.remove(other)
    return solid


def arch_cutters(front=True, rear=True):
    cutters = []
    for s in (-1.0, 1.0):
        if rear:
            # The steered rear tire sweeps a barrel round its upright, lifted or dropped by axle roll.
            hub = Vector((s * TRACK, REAR_HUB.y, REAR_HUB.z))
            reach = math.hypot(REAR_R, REAR_W * 0.5) + 0.03
            dome = lathe("rear_arch", [(0.0, -0.32), (reach, -0.32), (reach, 0.0), (reach * 0.87, reach * 0.5),
                (reach * 0.5, reach * 0.87), (0.0, reach)], 40, centre=hub + Vector((0, 0.074, 0)))
            bm = bmesh.new()
            bm.from_mesh(dome.data)
            bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
            bmesh.ops.holes_fill(bm, edges=bm.edges, sides=0)
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            bm.to_mesh(dome.data)
            bm.free()
            cutters.append(dome)
        if front:
            cutters.append(cylinder("front_arch", (s * TRACK, FRONT_HUB.y, FRONT_HUB.z), ARCH_IN, 0.40, "x", 56))
    return cutters


def side_bulge(z, y):
    """How far the yellow side panel bulges out at (z, y), strongest mid-panel and on the counterweight."""
    u = (z - 0.30) / 0.78
    v = (y - 0.10) / 0.48
    return 0.014 * max(0.0, 1.0 - u * u) * max(0.0, 1.0 - v * v)


# ---------------------------------------------------------------- yellow lower body


def yellow():
    # Side outline (z, y): low band behind the drive tire, a long diagonal sweeping up under
    # the hood, then the tall counterweight. The rear bottom is left for the bumper skirt.
    side = fillet([(-0.50, BOTTOM, 0.0), (-0.50, STEP, 0.0), (-0.17, STEP, 0.14), (0.33, 0.17, 0.14),
        (CW_FRONT, 0.17, 0.03), (CW_FRONT, CW_TOP, 0.07), (REAR, CW_TOP, 0.12), (REAR, 0.03, 0.02),
        (0.93, 0.03, 0.0), (0.93, BOTTOM, 0.0)], closed=True)
    solid = prism("shell", side, -SIDE, SIDE)
    front_view = fillet([(-SIDE, BOTTOM - 0.01, 0.04), (-SIDE, CW_TOP, 0.10), (SIDE, CW_TOP, 0.10),
        (SIDE, BOTTOM - 0.01, 0.04)], closed=True)
    top_view = fillet([(-SIDE, -0.60, 0.0), (-SIDE, REAR, 0.22), (SIDE, REAR, 0.22), (SIDE, -0.60, 0.0)], closed=True)
    intersect(solid, [across("across", front_view, -0.60, 1.10), plan("plan", top_view, -0.40, 0.70)])

    def shape(p):
        if abs(p.x) > 0.40:
            sign = 1.0 if p.x > 0 else -1.0
            weight = min(1.0, (abs(p.x) - 0.40) / 0.15)
            p.x += sign * weight * side_bulge(p.z, p.y)
        return p
    # Lip over the back of each drive tire, running down into the low band.
    lips = []
    for s in (-1.0, 1.0):
        outer = [(FRONT_HUB.z + (ARCH_IN + 0.055) * math.sin(a), FRONT_HUB.y + (ARCH_IN + 0.055) * math.cos(a))
            for a in (math.radians(-4.0 + 112.0 * k / 16) for k in range(17))]
        inner = [(FRONT_HUB.z + (ARCH_IN - 0.01) * math.sin(a), FRONT_HUB.y + (ARCH_IN - 0.01) * math.cos(a))
            for a in (math.radians(108.0 - 112.0 * k / 16) for k in range(17))]
        lips.append(prism("lip", outer + inner, s * 0.50, s * 0.676))
    body = remesh_solid("Yellow", [solid] + lips, 0.009, 12, YELLOW, None, arch_cutters(), shape=shape)
    decimate_smooth(body, 4800)
    return body


def skirt():
    """Dark bumper skirt round the back of the counterweight, behind the rear tires."""
    outline = fillet([(-SIDE - 0.008, 0.80, 0.0), (-SIDE - 0.008, REAR + 0.014, 0.23), (SIDE + 0.008, REAR + 0.014, 0.23),
        (SIDE + 0.008, 0.80, 0.0)], closed=True)
    solid = plan("skirt", outline, BOTTOM + 0.01, 0.045)
    front_view = fillet([(-0.62, BOTTOM, 0.05), (-0.62, 0.10, 0.0), (0.62, 0.10, 0.0), (0.62, BOTTOM, 0.05)], closed=True)
    intersect(solid, [across("across", front_view, 0.7, 1.2)])
    part = remesh_solid("Skirt", [solid], 0.008, 8, DARK, None, arch_cutters(front=False))
    decimate_smooth(part, 900)
    return part


# ---------------------------------------------------------------- graphite upper body


def upper():
    """Hood and seat pod, the step riser and floor bed, and the fenders over the drive tires."""
    pieces = []
    hood_side = fillet([(-0.23, -0.06, 0.0), (-0.19, HOOD, 0.12), (CW_FRONT + 0.04, HOOD, 0.0),
        (CW_FRONT + 0.04, -0.06, 0.0)], closed=True)
    hood = prism("hood", hood_side, -0.573, 0.573)
    hood_front = fillet([(-0.573, -0.07, 0.0), (-0.573, HOOD, 0.075), (0.573, HOOD, 0.075), (0.573, -0.07, 0.0)],
        closed=True)
    intersect(hood, [across("across", hood_front, -0.30, 0.70)])
    pieces.append(hood)
    # Riser above the step, set in from the yellow side so the band below is a foothold.
    pieces.append(prism("riser", [(-0.50, -0.16), (-0.50, FLOOR), (-0.17, FLOOR), (-0.17, -0.16)], -0.505, 0.505))
    pieces.append(prism("bed", [(-0.66, -0.22), (-0.66, FLOOR), (-0.30, FLOOR), (-0.30, -0.22)], -0.44, 0.44))
    # Deck over each drive tire, up to the floor, with the arch underneath.
    arch = [(FRONT_HUB.z + (ARCH_IN - 0.01) * math.sin(a), FRONT_HUB.y + (ARCH_IN - 0.01) * math.cos(a))
        for a in (math.radians(-40.0 + 100.0 * k / 20) for k in range(21))]
    deck = arch + fillet([arch[-1] + (0.0,), (-0.40, 0.06, 0.04), (-0.40, FLOOR, 0.04), (-0.94, FLOOR, 0.09),
        arch[0] + (0.0,)])[1:-1]
    for s in (-1.0, 1.0):
        block = prism("deck", deck, s * 0.455, s * 0.662)
        lo, hi = sorted((s * 0.45, s * 0.667))
        rounded = fillet([(lo, -0.5, 0.0), (lo, FLOOR, 0.0 if s > 0 else 0.07), (hi, FLOOR, 0.07 if s > 0 else 0.0),
            (hi, -0.5, 0.0)], closed=True)
        pieces.append(intersect(block, [across("across", rounded, -1.1, -0.3)]))
    part = remesh_solid("Graphite", pieces, 0.008, 10, GRAPHITE, None, arch_cutters())
    decimate_smooth(part, 3200)
    return part


def cap():
    """Graphite lid over the counterweight, wrapping a little way down its back."""
    side = fillet([(CW_FRONT - 0.012, 0.555, 0.0), (CW_FRONT - 0.012, CAP_TOP, 0.04), (REAR + 0.012, CAP_TOP, 0.12),
        (REAR + 0.012, 0.44, 0.02), (REAR - 0.07, 0.44, 0.0), (REAR - 0.20, 0.555, 0.0)], closed=True)
    solid = prism("cap", side, -SIDE - 0.012, SIDE + 0.012)
    front_view = fillet([(-SIDE - 0.012, 0.40, 0.0), (-SIDE - 0.012, CAP_TOP, 0.09), (SIDE + 0.012, CAP_TOP, 0.09),
        (SIDE + 0.012, 0.40, 0.0)], closed=True)
    top_view = fillet([(-SIDE - 0.012, 0.4, 0.0), (-SIDE - 0.012, REAR + 0.012, 0.23), (SIDE + 0.012, REAR + 0.012, 0.23),
        (SIDE + 0.012, 0.4, 0.0)], closed=True)
    intersect(solid, [across("across", front_view, 0.4, 1.2), plan("plan", top_view, 0.3, 0.8)])
    part = remesh_solid("Cap", [solid], 0.007, 8, GRAPHITE, None)
    decimate_smooth(part, 1200)
    return part


# ---------------------------------------------------------------- cab


def cab():
    parts = []
    # Dash pod and the dark frame between the drive tires. Both slope back to clear the
    # mast at full back tilt.
    cowl = fillet([(-0.755, 0.18, 0.0), (-0.695, 0.50, 0.06), (-0.67, 0.60, 0.05), (-0.49, 0.60, 0.05),
        (-0.455, 0.48, 0.04), (-0.475, 0.18, 0.0)], closed=True)
    pod = prism("cowl", cowl, -0.27, 0.27)
    pod_front = fillet([(-0.27, 0.15, 0.0), (-0.27, 0.60, 0.07), (0.27, 0.60, 0.07), (0.27, 0.15, 0.0)], closed=True)
    intersect(pod, [across("across", pod_front, -0.9, -0.3)])
    pod = remesh_solid("Cowl", [pod], 0.007, 6, GRAPHITE, None)
    decimate_smooth(pod, 800)
    parts.append(pod)
    frame = prism("frame", [(-0.80, -0.27), (-0.72, 0.20), (-0.62, 0.20), (-0.62, -0.27)], -0.31, 0.31, DARK)
    parts.append(bevel(frame, 0.012, 2))
    # Floor plate with rubber ribs, and step treads on the yellow band.
    parts.append(bevel(box("floor", (0.0, FLOOR + 0.008, -0.43), (0.86, 0.016, 0.48), DARK), 0.005, 1))
    for k in range(8):
        parts.append(box("rib", (0.0, FLOOR + 0.019, -0.63 + k * 0.057), (0.58, 0.008, 0.022), RUBBER))
    for s in (-1.0, 1.0):
        parts.append(bevel(box("step", (s * 0.545, STEP + 0.01, -0.33), (0.075, 0.022, 0.26), RUBBER), 0.006, 1))
        for k in range(4):
            parts.append(box("tread", (s * 0.545, STEP + 0.024, -0.43 + k * 0.065), (0.06, 0.007, 0.018), STEEL))
    # Steering wheel on its column, lift and tilt levers on the right of the pod.
    column = Matrix.Rotation(0.86, 4, "X")
    parts += steering_wheel((0.0, 0.625, -0.405), 0.86, 0.15, 0.22, GRAPHITE)
    for i in range(2):
        x = 0.19 + i * 0.055
        stem = cylinder("lever", (0, 0, 0), 0.009, 0.12, "y", 8, STEEL)
        stem.data.transform(Matrix.Translation((x, 0.605, -0.50)) @ column)
        knob = bevel(box("lever_knob", (0, 0, 0), (0.03, 0.045, 0.038), ORANGE if i == 0 else VINYL), 0.008, 2)
        knob.data.transform(Matrix.Translation((x, 0.645, -0.455)) @ column)
        parts += [stem, knob]
    dash = box("dash", (0.0, 0.0, 0.0), (0.18, 0.008, 0.065), GLASS)
    dash.data.transform(Matrix.Translation((0.0, 0.604, -0.585)) @ Matrix.Rotation(-0.22, 4, "X"))
    parts.append(dash)
    # Seat moved back on the hood to fit the seated operator.
    # Armrests left off, as the reference seat has none.
    for part in compact.seat():
        if part.name.startswith("arm"):
            bpy.data.objects.remove(part)
            continue
        part.data.transform(Matrix.Translation((0.0, -0.005, 0.06)))
        parts.append(part)
    return parts


def details():
    parts = []
    # Rear grille: dark recessed panel with louvres, tow pin on the skirt.
    parts.append(bevel(box("grille", (0.0, 0.25, REAR - 0.002), (0.44, 0.17, 0.02), DARK), 0.02, 3))
    for k in range(5):
        parts.append(bevel(box("louvre", (0.0, 0.185 + k * 0.032, REAR + 0.007), (0.40, 0.012, 0.012), GRAPHITE),
            0.003, 1))
    parts.append(cylinder("pin", (0.0, -0.13, REAR + 0.03), 0.034, 0.05, "z", 12, STEEL))
    parts.append(bevel(box("pin_slot", (0.0, -0.13, REAR + 0.012), (0.16, 0.10, 0.02), RUBBER), 0.01, 2))
    for s in (-1.0, 1.0):
        # Upright rear lamps: amber over red in a dark bezel.
        parts.append(bevel(box("lamp_bezel", (s * 0.39, 0.25, REAR - 0.004), (0.085, 0.20, 0.024), DARK), 0.014, 2))
        parts.append(bevel(box("lamp_amber", (s * 0.39, 0.31, REAR + 0.006), (0.06, 0.055, 0.012), AMBER), 0.005, 1))
        parts.append(bevel(box("lamp_red", (s * 0.39, 0.215, REAR + 0.006), (0.06, 0.11, 0.012), RED), 0.005, 1))
        parts.append(bevel(box("reflector", (s * 0.40, -0.06, REAR + 0.02), (0.07, 0.03, 0.012), RED), 0.004, 1))
        # Round side lamp near the front of the counterweight.
        x = SIDE + side_bulge(0.46, 0.05)
        parts.append(cylinder("side_bezel", (s * (x - 0.004), 0.05, 0.46), 0.07, 0.03, "x", 24, GRAPHITE))
        parts.append(cylinder("side_ring", (s * (x + 0.009), 0.05, 0.46), 0.056, 0.012, "x", 24, DARK))
        parts.append(cylinder("side_lamp", (s * (x + 0.013), 0.05, 0.46), 0.03, 0.012, "x", 16, AMBER))
    return parts


# ---------------------------------------------------------------- LPG tank on its bracket


def lpg_tank():
    parts = []
    half = 0.37
    along_x = Matrix.Translation(TANK_AT) @ Matrix.Rotation(-math.pi * 0.5, 4, "Z")
    r = TANK_R
    profile = [(0.0, -half), (r * 0.5, -half + 0.012), (r * 0.82, -half + 0.04), (r * 0.97, -half + 0.085),
        (r, -half + 0.12), (r, half - 0.12), (r * 0.97, half - 0.085), (r * 0.82, half - 0.04),
        (r * 0.5, half - 0.012), (0.0, half)]
    shell = lathe("tank", profile, 32, TANK)
    shell.data.transform(along_x)
    parts.append(shell)
    # Valve collar, valve and hand wheel on the left end.
    for obj in (cylinder("collar", (TANK_AT.x - half - 0.02, TANK_AT.y, TANK_AT.z), 0.075, 0.06, "x", 20, TANK),
            cylinder("valve", (TANK_AT.x - half - 0.03, TANK_AT.y, TANK_AT.z), 0.022, 0.08, "x", 10, STEEL),
            cylinder("hand_wheel", (TANK_AT.x - half - 0.07, TANK_AT.y, TANK_AT.z), 0.04, 0.014, "x", 16, DARK)):
        parts.append(obj)
    # Weld seams and straps round the tank.
    for x in (-half + 0.12, half - 0.12):
        ring = lathe("seam", [(r + 0.002, -0.004), (r + 0.004, 0.0), (r + 0.002, 0.004)], 32, TANK)
        ring.data.transform(Matrix.Translation((x, 0, 0)) @ along_x)
        parts.append(ring)
    for x in (-0.20, 0.20):
        strap = lathe("strap", [(r + 0.001, -0.02), (r + 0.008, -0.02), (r + 0.008, 0.02), (r + 0.001, 0.02)], 32, DARK)
        strap.data.transform(Matrix.Translation((x, 0, 0)) @ along_x)
        parts.append(strap)
        # Saddle under the tank on the counterweight cap.
        saddle = box("saddle", (x, (CAP_TOP + TANK_AT.y - r * 0.4) * 0.5, TANK_AT.z), (0.05, TANK_AT.y - r * 0.4 - CAP_TOP + 0.02,
            0.22))
        cut(saddle, [cylinder("bed", (x, TANK_AT.y, TANK_AT.z), r + 0.004, 0.08, "x", 32)])
        saddle.data.materials.append(DARK)
        parts.append(bevel(saddle, 0.006, 1))
        # Strap clamp at the top of each strap.
        parts.append(bevel(box("clamp", (x, TANK_AT.y + r + 0.012, TANK_AT.z), (0.05, 0.02, 0.05), DARK), 0.005, 1))
    # Bracket rail under the saddles, and the pivot arm up to the rear guard posts.
    parts.append(bevel(box("rail", (0.0, CAP_TOP + 0.012, TANK_AT.z), (0.62, 0.025, 0.08), DARK), 0.006, 1))
    for s in (-1.0, 1.0):
        arm = sweep("arm", [Vector((s * 0.33, CAP_TOP + 0.02, TANK_AT.z)), Vector((s * 0.40, CAP_TOP + 0.10, TANK_AT.z - 0.08)),
            Vector((s * (GUARD_X - 0.04), CAP_TOP + 0.16, POST_Z + 0.04))], rounded_rect(0.03, 0.03, 0.01, 2), DARK)
        parts.append(arm)
    return parts


# ---------------------------------------------------------------- overhead guard


def guard():
    parts = []
    tube = lambda w, h: rounded_rect(w, h, min(w, h) * 0.42, 2)
    for s in (-1.0, 1.0):
        x = s * GUARD_X
        # One tube per side: front post leaning back off the fender, a long bend into the
        # roof rail, then the broad rear post down behind the seat.
        frame = densify(fillet([(-0.75, 0.24, 0.0), (-0.47, ROOF, 0.26), (POST_Z, ROOF, 0.08), (POST_Z, 0.30, 0.0)],
            step=math.pi / 16), 0.10)
        path = [Vector((x, y, z)) for z, y in frame]
        lengths = [0.0]
        for a, b in zip(path, path[1:]):
            lengths.append(lengths[-1] + (b - a).length)
        total = lengths[-1]

        def section(i, lengths=lengths, total=total):
            # The rear post widens towards its foot.
            down = max(0.0, 1.0 - (total - lengths[i]) / 1.0)
            return tube(0.068, 0.072 + 0.075 * down ** 1.3)
        parts.append(sweep("frame", path, section, GRAPHITE))
        # Foot plates where the posts meet the body.
        parts.append(bevel(box("front_foot", (x, FLOOR + 0.008, -0.75), (0.10, 0.03, 0.15), GRAPHITE), 0.01, 2))
    for z in (-0.33, POST_Z):
        path = [Vector((x, ROOF + 0.002, z)) for x in (-GUARD_X, -0.2, 0.2, GUARD_X)]
        parts.append(sweep("cross", path, tube(0.07, 0.066), GRAPHITE, side=Vector((0, 0, 1))))
    # Slats along the roof between the cross tubes.
    for k in range(5):
        x = -0.32 + k * 0.16
        parts.append(bevel(box("slat", (x, ROOF + 0.014, (POST_Z - 0.33) * 0.5), (0.045, 0.02, POST_Z + 0.33), GRAPHITE),
            0.005, 1))
    # Work lamps on the front cross tube, beacon at the back, mirror on the left front post.
    for s in (-1.0, 1.0):
        parts.append(bevel(box("lamp", (s * 0.30, ROOF + 0.05, -0.345), (0.10, 0.085, 0.07), DARK), 0.015, 2))
        parts.append(bevel(box("lamp_lens", (s * 0.30, ROOF + 0.05, -0.382), (0.074, 0.06, 0.01), GLASS), 0.003, 1))
    parts.append(cylinder("beacon_base", (0.0, ROOF + 0.05, POST_Z), 0.066, 0.04, "y", 20, DARK))
    parts.append(lathe("beacon", [(0.0, 0.0), (0.058, 0.0), (0.058, 0.055), (0.048, 0.095), (0.0, 0.105)], 20, AMBER,
        Vector((0.0, ROOF + 0.07, POST_Z))))
    parts.append(sweep("mirror_arm", [Vector((-0.52, 1.08, -0.47)), Vector((-0.58, 1.09, -0.47)),
        Vector((-0.61, 1.12, -0.47))], tube(0.024, 0.024), DARK))
    turn = Matrix.Translation((-0.635, 1.17, -0.47)) @ Matrix.Rotation(0.3, 4, "Y")
    head = bevel(box("mirror", (0, 0, 0), (0.12, 0.16, 0.032), DARK), 0.014, 2)
    head.data.transform(turn)
    glass = box("mirror_glass", (0.0, 0.0, 0.017), (0.10, 0.14, 0.004), STEEL)
    glass.data.transform(turn)
    parts += [head, glass]
    return parts


# ---------------------------------------------------------------- mast, carriage and forks (MastMount frame)

RAIL_X = 0.37
INNER_X = 0.29
OUTER_H = 1.98
INNER_H = 1.68


def mast_outer():
    """Outer rails with a nested middle channel for the three-stage look, lift cylinders,
    tilt cylinders and the hoses up the back."""
    parts = []
    for s in (-1.0, 1.0):
        parts.append(bevel(box("rail", (s * RAIL_X, OUTER_H * 0.5, 0.065), (0.10, OUTER_H, 0.13), DARK), 0.014, 2))
        parts.append(box("channel", (s * RAIL_X, OUTER_H * 0.5 - 0.02, -0.001), (0.05, OUTER_H - 0.12, 0.004), RUBBER))
        parts.append(bevel(box("middle", (s * (RAIL_X - 0.06), OUTER_H * 0.5 + 0.02, 0.055), (0.024, OUTER_H - 0.16, 0.10),
            DARK), 0.006, 1))
        parts.append(bevel(box("cap", (s * RAIL_X, OUTER_H + 0.012, 0.07), (0.13, 0.034, 0.18), DARK), 0.012, 2))
        parts.append(bevel(box("mark", (s * RAIL_X, 0.10, 0.131), (0.05, 0.12, 0.004), ORANGE), 0.002, 1))
        parts.append(cylinder("lift", (s * RAIL_X, 0.84, 0.175), 0.038, 1.50, "y", 16, DARK))
        parts.append(cylinder("lift_rod", (s * RAIL_X, 1.70, 0.175), 0.022, 0.24, "y", 12, STEEL))
        parts.append(cylinder("lift_foot", (s * RAIL_X, 0.07, 0.175), 0.05, 0.10, "y", 16, DARK))
        parts.append(cylinder("lift_head", (s * RAIL_X, 1.59, 0.175), 0.044, 0.05, "y", 16, DARK))
        # Tilt cylinder from the rail back into the frame.
        tilt = Matrix.Translation((s * 0.40, 0.32, 0.24)) @ Matrix.Rotation(math.pi * 0.5 + 0.06, 4, "X")
        barrel = cylinder("tilt", (0, 0.05, 0), 0.036, 0.20, "y", 14, DARK)
        rod = cylinder("tilt_rod", (0, -0.09, 0), 0.016, 0.12, "y", 10, STEEL)
        for obj in (barrel, rod):
            obj.data.transform(tilt)
            parts.append(obj)
        parts.append(cylinder("tilt_eye", (s * 0.40, 0.33, 0.12), 0.03, 0.06, "x", 12, DARK))
        # Hoses up the back of the mast to a sheave at the top of the outer rails.
        hose = [Vector((s * 0.29, y, 0.145 + 0.005 * math.sin(y * 4.0))) for y in (0.10, 0.5, 1.0, 1.5, 1.85)]
        hose += [Vector((s * 0.29, 1.93, 0.10)), Vector((s * 0.29, 1.88, 0.055))]
        parts.append(sweep("hose", hose, [(math.cos(a) * 0.014, math.sin(a) * 0.014)
            for a in (math.tau * j / 8 for j in range(8))], RUBBER))
        parts.append(cylinder("hose_sheave", (s * 0.29, 1.88, 0.10), 0.045, 0.035, "x", 18, DARK))
    parts.append(bevel(box("tie", (0.0, OUTER_H - 0.05, 0.12), (2 * RAIL_X - 0.06, 0.05, 0.035), DARK), 0.008, 1))
    parts.append(bevel(box("foot", (0.0, 0.045, 0.07), (2 * RAIL_X - 0.06, 0.08, 0.08), DARK), 0.012, 1))
    return parts


def mast_inner():
    parts = []
    for s in (-1.0, 1.0):
        parts.append(bevel(box("rail", (s * INNER_X, INNER_H * 0.5, 0.045), (0.07, INNER_H, 0.085), DARK), 0.012, 2))
        parts.append(box("face", (s * INNER_X, INNER_H * 0.5, 0.001), (0.032, INNER_H - 0.06, 0.004), RUBBER))
        # Chain sheave; the chain hangs from its front at CHAIN in counterbalance_truck.gd.
        parts.append(cylinder("sheave", (s * CHAIN_X, 1.60, CHAIN_Z + 0.05), 0.05, 0.04, "x", 20, DARK))
        parts.append(cylinder("sheave_hub", (s * CHAIN_X, 1.60, CHAIN_Z + 0.05), 0.02, 0.055, "x", 10, STEEL))
    parts.append(bevel(box("crosshead", (0.0, 1.60, CHAIN_Z + 0.05), (2 * INNER_X - 0.06, 0.05, 0.04), DARK), 0.01, 1))
    parts.append(bevel(box("tie", (0.0, 0.10, 0.07), (2 * INNER_X - 0.06, 0.06, 0.04), DARK), 0.01, 1))
    return parts


def carriage():
    """Fork bars, side plates and the load backrest above them, in the carriage frame. The
    forks hook over the top bar."""
    parts = []
    parts.append(bevel(box("top_bar", (0.0, 0.40, 0.02), (0.84, 0.09, 0.06), DARK), 0.012, 2))
    parts.append(bevel(box("bottom_bar", (0.0, 0.065, 0.02), (0.84, 0.07, 0.06), DARK), 0.012, 2))
    for s in (-1.0, 1.0):
        parts.append(bevel(box("plate", (s * 0.215, 0.23, 0.065), (0.03, 0.40, 0.06), DARK), 0.006, 1))
        parts.append(bevel(box("anchor", (s * CHAIN_X, 0.30, CHAIN_Z), (0.05, 0.05, 0.03), DARK), 0.006, 1))
        parts.append(cylinder("roller", (s * 0.245, 0.40, 0.07), 0.035, 0.03, "x", 14, STEEL))
    top = 0.92
    frame = fillet([(-0.405, 0.42, 0.0), (-0.405, top, 0.08), (0.405, top, 0.08), (0.405, 0.42, 0.0)], step=math.pi / 16)
    path = [Vector((x, y, 0.02)) for x, y in frame]
    parts.append(sweep("backrest", path, rounded_rect(0.045, 0.05, 0.016, 2), DARK, side=Vector((0, 0, 1))))
    parts.append(bevel(box("rail", (0.0, 0.68, 0.02), (0.78, 0.04, 0.035), DARK), 0.008, 1))
    for k in range(5):
        x = -0.24 + k * 0.12
        parts.append(bevel(box("upright", (x, (0.44 + top) * 0.5, 0.02), (0.024, top - 0.44, 0.028), DARK), 0.005, 1))
    return parts


# ---------------------------------------------------------------- cushion tires (hub frame, axle +Y facing out)


def cushion_tire(radius, width, holes):
    """Press-on cushion tire on a dark steel wheel with a ring of round holes."""
    half = width * 0.5
    rim = radius * 0.64
    parts = []
    groove = radius - 0.006
    # Full radius out to near each edge so the tread meets a sloping floor.
    carcass = [(rim, -half + 0.012), (radius - 0.018, -half), (radius - 0.004, -half + 0.003), (radius, -half + 0.009),
        (radius, -0.012), (groove, -0.008), (groove, 0.008), (radius, 0.012), (radius, half - 0.009),
        (radius - 0.004, half - 0.003), (radius - 0.018, half), (rim, half - 0.012)]
    parts.append(lathe("carcass", carcass, 40, RUBBER))
    # Dished wheel face from the rim lip in to the hub.
    face = [(rim + 0.004, half - 0.012), (rim - 0.006, half - 0.004), (rim - 0.016, half - 0.016),
        (radius * 0.5, half - 0.036), (radius * 0.30, half - 0.042)]
    parts.append(lathe("wheel", face, 40, DARK))
    parts.append(lathe("wheel_back", [(radius * 0.30, -half + 0.04), (rim + 0.004, -half + 0.012)], 24, DARK))
    parts.append(cylinder("hub", (0.0, half - 0.05, 0.0), radius * 0.30, 0.03, "y", 28, DARK))
    parts.append(cylinder("hub_boss", (0.0, half - 0.032, 0.0), radius * 0.17, 0.04, "y", 20, DARK))
    for k in range(6):
        a = math.tau * k / 6
        parts.append(cylinder("nut", (math.cos(a) * radius * 0.235, half - 0.028, math.sin(a) * radius * 0.235),
            radius * 0.028, 0.02, "y", 6, STEEL))
    for k in range(holes):
        a = math.tau * (k + 0.5) / holes
        parts.append(cylinder("hole", (math.cos(a) * radius * 0.45, half - 0.037, math.sin(a) * radius * 0.45),
            radius * 0.055, 0.008, "y", 12, RUBBER))
    return parts


def main():
    body_yellow = yellow()
    others = [skirt(), upper(), cap()] + cab() + details() + lpg_tank()
    guard_obj = join("Guard", guard())
    outer = join("MastOuter", mast_outer())
    inner = join("MastInner", mast_inner())
    carriage_obj = join("Carriage", carriage())
    fork_obj = join("Fork", compact.fork())
    tire_front = join("TireFront", cushion_tire(FRONT_R, FRONT_W, 8))
    tire_rear = join("TireRear", cushion_tire(REAR_R, REAR_W, 6))

    # Bake context: the truck posed at rest, with the floor under it.
    floor = box("floor", (0.0, GROUND - 0.01, 0.0), (6.0, 0.02, 6.0))
    rest = Matrix.Translation(MAST)
    staged = [place(outer, rest), place(inner, rest), place(carriage_obj, Matrix.Translation(CARRIAGE))]
    for x in (-TINE_SPACING, TINE_SPACING):
        staged.append(place(fork_obj, Matrix.Translation(CARRIAGE + Vector((x, 0.0, -TINE[2] * 0.5)))))
    for hub, tire_obj in ((FRONT_HUB, tire_front), (REAR_HUB, tire_rear)):
        for right in (False, True):
            at = hub.copy()
            at.x = -at.x if right else at.x
            staged.append(place(tire_obj, hub_matrix(at, right)))
    # The yellow shell takes no AO from the small parts on it, so their edges leave no dark
    # smudges across its large triangles.
    bake_ao([body_yellow], others[:4] + [guard_obj] + staged + [floor], 0.22)
    bake_ao(others + [guard_obj], [body_yellow] + staged + [floor], 0.22)
    body = join("Body", [body_yellow] + others)
    bake_ao([outer, inner, carriage_obj, fork_obj], [], 0.12)
    bake_ao([tire_front], [], 0.08, floor=0.35)
    bake_ao([tire_rear], [], 0.06, floor=0.35)
    for obj in staged + [floor]:
        bpy.data.objects.remove(obj)

    export(OUT)


if __name__ == "__main__":
    main()
