"""Pneumatic Counterbalance (diesel) forklift for ForkLeft.

Run headless from the repo root:
    blender -b --factory-startup -P art/blender/diesel.py -- [output.glb]

Same frame and finish as counterbalance.py: Godot truck metres (x right, y up, z back,
ground at y = GROUND in the playing pose), one mesh per part in the frame of the node it
hangs on (see art/kit/diesel_truck.gd), ambient occlusion baked into COLOR_0. The game
does not scale this truck. The diesel_red and graphite materials are the repaintable ones.
The mast, carriage and forks are the LPG Counterbalance's, at the same heights.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *  # noqa: E402,F401,F403
import compact  # noqa: E402
import counterbalance as lpg  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = ARGS[0] if ARGS else os.path.join(ROOT, "art", "models", "diesel.glb")

# Level stance with the truck empty, as the game rests it. The mast foot sits just off the floor.
GROUND = -0.46
FRONT_R, FRONT_W = 0.37, 0.245
REAR_R, REAR_W = 0.29, 0.205
TRACK = 0.65
FRONT_HUB = Vector((-TRACK, GROUND + FRONT_R, -0.85))
REAR_HUB = Vector((-TRACK, GROUND + REAR_R, 0.85))
# MastMount in the truck (the front of the drive tires), and the carriage at its lowest.
MAST = Vector((0.0, -0.455, -1.22))
CARRIAGE = MAST + Vector((0.0, 0.05, 0.0))
TINE = lpg.TINE
TINE_SPACING = lpg.TINE_SPACING
# Seat, controls, guard roof and the seated operator sit this far from the LPG's.
CAB = Vector((0.0, 0.06, -0.06))
# Front mudguard: inner radius and thickness, round a centre raised ARCH_LIFT over the hub,
# which leaves room for the tire to ride up with a full load on a ramp.
ARCH_IN, GUARD_T = FRONT_R + 0.115, 0.03
ARCH_LIFT = 0.11
ARCH_CENTRE = Vector((0.0, FRONT_HUB.y + ARCH_LIFT, FRONT_HUB.z))
# The rear tire's swept barrel and its flare are raised as far for the same reason.
REAR_LIFT = 0.20

# Red body: mid body half width, counterweight half width, underside, step band top,
# counterweight front, top and back.
SIDE = 0.60
CW_SIDE = 0.64
BOTTOM = -0.23
STEP = 0.03
CW_FRONT, CW_TOP, REAR = 0.53, 0.74, 1.20
# Graphite engine hood under the seat, cab floor, top of the counterweight cap.
HOOD = 0.39
FLOOR = 0.30
CAP_TOP = 0.79
ROOF = 1.52
GUARD_X = 0.53
POST_Z = 0.58
FRONT_POST = Vector((0.0, ARCH_CENTRE.y + ARCH_IN + GUARD_T, -0.86))
STACK = Vector((0.43, CAP_TOP, 0.74))
INTAKE = Vector((-0.43, CAP_TOP, 0.74))

RED = material("diesel_red", "B3322B", 0.34)
# counterbalance.py already made the graphite and lamp_red materials.
GRAPHITE = lpg.GRAPHITE
LAMP_RED = lpg.RED
RIM = material("rim_paint", "D9D3C3", 0.4)
HAZARD = material("hazard_yellow", "F2B915", 0.4)

SWAP_XZ = lpg.SWAP_XZ
across = lpg.across
plan = lpg.plan
intersect = lpg.intersect


def tube(w, h):
    return rounded_rect(w, h, min(w, h) * 0.42, 2)


def round_section(r, n=10):
    return [(math.cos(a) * r, math.sin(a) * r) for a in (math.tau * j / n for j in range(n))]


def solid_lathe(name, profile, segs, mat, centre=Vector((0, 0, 0))):
    """Closed solid of revolution from an (r, y) profile that starts and ends on the axis."""
    obj = lathe(name, profile, segs, mat, centre)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.holes_fill(bm, edges=bm.edges, sides=0)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(obj.data)
    bm.free()
    return obj


def clip_x(points, lo, hi):
    """Clips a convex (x, y) polygon to lo <= x <= hi."""
    for edge, keep in ((lo, lambda x: x >= lo), (hi, lambda x: x <= hi)):
        out = []
        for i, a in enumerate(points):
            b = points[(i + 1) % len(points)]
            if keep(a[0]):
                out.append(a)
            if keep(a[0]) != keep(b[0]):
                t = (edge - a[0]) / (b[0] - a[0])
                out.append((edge, a[1] + (b[1] - a[1]) * t))
        points = out
        if len(points) < 3:
            return []
    return points


def arch_cutters(front=True, rear=True):
    cutters = []
    for s in (-1.0, 1.0):
        if rear:
            # The steered rear tire sweeps a barrel round its upright, lifted or dropped by axle roll.
            hub = Vector((s * TRACK, REAR_HUB.y, REAR_HUB.z))
            reach = math.hypot(REAR_R, REAR_W * 0.5) + 0.03
            cutters.append(solid_lathe("rear_arch", [(0.0, -0.40), (reach, -0.40), (reach, 0.0), (reach * 0.87, reach * 0.5),
                (reach * 0.5, reach * 0.87), (0.0, reach)], 40, None, hub + Vector((0, REAR_LIFT, 0))))
        if front:
            cutters.append(cylinder("front_arch", (s * (TRACK + 0.05), ARCH_CENTRE.y, ARCH_CENTRE.z), ARCH_IN, 0.40, "x", 56))
    return cutters


def side_bulge(z, y):
    """How far the red side panel bulges out at (z, y), strongest mid-panel."""
    u = (z - 0.10) / 0.50
    v = (y - 0.02) / 0.24
    return 0.012 * max(0.0, 1.0 - u * u) * max(0.0, 1.0 - v * v)


# ---------------------------------------------------------------- red lower body and counterweight


def red_body():
    # Mid body: low step band behind the drive tire, a long diagonal up under the hood.
    side = fillet([(-0.33, BOTTOM, 0.0), (-0.33, STEP, 0.03), (-0.10, STEP, 0.12), (0.30, 0.27, 0.14),
        (CW_FRONT + 0.05, 0.27, 0.0), (CW_FRONT + 0.05, BOTTOM, 0.0)], closed=True)
    mid = prism("mid", side, -SIDE, SIDE)
    front_view = fillet([(-SIDE, BOTTOM - 0.01, 0.04), (-SIDE, 0.30, 0.06), (SIDE, 0.30, 0.06),
        (SIDE, BOTTOM - 0.01, 0.04)], closed=True)
    intersect(mid, [across("across", front_view, -0.5, 0.7)])
    # Counterweight: tall, long and wider than the mid body, rounded over the top and at the back.
    cw_side = fillet([(CW_FRONT, BOTTOM, 0.0), (CW_FRONT, CW_TOP, 0.05), (REAR, CW_TOP, 0.14), (REAR, 0.10, 0.03),
        (1.08, 0.10, 0.0), (1.08, BOTTOM, 0.0)], closed=True)
    cw = prism("counterweight", cw_side, -CW_SIDE, CW_SIDE)
    cw_front = fillet([(-CW_SIDE, BOTTOM - 0.01, 0.04), (-CW_SIDE, CW_TOP, 0.12), (CW_SIDE, CW_TOP, 0.12),
        (CW_SIDE, BOTTOM - 0.01, 0.04)], closed=True)
    cw_plan = fillet([(-CW_SIDE, 0.40, 0.0), (-CW_SIDE, REAR, 0.26), (CW_SIDE, REAR, 0.26), (CW_SIDE, 0.40, 0.0)],
        closed=True)
    intersect(cw, [across("across", cw_front, 0.4, 1.3), plan("plan", cw_plan, -0.4, 0.9)])

    def shape(p):
        if abs(p.x) > 0.45 and p.z < CW_FRONT:
            sign = 1.0 if p.x > 0 else -1.0
            weight = min(1.0, (abs(p.x) - 0.45) / 0.15)
            p.x += sign * weight * side_bulge(p.z, p.y)
        return p
    body = remesh_solid("Red", [mid, cw], 0.009, 12, RED, None, arch_cutters(), shape=shape)
    decimate_smooth(body, 5200)
    return body


def bumper():
    """Heavy dark bumper round the bottom of the counterweight, behind the rear tires."""
    outline = fillet([(-CW_SIDE - 0.012, 0.98, 0.0), (-CW_SIDE - 0.012, REAR + 0.025, 0.15),
        (CW_SIDE + 0.012, REAR + 0.025, 0.15), (CW_SIDE + 0.012, 0.98, 0.0)], closed=True)
    solid = plan("bumper", outline, BOTTOM - 0.02, 0.12)
    front_view = fillet([(-0.70, BOTTOM - 0.02, 0.05), (-0.70, 0.12, 0.0), (0.70, 0.12, 0.0), (0.70, BOTTOM - 0.02, 0.05)],
        closed=True)
    intersect(solid, [across("across", front_view, 0.9, 1.4)])
    part = remesh_solid("Bumper", [solid], 0.008, 8, DARK, None, arch_cutters(front=False))
    decimate_smooth(part, 1000)
    return part


def hazard_panel():
    """Black and yellow diagonal stripes either side of the tow pin on the bumper back."""
    parts = []
    z = REAR + 0.032
    y0, y1 = -0.16, 0.05
    lo, hi = 0.13, 0.48
    width, slant = 0.05, (y1 - y0) * 0.8
    for s in (-1.0, 1.0):
        parts.append(bevel(box("hazard_back", (s * (lo + hi) * 0.5, (y0 + y1) * 0.5, z - 0.004), (hi - lo, y1 - y0, 0.012),
            RUBBER), 0.004, 1))
        x = lo - slant
        while x < hi:
            # Parallelogram stripe leaning out from the pin, clipped to the panel ends.
            pts = clip_x([(x, y0), (x + width, y0), (x + width + slant, y1), (x + slant, y1)], lo + 0.006, hi - 0.006)
            if pts:
                stripe = across("stripe", [(s * px, py) for px, py in pts], z + 0.002, z + 0.006)
                stripe.data.materials.append(HAZARD)
                parts.append(stripe)
            x += width * 2.0
    return parts


# ---------------------------------------------------------------- graphite upper body


def upper():
    """Engine hood and seat pod, the step riser and the floor bed between the drive tires."""
    pieces = []
    hood_side = fillet([(-0.30, -0.02, 0.0), (-0.25, HOOD, 0.12), (CW_FRONT + 0.05, HOOD, 0.0),
        (CW_FRONT + 0.05, -0.02, 0.0)], closed=True)
    hood = prism("hood", hood_side, -0.585, 0.585)
    hood_front = fillet([(-0.585, -0.03, 0.0), (-0.585, HOOD, 0.08), (0.585, HOOD, 0.08), (0.585, -0.03, 0.0)],
        closed=True)
    intersect(hood, [across("across", hood_front, -0.40, 0.70)])
    pieces.append(hood)
    # Riser above the step band, set in from the red side so the band is a foothold.
    pieces.append(prism("riser", [(-0.33, -0.10), (-0.33, FLOOR), (-0.08, FLOOR), (-0.08, -0.10)], -0.52, 0.52))
    # The bed starts behind the lift cylinders' sweep at full back tilt.
    pieces.append(prism("bed", [(-0.82, -0.16), (-0.82, FLOOR), (-0.36, FLOOR), (-0.36, -0.16)], -0.48, 0.48))
    # Inner fender walls closing the gap from the floor bed up under each mudguard.
    arc = [(ARCH_CENTRE.z + (ARCH_IN + 0.01) * math.sin(a), ARCH_CENTRE.y + (ARCH_IN + 0.01) * math.cos(a))
        for a in (math.radians(-50.0 + 110.0 * k / 22) for k in range(23))]
    wall = arc + [(arc[-1][0], 0.10), (arc[0][0], 0.10)]
    for s in (-1.0, 1.0):
        pieces.append(prism("wall", wall, s * 0.47, s * 0.505))
    part = remesh_solid("Graphite", pieces, 0.008, 10, GRAPHITE, None, arch_cutters())
    decimate_smooth(part, 3000)
    return part


def cap():
    """Graphite lid over the counterweight, wrapping a little way down its back."""
    side = fillet([(CW_FRONT - 0.012, 0.70, 0.0), (CW_FRONT - 0.012, CAP_TOP, 0.04), (REAR + 0.012, CAP_TOP, 0.14),
        (REAR + 0.012, 0.58, 0.02), (REAR - 0.07, 0.58, 0.0), (REAR - 0.22, 0.70, 0.0)], closed=True)
    solid = prism("cap", side, -CW_SIDE - 0.012, CW_SIDE + 0.012)
    front_view = fillet([(-CW_SIDE - 0.012, 0.55, 0.0), (-CW_SIDE - 0.012, CAP_TOP, 0.11), (CW_SIDE + 0.012, CAP_TOP, 0.11),
        (CW_SIDE + 0.012, 0.55, 0.0)], closed=True)
    top_view = fillet([(-CW_SIDE - 0.012, 0.4, 0.0), (-CW_SIDE - 0.012, REAR + 0.012, 0.27),
        (CW_SIDE + 0.012, REAR + 0.012, 0.27), (CW_SIDE + 0.012, 0.4, 0.0)], closed=True)
    intersect(solid, [across("across", front_view, 0.4, 1.3), plan("plan", top_view, 0.5, 0.9)])
    part = remesh_solid("Cap", [solid], 0.007, 8, GRAPHITE, None)
    decimate_smooth(part, 1200)
    return part


def mudguards():
    """Red mudguards over the drive tires with a rolled outer edge, and dark flares over the
    rear tires on the counterweight sides."""
    parts = []
    mid_r = ARCH_IN + GUARD_T * 0.5
    for s in (-1.0, 1.0):
        x = s * (TRACK + 0.0)
        path = [Vector((x, ARCH_CENTRE.y + mid_r * math.cos(a), ARCH_CENTRE.z + mid_r * math.sin(a)))
            for a in (math.radians(-58.0 + 150.0 * k / 26) for k in range(27))]
        parts.append(sweep("mudguard", path, rounded_rect(0.34, GUARD_T, 0.012, 1), RED))
        edge = [p + Vector((s * 0.17, 0.0, 0.0)) for p in path]
        parts.append(sweep("mudguard_edge", edge, round_section(0.02, 8), RED))
        # Rubber flap hanging off the back of the mudguard.
        flap = box("flap", (0.0, -0.05, 0.0), (0.27, 0.12, 0.012), RUBBER)
        end = path[-1]
        flap.data.transform(Matrix.Translation(end + Vector((0, 0.0, 0.006))) @ Matrix.Rotation(-0.1, 4, "X"))
        parts.append(bevel(flap, 0.004, 1))
        # Rear flare over the steered tire, clear of its swept barrel.
        rear_r = 0.47
        path = [Vector((s * 0.70, REAR_HUB.y + 0.10 + rear_r * math.cos(a), REAR_HUB.z + rear_r * math.sin(a)))
            for a in (math.radians(-60.0 + 108.0 * k / 18) for k in range(19))]
        parts.append(sweep("flare", path, rounded_rect(0.15, 0.03, 0.012, 1), GRAPHITE))
        edge = [p + Vector((s * 0.075, 0.0, 0.0)) for p in path]
        parts.append(sweep("flare_edge", edge, round_section(0.018, 6), GRAPHITE))
    return parts


# ---------------------------------------------------------------- cab


def cab():
    parts = []
    # Dash pod in front of the operator, sloping back to clear the mast at full back tilt.
    move = Matrix.Translation(CAB)
    cowl = fillet([(-0.80, 0.18, 0.0), (-0.715, 0.50, 0.06), (-0.68, 0.60, 0.05), (-0.49, 0.60, 0.05),
        (-0.455, 0.48, 0.04), (-0.475, 0.18, 0.0)], closed=True)
    pod = prism("cowl", cowl, -0.29, 0.29)
    pod_front = fillet([(-0.29, 0.15, 0.0), (-0.29, 0.60, 0.07), (0.29, 0.60, 0.07), (0.29, 0.15, 0.0)], closed=True)
    intersect(pod, [across("across", pod_front, -0.95, -0.3)])
    pod.data.transform(move)
    pod = remesh_solid("Cowl", [pod], 0.007, 6, GRAPHITE, None)
    decimate_smooth(pod, 800)
    parts.append(pod)
    # Dark frame between the drive tires, carrying the mast pivots and tilt cylinders.
    frame = prism("frame", [(-0.98, -0.26), (-0.88, 0.20), (-0.78, 0.20), (-0.78, -0.26)], -0.30, 0.30, DARK)
    parts.append(bevel(frame, 0.012, 2))
    for s in (-1.0, 1.0):
        # Pivot brackets for the tilt cylinder ends, on the front of the bed.
        parts.append(bevel(box("tilt_bracket", (s * 0.40, -0.13, -0.85), (0.10, 0.11, 0.09), DARK), 0.01, 1))
        parts.append(cylinder("tilt_pin", (s * 0.40, -0.13, -0.87), 0.022, 0.12, "x", 10, STEEL))
    # Floor plate with rubber ribs.
    parts.append(bevel(box("floor", (0.0, FLOOR + 0.008, -0.57), (0.92, 0.016, 0.50), DARK), 0.005, 1))
    for k in range(8):
        parts.append(box("rib", (0.0, FLOOR + 0.019, -0.78 + k * 0.057), (0.62, 0.008, 0.022), RUBBER))
    # Two steps: treads on the red band, and a hung steel step below it.
    for s in (-1.0, 1.0):
        parts.append(bevel(box("step", (s * 0.56, STEP + 0.01, -0.205), (0.08, 0.022, 0.21), RUBBER), 0.006, 1))
        for k in range(4):
            parts.append(box("tread", (s * 0.56, STEP + 0.024, -0.285 + k * 0.053), (0.065, 0.007, 0.018), STEEL))
        x = s * 0.635
        parts.append(bevel(box("low_step", (x, BOTTOM + 0.035, -0.20), (0.13, 0.025, 0.21), STEEL), 0.006, 1))
        for k in range(4):
            parts.append(box("low_tread", (x, BOTTOM + 0.05, -0.275 + k * 0.05), (0.11, 0.008, 0.016), DARK))
        for z in (-0.29, -0.11):
            parts.append(bevel(box("step_hanger", (s * 0.61, BOTTOM + 0.06, z), (0.05, 0.08, 0.03), DARK), 0.006, 1))
    # Steering wheel on its column, lift and tilt levers on the right of the pod.
    column = Matrix.Rotation(0.86, 4, "X")
    for part in steering_wheel((0.0, 0.625, -0.405), 0.86, 0.15, 0.22, GRAPHITE):
        part.data.transform(move)
        parts.append(part)
    for i in range(2):
        x = 0.19 + i * 0.055
        stem = cylinder("lever", (0, 0, 0), 0.009, 0.12, "y", 8, STEEL)
        stem.data.transform(move @ Matrix.Translation((x, 0.605, -0.50)) @ column)
        knob = bevel(box("lever_knob", (0, 0, 0), (0.03, 0.045, 0.038), ORANGE if i == 0 else VINYL), 0.008, 2)
        knob.data.transform(move @ Matrix.Translation((x, 0.645, -0.455)) @ column)
        parts += [stem, knob]
    dash = box("dash", (0.0, 0.0, 0.0), (0.18, 0.008, 0.065), GLASS)
    dash.data.transform(move @ Matrix.Translation((0.0, 0.604, -0.585)) @ Matrix.Rotation(-0.22, 4, "X"))
    parts.append(dash)
    # The LPG's seat, raised and moved with the cab.
    for part in compact.seat():
        if part.name.startswith("arm"):
            bpy.data.objects.remove(part)
            continue
        part.data.transform(Matrix.Translation(CAB + Vector((0.0, -0.005, 0.06))))
        parts.append(part)
    return parts


def details():
    parts = []
    # Radiator grille across the counterweight back: dark frame with louvres.
    parts.append(bevel(box("grille", (0.0, 0.40, REAR - 0.004), (0.60, 0.26, 0.024), DARK), 0.02, 3))
    for k in range(7):
        parts.append(bevel(box("louvre", (0.0, 0.30 + k * 0.032, REAR + 0.007), (0.54, 0.013, 0.014), GRAPHITE),
            0.003, 1))
    # Radiator outlet in the counterweight cap.
    parts.append(bevel(box("cap_grille", (0.0, CAP_TOP - 0.004, 0.98), (0.56, 0.016, 0.26), DARK), 0.012, 2))
    for k in range(9):
        parts.append(bevel(box("cap_louvre", (-0.24 + k * 0.06, CAP_TOP + 0.006, 0.98), (0.022, 0.012, 0.23), GRAPHITE),
            0.003, 1))
    parts.append(cylinder("pin", (0.0, -0.05, REAR + 0.05), 0.04, 0.06, "z", 12, STEEL))
    parts.append(bevel(box("pin_slot", (0.0, -0.05, REAR + 0.03), (0.18, 0.12, 0.02), RUBBER), 0.01, 2))
    for s in (-1.0, 1.0):
        # Upright rear lamps: amber over red in a dark bezel.
        parts.append(bevel(box("lamp_bezel", (s * 0.44, 0.42, REAR - 0.01), (0.085, 0.22, 0.024), DARK), 0.014, 2))
        parts.append(bevel(box("lamp_amber", (s * 0.44, 0.49, REAR), (0.06, 0.06, 0.012), AMBER), 0.005, 1))
        parts.append(bevel(box("lamp_red", (s * 0.44, 0.385, REAR), (0.06, 0.12, 0.012), LAMP_RED), 0.005, 1))
        # Louvred vents on the hood sides, in front of the red diagonal.
        x = s * 0.587
        parts.append(bevel(box("vent", (x, 0.225, -0.075), (0.012, 0.14, 0.20), DARK), 0.006, 1))
        for k in range(4):
            parts.append(bevel(box("vent_slat", (x + s * 0.007, 0.18 + k * 0.03, -0.075), (0.01, 0.012, 0.18), GRAPHITE),
                0.003, 1))
        # Round side lamp on the counterweight front.
        parts.append(cylinder("side_bezel", (s * (CW_SIDE - 0.002), 0.48, 0.60), 0.065, 0.03, "x", 24, GRAPHITE))
        parts.append(cylinder("side_lamp", (s * (CW_SIDE + 0.012), 0.48, 0.60), 0.032, 0.012, "x", 16, AMBER))
    # Fuel filler on the left, hydraulic oil filler on the right of the mid body.
    x = SIDE + side_bulge(0.36, 0.10)
    parts.append(cylinder("fuel_ring", (-(x + 0.002), 0.10, 0.36), 0.055, 0.02, "x", 20, DARK))
    parts.append(cylinder("fuel_cap", (-(x + 0.014), 0.10, 0.36), 0.038, 0.022, "x", 16, STEEL))
    parts.append(bevel(box("oil_cap", (x + 0.008, 0.10, 0.36), (0.02, 0.08, 0.08), DARK), 0.008, 1))
    return parts


def exhaust():
    """Vertical exhaust stack on the right, with a heat shield and rain bend, and the
    cyclone air pre-cleaner on its pipe on the left."""
    parts = []
    s = STACK
    parts.append(bevel(box("muffler", (s.x - 0.03, CAP_TOP + 0.06, s.z), (0.20, 0.12, 0.20), DARK), 0.025, 2))
    top = ROOF + 0.20
    path = [Vector((s.x, CAP_TOP + 0.10, s.z)), Vector((s.x, top - 0.10, s.z))]
    path += [Vector((s.x, top - 0.10 + 0.07 * math.sin(a), s.z + 0.07 - 0.07 * math.cos(a)))
        for a in (math.radians(15.0 * k) for k in range(1, 5))]
    parts.append(sweep("stack", path, round_section(0.038, 14), STEEL))
    parts.append(cylinder("shield", (s.x, 1.12, s.z), 0.052, 0.42, "y", 16, DARK))
    for y in (0.93, 1.05, 1.17, 1.29):
        parts.append(cylinder("shield_band", (s.x, y, s.z), 0.056, 0.016, "y", 16, GRAPHITE))
    for y in (1.0, 1.42):
        # Clamp arms to the right rear guard post.
        parts.append(sweep("stack_clamp", [Vector((s.x, y, s.z - 0.04)), Vector((GUARD_X - 0.01, y, POST_Z + 0.04))],
            tube(0.022, 0.03), DARK, side=Vector((0, 1, 0))))
    i = INTAKE
    parts.append(sweep("intake", [Vector((i.x, CAP_TOP - 0.01, i.z)), Vector((i.x, 1.06, i.z))], round_section(0.034, 12),
        DARK))
    parts.append(cylinder("cleaner_collar", (i.x, 1.08, i.z), 0.045, 0.04, "y", 16, DARK))
    parts.append(solid_lathe("cleaner", [(0.0, 1.10), (0.075, 1.10), (0.075, 1.20), (0.066, 1.225), (0.0, 1.235)], 20,
        GRAPHITE, Vector((i.x, 0, i.z))))
    parts.append(cylinder("cleaner_bowl", (i.x, 1.085, i.z), 0.062, 0.035, "y", 16, DARK))
    parts.append(cylinder("intake_clamp_pad", (i.x, 0.97, i.z), 0.04, 0.03, "y", 12, STEEL))
    parts.append(sweep("intake_clamp", [Vector((i.x, 0.97, i.z - 0.03)), Vector((-GUARD_X + 0.01, 0.97, POST_Z + 0.04))],
        tube(0.022, 0.03), DARK, side=Vector((0, 1, 0))))
    return parts


# ---------------------------------------------------------------- overhead guard


def guard():
    parts = []
    front = FRONT_POST.z
    roof_front = -0.33 + CAB.z
    for s in (-1.0, 1.0):
        x = s * GUARD_X
        # One tube per side: front post leaning back off the mudguard, a long bend into the
        # roof rail, then the broad rear post down to the counterweight cap.
        frame = densify(fillet([(front, FRONT_POST.y - 0.01, 0.0), (-0.58, ROOF, 0.26), (POST_Z, ROOF, 0.08),
            (POST_Z, CAP_TOP - 0.01, 0.0)], step=math.pi / 16), 0.10)
        path = [Vector((x, y, z)) for z, y in frame]
        lengths = [0.0]
        for a, b in zip(path, path[1:]):
            lengths.append(lengths[-1] + (b - a).length)
        total = lengths[-1]

        def section(i, lengths=lengths, total=total):
            # The rear post widens towards its foot.
            down = max(0.0, 1.0 - (total - lengths[i]) / 0.8)
            return tube(0.072, 0.076 + 0.07 * down ** 1.3)
        parts.append(sweep("frame", path, section, GRAPHITE))
        parts.append(bevel(box("front_foot", (x, FRONT_POST.y + 0.008, front), (0.11, 0.03, 0.16), GRAPHITE), 0.01, 2))
        parts.append(bevel(box("rear_foot", (x, CAP_TOP + 0.008, POST_Z), (0.12, 0.03, 0.20), GRAPHITE), 0.01, 2))
    for z in (roof_front, POST_Z):
        path = [Vector((x, ROOF + 0.002, z)) for x in (-GUARD_X, -0.2, 0.2, GUARD_X)]
        parts.append(sweep("cross", path, tube(0.074, 0.07), GRAPHITE, side=Vector((0, 0, 1))))
    # Slats along the roof between the cross tubes.
    for k in range(6):
        x = -0.375 + k * 0.15
        parts.append(bevel(box("slat", (x, ROOF + 0.015, (POST_Z + roof_front) * 0.5), (0.045, 0.02, POST_Z - roof_front),
            GRAPHITE), 0.005, 1))
    # Work lamps front and back, beacon at the back, mirror on the left front post.
    for s in (-1.0, 1.0):
        for z, face in ((roof_front - 0.015, -1.0), (POST_Z + 0.015, 1.0)):
            parts.append(bevel(box("lamp", (s * 0.31, ROOF + 0.05, z), (0.11, 0.09, 0.07), DARK), 0.015, 2))
            parts.append(bevel(box("lamp_lens", (s * 0.31, ROOF + 0.05, z + face * 0.037), (0.082, 0.064, 0.01), GLASS),
                0.003, 1))
    parts.append(cylinder("beacon_base", (-0.18, ROOF + 0.05, POST_Z), 0.066, 0.04, "y", 20, DARK))
    parts.append(lathe("beacon", [(0.0, 0.0), (0.058, 0.0), (0.058, 0.055), (0.048, 0.095), (0.0, 0.105)], 20, AMBER,
        Vector((-0.18, ROOF + 0.07, POST_Z))))
    post_at = lambda y: front + (y - FRONT_POST.y) / (ROOF - FRONT_POST.y) * (-0.58 - front)
    arm_z = post_at(1.12)
    parts.append(sweep("mirror_arm", [Vector((-0.55, 1.12, arm_z)), Vector((-0.62, 1.13, arm_z)),
        Vector((-0.65, 1.16, arm_z))], tube(0.024, 0.024), DARK))
    turn = Matrix.Translation((-0.675, 1.21, arm_z)) @ Matrix.Rotation(0.3, 4, "Y")
    head = bevel(box("mirror", (0, 0, 0), (0.12, 0.16, 0.032), DARK), 0.014, 2)
    head.data.transform(turn)
    glass = box("mirror_glass", (0.0, 0.0, 0.017), (0.10, 0.14, 0.004), STEEL)
    glass.data.transform(turn)
    parts += [head, glass]
    # Grab handle on the inside of the left front post, for the climb up the steps.
    y0, y1 = 0.66, 1.02
    handle = [Vector((-GUARD_X + 0.036, y0, post_at(y0))), Vector((-GUARD_X + 0.09, y0 + 0.03, post_at(y0) - 0.005)),
        Vector((-GUARD_X + 0.09, y1 - 0.03, post_at(y1) - 0.005)), Vector((-GUARD_X + 0.036, y1, post_at(y1)))]
    parts.append(sweep("grab", densify_path(handle), round_section(0.016, 10), HAZARD))
    return parts


def densify_path(points, steps=4):
    out = [points[0]]
    for a, b in zip(points, points[1:]):
        for k in range(1, steps + 1):
            out.append(a.lerp(b, k / steps))
    return out


# ---------------------------------------------------------------- pneumatic tires (hub frame, axle +Y facing out)


def pneumatic_tire(radius, width, lugs, depth):
    """Air tire on a split steel rim: round shouldered carcass with tall sidewalls and deep
    traction bars that cross the centre, staggered side to side."""
    half = width * 0.5
    rim_r = radius * 0.56
    base = radius - depth
    wall = base - rim_r
    parts = []
    carcass = [(rim_r, -half * 0.80), (rim_r + wall * 0.35, -half), (rim_r + wall * 0.75, -half * 0.97),
        (base - 0.012, -half * 0.86), (base, -half * 0.68), (base, half * 0.68), (base - 0.012, half * 0.86),
        (rim_r + wall * 0.75, half * 0.97), (rim_r + wall * 0.35, half), (rim_r, half * 0.80)]
    parts.append(lathe("carcass", carcass, 40, RUBBER))

    def floor_at(y):
        # Carcass radius under the tread at axle offset y.
        a = abs(y)
        for (r0, y0), (r1, y1) in zip(carcass[5:9], carcass[6:10]):
            if y0 <= a <= y1:
                t = (a - y0) / (y1 - y0)
                return r0 + (r1 - r0) * t
        return base

    pitch = math.tau / lugs
    bar = 0.042 / radius
    stations = [-0.16, 0.25, 0.6, 0.76, 0.88, 0.95]
    for row in (-1.0, 1.0):
        for k in range(lugs):
            a0 = pitch * (k + (0.5 if row > 0 else 0.0))
            verts = []
            for u in stations:
                y = row * u * half
                a = a0 + 0.55 * pitch * max(0.0, u)
                inner = floor_at(y) - 0.006
                outer = radius if u <= 0.68 else floor_at(y) + depth * (1.0 - (u - 0.68) / 0.27 * 0.35)
                w = bar * (1.0 + 0.25 * max(0.0, u))
                for da, r in ((-w, inner), (w, inner), (w, outer), (-w, outer)):
                    verts.append((r * math.cos(a + da), y, r * math.sin(a + da)))
            n = len(stations)
            faces = []
            for i in range(n - 1):
                for j in range(4):
                    faces.append((i * 4 + j, i * 4 + (j + 1) % 4, (i + 1) * 4 + (j + 1) % 4, (i + 1) * 4 + j))
            faces += [(3, 2, 1, 0), ((n - 1) * 4, (n - 1) * 4 + 1, (n - 1) * 4 + 2, (n - 1) * 4 + 3)]
            parts.append(mesh_object("lug", verts, faces, RUBBER))
    parts = [parts[0], join("lugs", parts[1:])]
    # Split rim: dished disc with a ring of holes, the lock ring at the outer bead, and the
    # hub with its nuts.
    face = half * 0.80
    disc = [(rim_r + 0.012, face + 0.004), (rim_r - 0.004, face + 0.008), (rim_r - 0.014, face - 0.012),
        (rim_r * 0.80, face - 0.036), (rim_r * 0.48, face - 0.044)]
    parts.append(lathe("rim", disc, 32, RIM))
    parts.append(lathe("rim_back", [(rim_r * 0.48, -face + 0.044), (rim_r + 0.004, -face + 0.004)], 24, RIM))
    ring = [Vector(((rim_r - 0.006) * math.cos(a), face + 0.006, (rim_r - 0.006) * math.sin(a)))
        for a in (math.tau * k / 28 for k in range(28))]
    parts.append(sweep("lock_ring", ring, round_section(0.007, 4), STEEL, side=Vector((0, 1, 0)), caps=False, closed=True))
    for k in range(8):
        a = math.tau * (k + 0.5) / 8
        parts.append(cylinder("hole", (math.cos(a) * rim_r * 0.66, face - 0.03, math.sin(a) * rim_r * 0.66),
            rim_r * 0.085, 0.008, "y", 8, RUBBER))
    parts.append(cylinder("hub", (0.0, face - 0.05, 0.0), rim_r * 0.48, 0.03, "y", 28, RIM))
    parts.append(cylinder("hub_boss", (0.0, face - 0.03, 0.0), rim_r * 0.28, 0.05, "y", 20, DARK))
    parts.append(cylinder("hub_cap", (0.0, face - 0.004, 0.0), rim_r * 0.15, 0.02, "y", 16, DARK))
    for k in range(8):
        a = math.tau * k / 8
        parts.append(cylinder("nut", (math.cos(a) * rim_r * 0.38, face - 0.026, math.sin(a) * rim_r * 0.38),
            rim_r * 0.045, 0.022, "y", 6, STEEL))
    return parts


def main():
    body_red = red_body()
    shells = [bumper(), upper(), cap()]
    others = shells + mudguards() + hazard_panel() + cab() + details() + exhaust()
    guard_obj = join("Guard", guard())
    outer = join("MastOuter", lpg.mast_outer())
    inner = join("MastInner", lpg.mast_inner())
    carriage_obj = join("Carriage", lpg.carriage())
    fork_obj = join("Fork", compact.fork())
    tire_front = join("TireFront", pneumatic_tire(FRONT_R, FRONT_W, 16, 0.032))
    tire_rear = join("TireRear", pneumatic_tire(REAR_R, REAR_W, 14, 0.026))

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
    # The red shell takes no AO from the small parts on it, so their edges leave no dark
    # smudges across its large triangles.
    bake_ao([body_red], shells + [guard_obj] + staged + [floor], 0.24)
    bake_ao(others + [guard_obj], [body_red] + staged + [floor], 0.22)
    body = join("Body", [body_red] + others)
    bake_ao([outer, inner, carriage_obj, fork_obj], [], 0.12)
    bake_ao([tire_front], [], 0.08, floor=0.35)
    bake_ao([tire_rear], [], 0.07, floor=0.35)
    for obj in staged + [floor]:
        bpy.data.objects.remove(obj)
    for obj in list(SCENE.objects):
        if obj.name not in ("Body", "Guard", "MastOuter", "MastInner", "Carriage", "Fork", "TireFront", "TireRear"):
            print("dropping stray", obj.name)
            bpy.data.objects.remove(obj)

    export(OUT)


if __name__ == "__main__":
    main()
