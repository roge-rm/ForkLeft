"""Electric reach truck for ForkLeft.

Run headless from the repo root:
    blender -b --factory-startup -P art/blender/reach.py -- [output.glb]

Everything is modelled in Godot truck metres (x right, y up, z back, ground at y = -0.437)
and written to art/models/reach.glb as one mesh per part. Each part sits in the frame of
the node it hangs on in the game (see art/kit/reach_truck.gd). Ambient occlusion is baked
into the AO colour attribute, which glTF exports as COLOR_0.

Layout: power unit at the front of the body, a stand-up compartment at the rear with the
operator standing sideways facing left, two baselegs running forward either side of the
mast. The mast rides on the Reach part, which slides forward along the baselegs by REACH.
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
OUT = ARGS[0] if ARGS else os.path.join(ROOT, "art", "models", "reach.glb")

GROUND = -0.437
# Body: power unit from FRONT to CAB_FRONT, compartment from there to REAR. The power unit
# rises at its back into a bulkhead from BULKHEAD to CAB_FRONT, DASH high.
SIDE = 0.56
FRONT = -0.20
BULKHEAD = 0.28
CAB_FRONT = 0.40
REAR = 1.04
BOTTOM = -0.37
HOOD = 0.36
DASH = 0.62
FLOOR = -0.19
# Waist-high cowl on the left in front of the operator, out to COWL_IN, carrying the
# tiller and control handle; drive unit housing on the right behind the operator, in to
# HOUSING_IN, with the backrest tower on it. The floor plate runs between them and is open
# at the rear as the step in.
COWL = 0.50
COWL_IN = -0.42
HOUSING_IN = 0.03
TOWER_TOP = 0.98
# Overhead guard roof tube centre: about 2.16 m off the ground.
ROOF = 1.72
# Baselegs either side of the mast, with a load wheel near each tip.
LEG_X = 0.495
LEG_W = 0.13
LEG_TOP = -0.20
LEG_TIP = -1.24
LOAD_R, LOAD_W = 0.085, 0.09
LOAD_HUB = Vector((-LEG_X, GROUND + LOAD_R, -1.03))
# Drive wheel under the housing on the right, caster under the floor plate on the left.
DRIVE_R, DRIVE_W = 0.15, 0.12
DRIVE_HUB = Vector((0.30, GROUND + DRIVE_R, 0.78))
CASTER_R, CASTER_W = 0.09, 0.07
CASTER_HUB = Vector((-0.30, GROUND + CASTER_R, 0.78))
# MastMount with the mast pulled back, how far it reaches forward, and the carriage at its
# lowest fork height.
MAST = Vector((0.0, -0.40, -0.58))
REACH = 0.70
CARRIAGE = MAST + Vector((0.0, 0.05, 0.0))
TINE = (0.11, 0.045, 1.04)
TINE_SPACING = 0.31
# Side-shift carrier frame inside the carriage frame (mast.gd _update_shapes).
CARRIER = Vector((0.0, 0.13, 0.005))
# Triplex mast stages in the mast frame: rail x, bottom y at rest and height.
OUTER_X, OUTER_Y, OUTER_H = 0.365, 0.0, 2.20
MIDDLE_X, MIDDLE_Y, MIDDLE_H = 0.31, 0.04, 2.20
INNER_X, INNER_Y, INNER_H = 0.25, 0.08, 2.22
# Lift chains either side of the free-lift cylinder: x and z in the mast frame, and the
# sheave height in the inner stage frame.
CHAIN_X, CHAIN_Z, CHAIN_TOP = 0.11, 0.10, 2.20
# Standing operator (operator_art.gd) turned to face left, -x, feet on the floor plate
# ribs and back against the backrest. Its frame: feet on y 0, x right, -z forward.
OPERATOR = Vector((-0.10, -0.17, 0.70))
OPERATOR_TURN = math.pi * 0.5
# Controls in the operator frame (operator_art.gd SEATS): the tiller under the left hand,
# a hub on a column tilted back about x with its knob at the operator_art "knob" point,
# and the control handle grip under the right hand.
TILLER = Vector((-0.184, 0.823, -0.319))
TILLER_TILT = 0.20
TILLER_R = 0.09
HANDLE = Vector((0.18, 0.845, -0.25))

TEAL = material("reach_teal", "1C7480", 0.34)
GRAPHITE = material("graphite", "4A4D53", 0.42)
POLY = material("poly_tread", "C99B4E", 0.55, specular=0.35)
BLUE = material("lamp_blue", "3D86FF", 0.2, emission=1.2)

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


def operator_matrix():
    return Matrix.Translation(OPERATOR) @ Matrix.Rotation(OPERATOR_TURN, 4, "Y")


def tube(w, h):
    return rounded_rect(w, h, min(w, h) * 0.42, 2)


def round_section(r, n=10):
    return [(math.cos(a) * r, math.sin(a) * r) for a in (math.tau * j / n for j in range(n))]


# ---------------------------------------------------------------- teal body


def footprint(y0, y1):
    """Plan outline of the body with its rounded corners, pushed from y0 to y1."""
    return plan("plan", fillet([(-SIDE, FRONT, 0.05), (-SIDE, REAR, 0.17), (SIDE, REAR, 0.17), (SIDE, FRONT, 0.05)],
        closed=True), y0, y1)


def block(name, x0, x1, z0, z1, y0, y1, r_across, r_along):
    """Box with its top edges rounded, by r_across along the x sides and r_along along the z ends."""
    solid = prism(name, fillet([(z0, y0, 0.0), (z0, y1, r_along), (z1, y1, r_along), (z1, y0, 0.0)], closed=True),
        x0, x1)
    cap = across("across", fillet([(x0, y0 - 0.01, 0.0), (x0, y1, r_across), (x1, y1, r_across), (x1, y0 - 0.01, 0.0)],
        closed=True), z0 - 0.01, z1 + 0.01)
    return intersect(solid, [cap])


def shell():
    """Power unit and compartment tub in one piece: the bulkhead at the back of the power
    unit, the cowl on the left, the drive unit housing and backrest tower on the right, and
    the floor between them open at the rear."""
    side = fillet([(FRONT, BOTTOM, 0.0), (FRONT, HOOD, 0.13), (CAB_FRONT, HOOD, 0.03), (CAB_FRONT, FLOOR, 0.0),
        (REAR, FLOOR, 0.04), (REAR, BOTTOM, 0.04)], closed=True)
    solid = prism("shell", side, -SIDE, SIDE)
    # Drive unit housing over the drive wheel, carrying the hood line back to the rear.
    housing = block("housing", HOUSING_IN, SIDE, CAB_FRONT - 0.05, REAR, FLOOR - 0.02, HOOD, 0.04, 0.07)
    solid = join("shell", [solid, housing])
    soften(solid, 0.008, 0)
    top = footprint(BOTTOM - 0.02, HOOD + 0.02)
    front = across("across", fillet([(-SIDE, BOTTOM - 0.02, 0.0), (-SIDE, HOOD, 0.085), (SIDE, HOOD, 0.085),
        (SIDE, BOTTOM - 0.02, 0.0)], closed=True), FRONT - 0.1, REAR + 0.1)
    intersect(solid, [top, front])
    pieces = [solid]
    # Bulkhead across the back of the power unit, the compartment's front wall.
    pieces.append(block("bulkhead", -SIDE, SIDE, BULKHEAD, CAB_FRONT, HOOD - 0.08, DASH, 0.07, 0.05))
    # Cowl in front of the operator, rounded into the rear corner of the body.
    cowl = block("cowl", -SIDE, COWL_IN, CAB_FRONT - 0.05, REAR, FLOOR - 0.02, COWL, 0.05, 0.06)
    pieces.append(intersect(cowl, [footprint(FLOOR - 0.05, COWL + 0.05)]))
    # Tower on the housing carrying the backrest.
    z = OPERATOR.z
    pieces.append(block("tower", HOUSING_IN + 0.04, 0.25, z - 0.14, z + 0.14, HOOD - 0.04, TOWER_TOP, 0.05, 0.05))

    def shape(p):
        # The power unit sides bulge a little mid-panel.
        if abs(p.x) > 0.42 and p.z < CAB_FRONT:
            u = (p.z - 0.08) / 0.30
            v = (p.y + 0.02) / 0.30
            p.x += (1.0 if p.x > 0 else -1.0) * 0.012 * max(0.0, 1.0 - u * u) * max(0.0, 1.0 - v * v)
        return p
    body = remesh_solid("Teal", pieces, 0.008, 12, TEAL, None, shape=shape)
    decimate_smooth(body, 9000)
    return body


def bumper():
    """Rubber bumper round the foot of the body and across the front."""
    parts = []
    path = densify(fillet([(-SIDE - 0.012, FRONT + 0.04, 0.0), (-SIDE - 0.012, REAR + 0.012, 0.18),
        (SIDE + 0.012, REAR + 0.012, 0.18), (SIDE + 0.012, FRONT + 0.04, 0.0)], step=math.pi / 16), 0.12)
    parts.append(sweep("bumper", [Vector((x, BOTTOM + 0.05, z)) for x, z in path], rounded_rect(0.09, 0.04, 0.014, 2),
        RUBBER, side=Vector((0, 1, 0))))
    parts.append(bevel(box("front_bumper", (0.0, BOTTOM + 0.05, FRONT - 0.01), (2 * SIDE - 0.1, 0.09, 0.04), RUBBER),
        0.012, 2))
    # Stops the mast backs onto when it pulls in.
    for s in (-1.0, 1.0):
        parts.append(bevel(box("mast_stop", (s * 0.30, -0.20, FRONT - 0.018), (0.09, 0.07, 0.04), RUBBER), 0.01, 2))
    return parts


def cream_doors():
    """Battery doors on both sides of the power unit, with vents and a recessed handle."""
    panels = []
    for s in (-1.0, 1.0):
        outline = fillet([(-0.13, -0.27, 0.05), (-0.13, 0.20, 0.06), (0.30, 0.20, 0.06), (0.30, -0.27, 0.05)],
            closed=True)
        panels.append(remesh_solid("Cream", [prism("door", outline, s * (SIDE - 0.03), s * (SIDE + 0.012))], 0.006, 8,
            CREAM, None))
    door = join("Cream", panels)
    decimate_smooth(door, 1400)
    parts = [door]
    for s in (-1.0, 1.0):
        for k in range(5):
            parts.append(bevel(box("vent", (s * (SIDE + 0.012), 0.10 - k * 0.035, 0.17), (0.008, 0.014, 0.20), DARK),
                0.003, 1))
        parts.append(bevel(box("handle", (s * (SIDE + 0.01), -0.05, -0.06), (0.02, 0.11, 0.05), DARK), 0.01, 2))
        parts.append(bevel(box("latch", (s * (SIDE + 0.014), 0.13, -0.06), (0.012, 0.03, 0.04), STEEL), 0.004, 1))
    return parts


def body_details():
    parts = []
    # Yellow band along the hood front edge and the warning strip across the front face.
    parts.append(bevel(box("hood_band", (0.0, HOOD - 0.10, FRONT - 0.004), (2 * SIDE - 0.18, 0.05, 0.012), YELLOW),
        0.005, 1))
    for s in (-1.0, 1.0):
        # Front lamps either side of the mast.
        parts.append(bevel(box("front_lamp", (s * 0.46, 0.05, FRONT - 0.004), (0.08, 0.05, 0.014), GLASS), 0.006, 1))
        # Tail lamps on the rear corners.
        parts.append(bevel(box("tail_lamp", (s * 0.44, -0.10, REAR + 0.003), (0.09, 0.045, 0.012), AMBER), 0.005, 1))
        parts.append(bevel(box("tail_bezel", (s * 0.44, -0.10, REAR - 0.003), (0.11, 0.062, 0.01), DARK), 0.004, 1))
    # Floor plate with rubber ribs between the cowl and the housing, open at the back as the step.
    x, w = (COWL_IN + HOUSING_IN) * 0.5, HOUSING_IN - COWL_IN
    parts.append(bevel(box("floor", (x, FLOOR + 0.008, 0.71), (w, 0.02, 0.62), DARK), 0.005, 1))
    for k in range(9):
        parts.append(box("rib", (x, FLOOR + 0.02, 0.45 + k * 0.065), (w - 0.06, 0.006, 0.022), RUBBER))
    parts.append(bevel(box("step_edge", (x, FLOOR + 0.004, REAR - 0.012), (w, 0.03, 0.03), YELLOW), 0.006, 1))
    # Display on the bulkhead top, angled up towards the operator.
    screen = Matrix.Translation((-0.22, DASH + 0.03, CAB_FRONT - 0.035)) @ Matrix.Rotation(-0.85, 4, "X")
    for name, size, mat, at in (("display", (0.20, 0.13, 0.04), DARK, 0.0), ("screen", (0.16, 0.09, 0.006), GLASS,
            0.022)):
        piece = bevel(box(name, (0.0, 0.0, at), size, mat), 0.008 if mat is DARK else 0.002, 1)
        piece.data.transform(screen)
        parts.append(piece)
    # Document tray on the hood top.
    tray = bevel(box("tray", (-0.12, HOOD + 0.004, -0.02), (0.46, 0.02, 0.26), RUBBER), 0.008, 1)
    parts.append(tray)
    for k in range(5):
        parts.append(box("tray_rib", (-0.12, HOOD + 0.016, -0.12 + k * 0.05), (0.40, 0.006, 0.014), DARK))
    # Key switch and emergency stop on the bulkhead top, by the operator's right hand.
    parts.append(cylinder("key_base", (-0.37, DASH + 0.006, 0.34), 0.026, 0.016, "y", 14, DARK))
    parts.append(bevel(box("key", (-0.37, DASH + 0.026, 0.34), (0.03, 0.026, 0.008), STEEL), 0.003, 1))
    parts.append(cylinder("stop_base", (-0.47, DASH + 0.01, 0.34), 0.04, 0.03, "y", 16, YELLOW))
    parts.append(cylinder("stop", (-0.47, DASH + 0.035, 0.34), 0.032, 0.03, "y", 16, material("stop_red", "C21E18",
        0.35)))
    return parts


def baselegs():
    """Both baselegs from inside the chassis to the tips, with a wheel arch over each load
    wheel and the track the reach rollers run in on the inside face."""
    pieces = []
    outline = fillet([(0.0, GROUND + 0.03, 0.0), (0.0, LEG_TOP, 0.0), (LEG_TIP + 0.12, LEG_TOP, 0.05),
        (LEG_TIP, GROUND + 0.10, 0.06), (LEG_TIP, GROUND + 0.03, 0.02)], closed=True)
    cutters = []
    for s in (-1.0, 1.0):
        pieces.append(prism("leg", outline, s * (LEG_X - LEG_W * 0.5), s * (LEG_X + LEG_W * 0.5)))
        cutters.append(cylinder("arch", (s * LEG_X, LOAD_HUB.y, LOAD_HUB.z), LOAD_R + 0.025, LEG_W + 0.1, "x", 40))
    legs = remesh_solid("Legs", pieces, 0.007, 6, TEAL, None, cutters)
    decimate_smooth(legs, 2400)
    parts = [legs]
    for s in (-1.0, 1.0):
        # Yellow nose over the front of each leg.
        nose = prism("nose", outline, s * (LEG_X - LEG_W * 0.5 - 0.006), s * (LEG_X + LEG_W * 0.5 + 0.006))
        displace(nose, lambda p: Vector((p.x, p.y + (0.006 if p.y > LEG_TOP - 0.01 else 0.0),
            p.z - (0.006 if p.z < LEG_TIP + 0.06 else 0.0))))
        intersect(nose, [box("front", (s * LEG_X, -0.3, LEG_TIP - 0.005), (0.3, 0.5, 0.19))])
        tip = remesh_solid("tip", [nose], 0.005, 4, YELLOW, None)
        decimate_smooth(tip, 500)
        parts.append(tip)
        # Roller track on the inner face.
        inner = s * (LEG_X - LEG_W * 0.5)
        parts.append(box("track", (inner - s * 0.002, -0.33, (LEG_TIP + 0.08 + FRONT) * 0.5),
            (0.006, 0.075, FRONT - LEG_TIP - 0.08), RUBBER))
        for y in (-0.37, -0.29):
            parts.append(bevel(box("track_lip", (inner - s * 0.008, y, (LEG_TIP + 0.08 + FRONT) * 0.5),
                (0.016, 0.012, FRONT - LEG_TIP - 0.08), STEEL), 0.003, 1))
        # Axle cap on the outside of each load wheel.
        parts.append(cylinder("axle", (s * (LEG_X + LEG_W * 0.5 + 0.004), LOAD_HUB.y, LOAD_HUB.z), 0.022, 0.012, "x",
            12, STEEL))
    return parts


# ---------------------------------------------------------------- compartment


def pads():
    """Vinyl backrest on the tower and the hip pad on the bulkhead at the operator's right."""
    z = OPERATOR.z
    back = prism("back", fillet([(z - 0.15, 0.42, 0.05), (z - 0.15, TOWER_TOP, 0.07), (z + 0.15, TOWER_TOP, 0.07),
        (z + 0.15, 0.42, 0.05)], closed=True), HOUSING_IN - 0.025, HOUSING_IN + 0.06)
    hip = across("hip", fillet([(-0.20, 0.28, 0.05), (-0.20, 0.60, 0.06), (0.02, 0.60, 0.06), (0.02, 0.28, 0.05)],
        closed=True), CAB_FRONT - 0.02, CAB_FRONT + 0.10)
    vinyl = remesh_solid("Pads", [back, hip], 0.006, 10, VINYL, None, factor=0.6)
    decimate_smooth(vinyl, 1400)
    return [vinyl]


def controls():
    """Tiller and control handle on the cowl top, modelled in the operator frame."""
    parts = []
    top = COWL - OPERATOR.y
    inner = COWL_IN - OPERATOR.x
    # Tiller: a boot on the cowl, a column tilted back, a hub and an arm out to the knob
    # (common.py steering_wheel's knob point, where operator_art puts the left palm).
    column = Matrix.Rotation(TILLER_TILT, 4, "X")
    axis = column @ Vector((0, 1, 0))
    length = (TILLER.y - top) / axis.y
    foot = TILLER - axis * length
    parts.append(cylinder("tiller_boot", (foot.x, top + 0.01, foot.z), 0.032, 0.03, "y", 14, RUBBER))
    parts.append(cylinder("tiller_column", (0, 0, 0), 0.02, length, "y", 12, DARK))
    parts[-1].data.transform(Matrix.Translation(TILLER - axis * (length * 0.5)) @ column)
    parts.append(cylinder("tiller_hub", (0, 0, 0), 0.042, 0.032, "y", 18, DARK))
    parts[-1].data.transform(Matrix.Translation(TILLER) @ column)
    parts.append(cylinder("tiller_cap", (0, 0, 0), 0.03, 0.008, "y", 16, YELLOW))
    parts[-1].data.transform(Matrix.Translation(TILLER + axis * 0.018) @ column)
    reach = TILLER_R / 1.4 * math.sqrt(2.0)
    arm = bevel(box("tiller_arm", (reach * 0.5, 0.004, 0.0), (reach, 0.018, 0.034), DARK), 0.007, 1)
    arm.data.transform(Matrix.Translation(TILLER) @ column @ Matrix.Rotation(-math.pi * 0.25, 4, "Y"))
    parts.append(arm)
    knob = lathe("tiller_knob", [(0.0, -0.03), (0.017, -0.03), (0.02, 0.0), (0.019, 0.022), (0.012, 0.03), (0.0, 0.032)],
        14, VINYL)
    knob.data.transform(Matrix.Translation(TILLER + column @ Vector((TILLER_R / 1.4, 0.03, TILLER_R / 1.4))) @ column)
    parts.append(knob)
    # Control handle: a pod on the cowl top reaching in over the floor, and a grip under
    # the right palm with thumb buttons and a yellow horn button at the front.
    h = HANDLE
    pod_top = h.y - 0.075
    parts.append(bevel(box("pod", (h.x, (top + pod_top) * 0.5, (inner - 0.10 + h.z + 0.05) * 0.5),
        (0.13, pod_top - top + 0.01, h.z + 0.05 - inner + 0.10), DARK), 0.02, 2))
    grip = fillet([(h.z + 0.06, pod_top - 0.005, 0.0), (h.z + 0.05, h.y + 0.03, 0.03), (h.z - 0.065, h.y + 0.035, 0.03),
        (h.z - 0.075, pod_top - 0.005, 0.0)], closed=True)
    parts.append(bevel(prism("grip", grip, h.x - 0.028, h.x + 0.028, VINYL), 0.014, 2))
    parts.append(cylinder("horn", (h.x, h.y + 0.012, h.z - 0.076), 0.012, 0.012, "z", 10, YELLOW))
    for k, y in enumerate((h.y + 0.02, h.y - 0.005)):
        parts.append(cylinder("button", (h.x - 0.03, y, h.z - 0.03), 0.009, 0.01, "x", 8, ORANGE if k == 0 else STEEL))
    parts.append(bevel(box("rocker", (h.x - 0.03, h.y + 0.01, h.z + 0.015), (0.01, 0.03, 0.025), STEEL), 0.004, 1))
    m = operator_matrix()
    for part in parts:
        part.data.transform(m)
    return parts


# ---------------------------------------------------------------- overhead guard


def guard():
    parts = []
    x_post = 0.50
    z_front, z_rear = 0.03, 0.95
    for s in (-1.0, 1.0):
        x = s * x_post
        # Front post up off the hood, roof rail, rear post down to the cab wall.
        foot = HOOD if s > 0 else COWL
        frame = densify(fillet([(z_front, HOOD - 0.01, 0.0), (z_front, ROOF, 0.14), (z_rear, ROOF, 0.14),
            (z_rear, foot - 0.01, 0.0)], step=math.pi / 16), 0.10)
        path = [Vector((x, y, z)) for z, y in frame]
        parts.append(sweep("frame", path, tube(0.07, 0.07), GRAPHITE))
        parts.append(bevel(box("foot", (x, HOOD + 0.008, z_front), (0.10, 0.02, 0.10), GRAPHITE), 0.008, 1))
        parts.append(bevel(box("foot", (x, foot + 0.008, z_rear), (0.10, 0.02, 0.10), GRAPHITE), 0.008, 1))
        # Grab handle on the rear post by the entry.
        if s < 0:
            grab = [Vector((x + 0.06, y, z_rear - 0.02)) for y in (0.92, 0.95, 1.38, 1.41)]
            grab[1].x += 0.04
            grab[2].x += 0.04
            parts.append(sweep("grab", grab, round_section(0.014, 8), YELLOW))
    # Cross tubes where the roof rails run straight.
    zf, zr = z_front + 0.14, z_rear - 0.14
    for z in (zf, zr):
        path = [Vector((x, ROOF, z)) for x in (-x_post, -0.2, 0.2, x_post)]
        parts.append(sweep("cross", path, tube(0.07, 0.066), GRAPHITE, side=Vector((0, 0, 1))))
    # Mesh roof between the tubes.
    span = zr - zf
    for k in range(9):
        x = -0.40 + k * 0.10
        parts.append(box("wire", (x, ROOF + 0.01, (zf + zr) * 0.5), (0.014, 0.014, span), GRAPHITE))
    for k in range(11):
        z = zf + span * (k + 1) / 12
        parts.append(box("wire", (0.0, ROOF + 0.024, z), (2 * x_post, 0.012, 0.012), GRAPHITE))
    # Work lamps on the front corners, beacon at the back, the blue floor spot facing back.
    for s in (-1.0, 1.0):
        parts.append(bevel(box("lamp", (s * 0.36, ROOF + 0.06, zf - 0.04), (0.09, 0.075, 0.07), DARK), 0.014, 2))
        parts.append(bevel(box("lamp_lens", (s * 0.36, ROOF + 0.06, zf - 0.076), (0.066, 0.052, 0.008), GLASS),
            0.003, 1))
    parts.append(cylinder("beacon_base", (0.30, ROOF + 0.05, zr), 0.062, 0.04, "y", 20, DARK))
    parts.append(lathe("beacon", [(0.0, 0.0), (0.055, 0.0), (0.055, 0.05), (0.045, 0.09), (0.0, 0.10)], 20, AMBER,
        Vector((0.30, ROOF + 0.07, zr))))
    spot = Matrix.Translation((-0.20, ROOF - 0.085, zr + 0.03)) @ Matrix.Rotation(0.7, 4, "X")
    for name, size, mat, at in (("spot", (0.08, 0.07, 0.08), DARK, 0.0), ("spot_lens", (0.056, 0.05, 0.008), BLUE,
            0.041)):
        piece = bevel(box(name, (0.0, 0.0, at), size, mat), 0.012 if mat is DARK else 0.002, 1)
        piece.data.transform(spot)
        parts.append(piece)
    parts.append(bevel(box("spot_arm", (-0.20, ROOF - 0.04, zr), (0.03, 0.05, 0.03), DARK), 0.006, 1))
    return parts


# ---------------------------------------------------------------- reach carriage (MastMount frame, not tilted)


def reach_frame():
    """Mast foot riding in the baseleg tracks: a cross member behind the rails and a shoe
    with two rollers on each side."""
    parts = []
    parts.append(bevel(box("cross", (0.0, 0.07, 0.30), (2 * 0.405, 0.09, 0.10), GRAPHITE), 0.012, 2))
    parts.append(bevel(box("plate", (0.0, 0.03, 0.17), (2 * 0.39, 0.03, 0.22), GRAPHITE), 0.008, 1))
    inner = LEG_X - LEG_W * 0.5
    for s in (-1.0, 1.0):
        # Side plate bolted to the outer rail, standing above the baseleg so the slide shows.
        side = fillet([(0.02, 0.02, 0.0), (0.02, 0.30, 0.04), (0.12, 0.42, 0.05), (0.30, 0.42, 0.04), (0.36, 0.30, 0.03),
            (0.36, 0.02, 0.0)], closed=True)
        parts.append(bevel(prism("shoe", side, s * (inner - 0.019), s * (inner - 0.003), GRAPHITE), 0.004, 1))
        for y in (0.20, 0.34):
            for z in (0.14, 0.24):
                parts.append(cylinder("bolt", (s * (inner - 0.001), y, z), 0.011, 0.008, "x", 6, STEEL))
        parts.append(bevel(box("stripe", (s * (inner - 0.001), 0.385, 0.20), (0.004, 0.03, 0.22), YELLOW), 0.002, 1))
        for z in (0.08, 0.30):
            parts.append(cylinder("roller", (s * (inner + 0.004), 0.07, z), 0.036, 0.014, "x", 16, STEEL))
            parts.append(cylinder("roller_hub", (s * (inner - 0.004), 0.07, z), 0.016, 0.02, "x", 10, DARK))
    # Eye of the reach cylinder, which sits in the chassis.
    parts.append(cylinder("reach_eye", (0.0, 0.06, 0.35), 0.04, 0.06, "z", 14, DARK))
    return parts


# ---------------------------------------------------------------- mast stages (each in its own frame at rest)


def rail(name, x, y0, height, width, depth, z):
    parts = [bevel(box(name, (x, y0 + height * 0.5, z), (width, height, depth), DARK), 0.012, 2)]
    parts.append(box("face", (x, y0 + height * 0.5, z - depth * 0.5 - 0.001), (width * 0.45, height - 0.08, 0.004),
        RUBBER))
    return parts


def mast_outer():
    """Outer rails on the reach frame, main lift cylinders behind them, and the ties."""
    parts = []
    top = OUTER_Y + OUTER_H
    for s in (-1.0, 1.0):
        x = s * OUTER_X
        parts += rail("rail", x, OUTER_Y, OUTER_H, 0.09, 0.12, 0.16)
        parts.append(bevel(box("cap", (x, top + 0.012, 0.17), (0.11, 0.026, 0.14), DARK), 0.01, 2))
        for y in (0.30, 0.42):
            parts.append(bevel(box("mark", (x, y, 0.099), (0.06, 0.05, 0.004), YELLOW), 0.002, 1))
        # Main lift cylinder; its rod is on the middle stage.
        parts.append(cylinder("barrel", (x, 0.88, 0.29), 0.042, 1.64, "y", 18, STEEL))
        parts.append(cylinder("barrel_foot", (x, 0.08, 0.29), 0.055, 0.08, "y", 18, DARK))
        parts.append(cylinder("gland", (x, 1.71, 0.29), 0.05, 0.05, "y", 18, DARK))
        parts.append(bevel(box("bracket", (x, 0.90, 0.24), (0.05, 0.06, 0.08), DARK), 0.008, 1))
        hose = [Vector((s * 0.33, y, 0.235 + 0.004 * math.sin(y * 3.0))) for y in (0.10, 0.6, 1.2, 1.8, 2.05)]
        parts.append(sweep("hose", hose, round_section(0.012, 8), RUBBER))
    parts.append(bevel(box("tie", (0.0, top - 0.04, 0.25), (2 * OUTER_X + 0.06, 0.06, 0.03), DARK), 0.008, 1))
    parts.append(bevel(box("foot", (0.0, 0.05, 0.25), (2 * OUTER_X + 0.06, 0.08, 0.05), DARK), 0.012, 1))
    parts.append(bevel(box("mid_tie", (0.0, 1.20, 0.25), (2 * OUTER_X, 0.05, 0.03), DARK), 0.008, 1))
    return parts


def mast_middle():
    parts = []
    top = MIDDLE_Y + MIDDLE_H
    for s in (-1.0, 1.0):
        x = s * MIDDLE_X
        parts += rail("rail", x, MIDDLE_Y, MIDDLE_H, 0.075, 0.10, 0.16)
        # Rods of the main lift cylinders, from deep in the barrel up to the crosshead.
        parts.append(cylinder("rod", (s * OUTER_X, (0.06 + top) * 0.5, 0.29), 0.024, top - 0.06, "y", 14, STEEL))
        parts.append(bevel(box("rod_head", (s * 0.36, top + 0.025, 0.27), (0.10, 0.05, 0.08), DARK), 0.01, 1))
    parts.append(bevel(box("crosshead", (0.0, top + 0.025, 0.25), (2 * 0.40, 0.05, 0.05), DARK), 0.01, 1))
    parts.append(bevel(box("tie", (0.0, MIDDLE_Y + 0.08, 0.225), (2 * MIDDLE_X, 0.05, 0.025), DARK), 0.008, 1))
    return parts


def mast_inner():
    """Inner rails with the free-lift cylinder in the middle and the chain sheaves on its head."""
    parts = []
    top = INNER_Y + INNER_H
    for s in (-1.0, 1.0):
        x = s * INNER_X
        parts += rail("rail", x, INNER_Y, INNER_H, 0.065, 0.09, 0.165)
        parts.append(cylinder("sheave", (s * CHAIN_X, CHAIN_TOP, CHAIN_Z + 0.055), 0.055, 0.035, "x", 20, DARK))
        parts.append(cylinder("sheave_hub", (s * CHAIN_X, CHAIN_TOP, CHAIN_Z + 0.055), 0.022, 0.05, "x", 10, STEEL))
    parts.append(cylinder("free_lift", (0.0, 0.68, 0.175), 0.045, 1.16, "y", 18, STEEL))
    parts.append(cylinder("free_foot", (0.0, INNER_Y + 0.05, 0.175), 0.058, 0.06, "y", 18, DARK))
    parts.append(cylinder("free_gland", (0.0, 1.28, 0.175), 0.052, 0.05, "y", 18, DARK))
    parts.append(cylinder("free_rod", (0.0, 1.70, 0.175), 0.026, 0.82, "y", 14, STEEL))
    parts.append(bevel(box("chain_head", (0.0, CHAIN_TOP, CHAIN_Z + 0.055), (2 * CHAIN_X + 0.06, 0.06, 0.05), DARK),
        0.01, 1))
    parts.append(bevel(box("tie", (0.0, top - 0.04, 0.215), (2 * INNER_X, 0.05, 0.02), DARK), 0.008, 1))
    parts.append(bevel(box("foot", (0.0, INNER_Y + 0.03, 0.20), (2 * INNER_X, 0.05, 0.04), DARK), 0.008, 1))
    return parts


# ---------------------------------------------------------------- carriage, carrier and forks


def carriage():
    """Fixed carriage in the carriage frame: plates with rollers into the inner rails, the
    fork bars behind the side-shift carrier, and a tall load backrest."""
    parts = []
    parts.append(bevel(box("top_bar", (0.0, 0.40, 0.05), (0.86, 0.09, 0.05), DARK), 0.012, 2))
    parts.append(bevel(box("bottom_bar", (0.0, 0.07, 0.05), (0.86, 0.07, 0.05), DARK), 0.012, 2))
    for s in (-1.0, 1.0):
        parts.append(bevel(box("plate", (s * INNER_X, 0.30, 0.10), (0.03, 0.60, 0.07), DARK), 0.006, 1))
        for y in (0.10, 0.52):
            parts.append(cylinder("roller", (s * INNER_X, y, 0.155), 0.034, 0.028, "x", 14, STEEL))
        parts.append(bevel(box("anchor", (s * CHAIN_X, 0.30, CHAIN_Z - 0.01), (0.05, 0.06, 0.03), DARK), 0.006, 1))
        parts.append(bevel(box("web", (s * CHAIN_X, 0.27, 0.07), (0.03, 0.12, 0.05), DARK), 0.006, 1))
    top = 1.15
    frame = fillet([(-0.42, 0.42, 0.0), (-0.42, top, 0.08), (0.42, top, 0.08), (0.42, 0.42, 0.0)], step=math.pi / 16)
    path = [Vector((x, y, 0.05)) for x, y in frame]
    parts.append(sweep("backrest", path, rounded_rect(0.045, 0.05, 0.016, 2), DARK, side=Vector((0, 0, 1))))
    for y in (0.70, 0.93):
        parts.append(bevel(box("rail", (0.0, y, 0.05), (0.80, 0.035, 0.035), DARK), 0.008, 1))
    for k in range(7):
        x = -0.30 + k * 0.10
        parts.append(bevel(box("upright", (x, (0.44 + top) * 0.5, 0.05), (0.022, top - 0.44, 0.026), DARK), 0.005, 1))
    # Fork camera under the top bar, looking along the forks.
    parts.append(bevel(box("camera", (0.0, 0.32, 0.015), (0.07, 0.05, 0.05), DARK), 0.01, 2))
    parts.append(cylinder("camera_lens", (0.0, 0.32, -0.012), 0.014, 0.008, "z", 12, GLASS))
    return parts


def carrier():
    """Side-shift fork bars in the backrest frame; the fork hooks hang on the top one."""
    parts = []
    for y, h in ((0.40, 0.09), (0.075, 0.06)):
        parts.append(bevel(box("bar", Vector((0.0, y, 0.0)) - CARRIER + Vector((0, 0, 0.01)), (0.80, h, 0.03),
            GRAPHITE), 0.01, 2))
    return parts


# ---------------------------------------------------------------- wheels (hub frame, axle +Y facing out)


def poly_wheel(radius, width, tread_mat, hub_mat, spokes=6):
    """Solid polyurethane wheel: rounded tread on a steel centre with a dark boss and bolts."""
    half = width * 0.5
    bead = radius * 0.66
    parts = []
    tread = [(bead, -half + 0.004), (radius * 0.95, -half), (radius, -half + 0.012), (radius, half - 0.012),
        (radius * 0.95, half), (bead, half - 0.004)]
    parts.append(lathe("tread", tread, 36, tread_mat))
    parts.append(cylinder("centre", (0.0, 0.0, 0.0), bead + 0.002, width - 0.012, "y", 28, hub_mat))
    parts.append(cylinder("boss", (0.0, half - 0.004, 0.0), radius * 0.30, 0.02, "y", 18, DARK))
    for k in range(spokes):
        a = math.tau * k / spokes
        parts.append(cylinder("bolt", (math.cos(a) * radius * 0.45, half - 0.004, math.sin(a) * radius * 0.45),
            radius * 0.05, 0.012, "y", 6, STEEL))
    return parts


def main():
    teal = shell()
    cab_parts = controls() + pads()
    others = bumper() + cream_doors() + body_details() + cab_parts
    legs = baselegs()
    guard_obj = join("Guard", guard())
    reach_obj = join("Reach", reach_frame())
    outer = join("MastOuter", mast_outer())
    middle = join("MastMiddle", mast_middle())
    inner = join("MastInner", mast_inner())
    carriage_obj = join("Carriage", carriage())
    carrier_obj = join("Carrier", carrier())
    fork_obj = join("Fork", compact.fork())
    tire_load = join("TireLoad", poly_wheel(LOAD_R, LOAD_W, POLY, STEEL, 4))
    tire_drive = join("TireDrive", poly_wheel(DRIVE_R, DRIVE_W, POLY, CREAM))
    tire_caster = join("TireCaster", poly_wheel(CASTER_R, CASTER_W, POLY, STEEL, 4))

    # Bake context: the truck posed at rest, mast pulled in, with the floor under it.
    floor = box("floor", (0.0, GROUND - 0.01, 0.0), (6.0, 0.02, 6.0))
    rest = Matrix.Translation(MAST)
    staged = [place(reach_obj, rest), place(outer, rest), place(middle, rest), place(inner, rest),
        place(carriage_obj, Matrix.Translation(CARRIAGE)), place(carrier_obj, Matrix.Translation(CARRIAGE + CARRIER))]
    for x in (-TINE_SPACING, TINE_SPACING):
        staged.append(place(fork_obj, Matrix.Translation(CARRIAGE + Vector((x, 0.0, -TINE[2] * 0.5)))))
    for hub, tire_obj in ((LOAD_HUB, tire_load), (Vector((-LOAD_HUB.x, LOAD_HUB.y, LOAD_HUB.z)), tire_load),
            (CASTER_HUB, tire_caster), (DRIVE_HUB, tire_drive)):
        staged.append(place(tire_obj, hub_matrix(hub, hub.x > 0.0)))
    # The large teal panels take no AO from the small parts on them, so their edges leave no
    # dark smudges across its large triangles.
    bake_ao([teal], legs + [guard_obj] + staged + [floor] + cab_parts, 0.22)
    bake_ao(legs, [teal] + staged + [floor], 0.16)
    bake_ao([guard_obj] + others, [teal] + legs + staged + [floor], 0.22)
    body = join("Body", [teal] + legs + others)
    bake_ao([reach_obj, outer, middle, inner, carriage_obj, carrier_obj, fork_obj], [], 0.12)
    for tire_obj in (tire_load, tire_drive, tire_caster):
        bake_ao([tire_obj], [], 0.05, floor=0.4)
    for obj in staged + [floor]:
        bpy.data.objects.remove(obj)

    export(OUT)


if __name__ == "__main__":
    main()
