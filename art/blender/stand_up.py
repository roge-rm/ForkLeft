"""Stand-up electric counterbalance for ForkLeft.

Run headless from the repo root:
    blender -b --factory-startup -P art/blender/stand_up.py -- [output.glb]

Same frame and finish as rough_heavy.py: Godot truck metres (x right, y up, z back, ground
at y = GROUND at rest), one mesh per part, ambient occlusion baked into COLOR_0. Parts are
Body, Guard, TireFront and TireRear in the truck frame and the tires in the hub frame (local
Y on the axle, out on the left wheel; the game turns the right ones over), plus a narrow
mast: MastOuter and MastInner in the MastMount frame and Carriage in the carriage frame, as
counterbalance.glb. The LPG fork fits the carriage, so there is no Fork.

The operator stands facing forward on the floor plate at OPERATOR, steering with the left
hand on the tiller knob and working the mast with the right hand on the control handle.
The compartment opens on the left, behind the console.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *  # noqa: E402,F401,F403
import compact  # noqa: E402
import counterbalance as lpg  # noqa: E402
import rough_heavy as rh  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = ARGS[0] if ARGS else os.path.join(ROOT, "art", "models", "stand_up.glb")

GROUND = -0.38
FX, FY, FZ, FR, FW = 0.45, -0.13, -0.64, 0.25, 0.18
RX, RY, RZ, RR, RW = 0.34, -0.20, 0.64, 0.18, 0.14
MAST = Vector((0.0, -0.376, -0.91))
# Hub travel the arches leave room for: 0.15 jounce and some axle roll.
LIFT = 0.19
# Top of the rear wells, 0.06 over the rear tire at full travel.
WELL_TOP = RY + RR + LIFT + 0.06

# Body: half width, underside, top of the battery box and compartment walls, back.
SIDE = 0.47
BOTTOM = -0.26
TOP = 0.46
REAR = 0.835
# Compartment: floor plate top, front wall (battery back), back wall, right wall inner face.
FLOOR = -0.21
COMP_FRONT = 0.16
COMP_BACK = 0.48
TRAY_BACK = 0.40
INNER_X = 0.26
# Operator's feet, facing -z, and the grips the hands hold (left tiller knob top, right
# handle top), in truck metres.
OPERATOR = Vector((0.0, FLOOR, 0.33))
TILLER_GRIP = Vector((-0.13, 0.70, 0.0))
HANDLE_GRIP = Vector((0.13, 0.70, 0.0))
ROOF = 1.63
# Rubber rub strip along the sides, above the drive tire arches.
STRIP_Y = 0.37
GUARD_X = 0.43
POST_Z = 0.73
ROOF_FRONT = -0.22
FRONT_FOOT = Vector((0.0, TOP + 0.03, -0.43))

GRAPHITE = lpg.GRAPHITE
LAMP_RED = lpg.RED
HAZARD = rh.HAZARD
PLUM = material("standup_plum", "6E3F7C", 0.34)
RIM = material("standup_rim", "CFCBC4", 0.4)
STOP_RED = material("stop_red", "C8231B", 0.35)
BLUE = material("lamp_blue", "3D86FF", 0.2, emission=1.2)

across = lpg.across
plan = lpg.plan
intersect = lpg.intersect
tube = rh.tube
round_section = rh.round_section
solid_lathe = rh.solid_lathe
densify_path = rh.densify_path


def front_z(y):
    """Battery box front face: raked back so the mast clears it at full back tilt."""
    return -0.60 + 0.19 * y


def well(name, grow=0.0, bottom=GROUND - 0.3):
    """Flat-topped well round a steered rear tire's swept barrel, clear of the tire at full
    travel; `grow` makes the housing round it."""
    reach = math.hypot(RR, RW * 0.5) + 0.025 + grow
    top = WELL_TOP + grow
    return [cylinder(name, (s * RX, (bottom + top) * 0.5, RZ), reach, top - bottom, "y", 48) for s in (-1.0, 1.0)]


def arch_cutters():
    cutters = []
    cutters += well("rear_arch")
    for s in (-1.0, 1.0):
        # Front: a slot round the drive tire, from rest up to full travel.
        r = FR + 0.025
        arc = [(FZ + r * math.cos(a), FY + LIFT + r * math.sin(a)) for a in (math.pi * k / 16 for k in range(17))]
        outline = [(FZ + r, GROUND - 0.3)] + arc + [(FZ - r, GROUND - 0.3)]
        x0, x1 = (0.33, 0.8) if s > 0 else (-0.8, -0.33)
        cutters.append(prism("front_arch", outline, x0, x1))
        # Pockets the tilt cylinders swing in.
        cutters.append(box("tilt_pocket", (s * 0.15, -0.02, -0.56), (0.11, 0.28, 0.32)))
    return cutters


# ---------------------------------------------------------------- plum body


def plum_body():
    pieces = []
    plan_outline = fillet([(-SIDE, -0.9, 0.0), (-SIDE, REAR, 0.14), (SIDE, REAR, 0.14), (SIDE, -0.9, 0.0)], closed=True)

    def clip(obj):
        return intersect(obj, [plan("plan", plan_outline, BOTTOM - 0.1, TOP + 0.1)])
    side = fillet([(front_z(BOTTOM), BOTTOM, 0.0), (front_z(TOP), TOP, 0.07), (COMP_FRONT, TOP, 0.03),
        (COMP_FRONT, BOTTOM, 0.0)], closed=True)
    battery = prism("battery", side, -SIDE, SIDE)
    pieces.append(intersect(battery, [across("across", fillet([(-SIDE, BOTTOM - 0.01, 0.03), (-SIDE, TOP, 0.06),
        (SIDE, TOP, 0.06), (SIDE, BOTTOM - 0.01, 0.03)], closed=True), -1.0, 0.5)]))
    pieces.append(clip(box("deck", (0.0, (BOTTOM + FLOOR - 0.012) * 0.5, (COMP_FRONT + REAR) * 0.5 - 0.01),
        (2 * SIDE, FLOOR - 0.012 - BOTTOM, REAR - COMP_FRONT + 0.02))))
    pieces.append(clip(box("right_wall", ((INNER_X + SIDE) * 0.5, (BOTTOM + TOP) * 0.5, (COMP_FRONT + REAR) * 0.5 - 0.01),
        (SIDE - INNER_X, TOP - BOTTOM, REAR - COMP_FRONT + 0.02))))
    back = prism("back", fillet([(COMP_BACK, BOTTOM, 0.0), (COMP_BACK, TOP, 0.03), (REAR, TOP, 0.06), (REAR, BOTTOM, 0.0)],
        closed=True), -SIDE, SIDE)
    pieces.append(clip(back))
    # Wheel housings closing the rear wells off from the compartment.
    for housing in well("housing", 0.03, FLOOR - 0.03):
        pieces.append(intersect(housing, [box("keep", (0.0, 0.0, 0.3), (2 * SIDE - 0.01, 2.0, 1.0))]))
    body = remesh_solid("Plum", pieces, 0.008, 10, PLUM, None, arch_cutters())
    decimate_smooth(body, 7000)
    return body


# ---------------------------------------------------------------- graphite lid, console, pads


def lid():
    """Graphite battery lid over the box top, wrapping a little way down its edges."""
    z0 = front_z(TOP) + 0.004
    side = fillet([(z0, TOP - 0.015, 0.0), (z0, TOP + 0.03, 0.025), (0.0, TOP + 0.03, 0.0), (0.0, TOP - 0.015, 0.0)],
        closed=True)
    solid = prism("lid", side, -SIDE - 0.006, SIDE + 0.006)
    front_view = fillet([(-SIDE - 0.006, TOP - 0.02, 0.0), (-SIDE - 0.006, TOP + 0.03, 0.03), (SIDE + 0.006, TOP + 0.03, 0.03),
        (SIDE + 0.006, TOP - 0.02, 0.0)], closed=True)
    top_view = fillet([(-SIDE - 0.006, z0 - 0.01, 0.05), (-SIDE - 0.006, 0.05, 0.0), (SIDE + 0.006, 0.05, 0.0),
        (SIDE + 0.006, z0 - 0.01, 0.05)], closed=True)
    intersect(solid, [across("across", front_view, -1.0, 0.1), plan("plan", top_view, TOP - 0.1, TOP + 0.1)])
    part = remesh_solid("Lid", [solid], 0.005, 5, GRAPHITE, None)
    decimate_smooth(part, 1400)
    return part


def console():
    """Graphite console across the back of the battery box, its top sloping up towards the
    operator, its back face running down into the compartment's front wall."""
    side = fillet([(-0.20, TOP - 0.02, 0.0), (-0.20, 0.54, 0.05), (0.02, 0.595, 0.06), (0.135, 0.60, 0.03),
        (COMP_FRONT + 0.012, 0.50, 0.03), (COMP_FRONT + 0.012, TOP - 0.02, 0.0)], closed=True)
    solid = prism("console", side, -0.42, 0.42)
    front_view = fillet([(-0.42, TOP - 0.03, 0.0), (-0.42, 0.62, 0.07), (0.42, 0.62, 0.07), (0.42, TOP - 0.03, 0.0)],
        closed=True)
    intersect(solid, [across("across", front_view, -0.4, 0.4)])
    # Front wall panel below it, down to the floor.
    wall = box("front_wall", (0.0, (FLOOR + TOP) * 0.5, COMP_FRONT + 0.006), (2 * INNER_X + 0.04, TOP - FLOOR, 0.012))
    part = remesh_solid("Console", [solid, wall], 0.006, 8, GRAPHITE, None)
    decimate_smooth(part, 1800)
    return part


def pads():
    """Vinyl backrest on the back wall and thigh pad on the front wall, with their brackets."""
    parts = []
    back = fillet([(COMP_BACK - 0.03, 0.32, 0.03), (COMP_BACK - 0.04, 0.74, 0.04), (COMP_BACK + 0.03, 0.75, 0.03),
        (COMP_BACK + 0.03, 0.31, 0.02)], closed=True)
    # The backrest curves round the operator (the shape in remesh_solid below).
    rest = prism("backrest", back, -0.20, 0.20)
    thigh = prism("thigh", fillet([(COMP_FRONT + 0.008, 0.20, 0.0), (COMP_FRONT + 0.008, 0.44, 0.0),
        (COMP_FRONT + 0.042, 0.43, 0.02), (COMP_FRONT + 0.042, 0.21, 0.02)], closed=True), -0.17, 0.17)
    padding = remesh_solid("Pads", [rest, thigh], 0.006, 10, VINYL, None, factor=0.6,
        shape=lambda p: p - Vector((0, 0, 0.6 * p.x * p.x)) if p.z > 0.3 else p)
    decimate_smooth(padding, 1600)
    parts.append(padding)
    # Backrest bracket off the back wall top.
    parts.append(bevel(box("rest_bracket", (0.0, TOP + 0.10, COMP_BACK + 0.05), (0.22, 0.24, 0.03), DARK), 0.008, 1))
    for s in (-1.0, 1.0):
        parts.append(bevel(box("rest_foot", (s * 0.08, TOP + 0.012, COMP_BACK + 0.09), (0.05, 0.025, 0.10), DARK), 0.006, 1))
    return parts


def coaming():
    """Padded rim round the compartment's open edges, along the wall tops."""
    corner = 0.04
    path2 = fillet([(INNER_X + 0.02, COMP_FRONT + 0.03, 0.0), (INNER_X + 0.02, COMP_BACK - 0.02, corner),
        (-SIDE + 0.02, COMP_BACK - 0.02, 0.0)])
    path = [Vector((x, TOP + 0.012, z)) for x, z in densify(path2, 0.08)]
    rim = sweep("coaming", path, rounded_rect(0.035, 0.06, 0.016, 2), VINYL, side=Vector((0, 1, 0)))
    return [rim]


def floor_plate():
    """Ribbed rubber floor pedal on a steel tray, the tray running out over the sill on the
    left, a yellow nosing on the sill edge."""
    parts = []
    y = FLOOR - 0.008
    # Everything stays ahead of TRAY_BACK, clear of the steered tires' swept wells.
    mid = (COMP_FRONT + TRAY_BACK) * 0.5
    length = TRAY_BACK - COMP_FRONT
    parts.append(bevel(box("tray", (-0.105, y - 0.006, mid), (0.73, 0.016, length), DARK), 0.004, 1))
    parts.append(bevel(box("pedal", (0.0, y, mid + 0.005), (0.44, 0.012, length - 0.03), RUBBER), 0.004, 1))
    for k in range(8):
        parts.append(box("rib", (0.0, FLOOR - 0.005, COMP_FRONT + 0.03 + k * 0.027), (0.40, 0.006, 0.012), RUBBER))
    parts.append(bevel(box("hinge", (0.0, y - 0.002, COMP_FRONT + 0.012), (0.44, 0.018, 0.02), STEEL), 0.004, 1))
    parts.append(bevel(box("nosing", (-SIDE - 0.002, y - 0.022, mid), (0.03, 0.05, length - 0.02), HAZARD), 0.006, 1))
    for k in range(3):
        parts.append(box("sill_tread", (-0.40, FLOOR - 0.004, COMP_FRONT + 0.05 + k * 0.07), (0.10, 0.006, 0.03), STEEL))
    return parts


# ---------------------------------------------------------------- controls


def tiller():
    """Small dished steering disc on a short column, tipped towards the operator, with an
    upright knob whose top is the left-hand grip."""
    parts = []
    tip = Matrix.Rotation(0.42, 4, "X")
    normal = tip @ Vector((0, 1, 0))
    knob_h = 0.05
    disc_r = 0.085
    # Knob stands on the disc's back edge.
    knob_base = TILLER_GRIP - normal * (knob_h + 0.012)
    centre = knob_base - tip @ Vector((0, 0, disc_r * 0.78))
    frame = Matrix.Translation(centre) @ tip
    disc = lathe("tiller_disc", [(0.0, 0.012), (disc_r - 0.01, 0.012), (disc_r, 0.0), (disc_r - 0.01, -0.012),
        (0.03, -0.014), (0.0, -0.014)], 32, GRAPHITE)
    disc.data.transform(frame)
    parts.append(disc)
    rim = [frame @ Vector((math.cos(a) * disc_r, 0.0, math.sin(a) * disc_r)) for a in (math.tau * k / 32 for k in range(32))]
    parts.append(sweep("tiller_rim", rim, round_section(0.012, 8), VINYL, side=normal, caps=False, closed=True))
    knob = solid_lathe("tiller_knob", [(0.0, 0.0), (0.017, 0.0), (0.017, knob_h - 0.012), (0.014, knob_h - 0.003),
        (0.0, knob_h)], 16, VINYL)
    knob.data.transform(Matrix.Translation(knob_base) @ tip)
    parts.append(knob)
    parts.append(cylinder("knob_collar", (0, 0, 0), 0.02, 0.012, "y", 14, STEEL))
    parts[-1].data.transform(Matrix.Translation(knob_base + normal * 0.004) @ tip)
    # Column down into the console top.
    column = cylinder("tiller_column", (0, 0, 0), 0.026, 0.10, "y", 16, DARK)
    column.data.transform(Matrix.Translation(centre - normal * 0.06) @ tip)
    parts.append(column)
    parts.append(cylinder("tiller_boot", (0, 0, 0), 0.045, 0.03, "y", 18, RUBBER, radius2=0.03))
    parts[-1].data.transform(Matrix.Translation(centre - normal * 0.10) @ tip)
    return parts


def control_handle():
    """Multi-function handle: a stalk off the console carrying a rounded palm grip, with lift,
    tilt and horn buttons on its front for the fingers."""
    parts = []
    g = HANDLE_GRIP
    base = Vector((g.x + 0.01, 0.585, g.z - 0.11))
    head = g + Vector((0.0, -0.035, -0.01))
    path = densify_path([base, base + Vector((0, 0.04, 0.01)), head + Vector((0, -0.03, 0.0)), head], 3)
    parts.append(sweep("handle_stalk", path, round_section(0.018, 12), DARK))
    pod = fillet([(-0.05, -0.03, 0.0), (-0.065, 0.015, 0.025), (-0.02, 0.035, 0.03), (0.06, 0.03, 0.03), (0.07, -0.02, 0.02),
        (0.03, -0.035, 0.0)], closed=True)
    grip = prism("handle_grip", [(z, y) for z, y in pod], -0.03, 0.03)
    grip.data.transform(Matrix.Translation(head))
    grip = remesh_solid("Grip", [grip], 0.004, 6, VINYL, None, factor=0.6)
    decimate_smooth(grip, 500)
    parts.append(grip)
    # Finger buttons on the front slope and a thumb rocker on the inner side.
    for i, (dx, mat) in enumerate(((-0.012, ORANGE), (0.012, ORANGE))):
        b = cylinder("lift_button", (0, 0, 0), 0.009, 0.012, "y", 12, mat)
        b.data.transform(Matrix.Translation(head + Vector((dx, 0.012, -0.058))) @ Matrix.Rotation(-0.9, 4, "X"))
        parts.append(b)
    b = cylinder("horn_button", (0, 0, 0), 0.011, 0.01, "y", 12, STOP_RED)
    b.data.transform(Matrix.Translation(head + Vector((0.0, -0.012, -0.07))) @ Matrix.Rotation(-1.4, 4, "X"))
    parts.append(b)
    parts.append(bevel(box("thumb_rocker", head + Vector((-0.032, 0.012, -0.03)), (0.008, 0.016, 0.03), GRAPHITE), 0.003, 1))
    parts.append(cylinder("handle_boot", (base.x, base.y - 0.004, base.z), 0.036, 0.02, "y", 16, RUBBER, radius2=0.024))
    return parts


def dash():
    """Console top: display, key, emergency stop and the hour meter."""
    parts = []
    at = Matrix.Translation((0.0, 0.592, -0.03)) @ Matrix.Rotation(-0.18, 4, "X")
    for obj in (bevel(box("display_bezel", (0, 0, 0), (0.15, 0.02, 0.085), DARK), 0.008, 1),
            box("display", (0.0, 0.011, 0.0), (0.12, 0.004, 0.06), GLASS)):
        obj.data.transform(at)
        parts.append(obj)
    parts.append(cylinder("stop_base", (0.31, 0.585, -0.05), 0.032, 0.03, "y", 16, HAZARD))
    parts.append(lathe("stop_button", [(0.0, 0.0), (0.034, 0.0), (0.036, 0.016), (0.026, 0.028), (0.0, 0.032)], 20,
        STOP_RED, Vector((0.31, 0.598, -0.05))))
    parts.append(cylinder("key_ring", (-0.31, 0.578, -0.06), 0.022, 0.016, "y", 14, STEEL))
    parts.append(bevel(box("key", (-0.31, 0.60, -0.06), (0.008, 0.035, 0.022), DARK), 0.003, 1))
    return parts


# ---------------------------------------------------------------- details


def details():
    parts = []
    # Black rubber rub strips along both sides; the left one stops at the opening.
    for s in (-1.0, 1.0):
        z1 = REAR - 0.16
        z0 = front_z(STRIP_Y) + 0.03
        runs = [(z0, z1)] if s > 0 else [(z0, COMP_FRONT - 0.02), (COMP_BACK + 0.02, z1)]
        for a, b in runs:
            parts.append(bevel(box("rub_strip", (s * (SIDE + 0.008), STRIP_Y, (a + b) * 0.5), (0.03, 0.06, b - a), RUBBER),
                0.01, 2))
    # Rear: bumper with hazard stripes, lamp clusters, the counterweight lifting eyes.
    # The bumper stays between the steered tires' swept wells.
    bumper = fillet([(-0.19, REAR - 0.05, 0.0), (-0.19, REAR + 0.03, 0.03), (0.19, REAR + 0.03, 0.03),
        (0.19, REAR - 0.05, 0.0)], closed=True)
    parts.append(bevel(plan("bumper", bumper, BOTTOM - 0.005, -0.10), 0.01, 2))
    parts[-1].data.materials.append(RUBBER)
    parts += rh.hazard_panel(REAR + 0.032, -0.235, -0.125, 0.03, 0.175)
    for s in (-1.0, 1.0):
        x = s * 0.26
        parts.append(bevel(box("lamp_bezel", (x, 0.27, REAR - 0.012), (0.10, 0.22, 0.03), DARK), 0.012, 2))
        parts.append(bevel(box("lamp_amber", (x, 0.335, REAR + 0.004), (0.07, 0.05, 0.012), AMBER), 0.005, 1))
        parts.append(bevel(box("lamp_red", (x, 0.245, REAR + 0.004), (0.07, 0.10, 0.012), LAMP_RED), 0.005, 1))
        parts.append(cylinder("lift_eye", (s * 0.12, TOP + 0.015, 0.72), 0.03, 0.03, "y", 14, DARK))
        parts.append(cylinder("lift_eye_hole", (s * 0.12, TOP + 0.031, 0.72), 0.014, 0.004, "y", 10, RUBBER))
    # Battery access door on the right side: dark seam frame and a recessed pull.
    x = SIDE + 0.002
    z0, z1, y0, y1 = -0.30, 0.08, -0.16, 0.30
    for a, b, c, d in ((z0, z1, y0, y0), (z0, z1, y1, y1), (z0, z0, y0, y1), (z1, z1, y0, y1)):
        parts.append(box("door_seam", (x, (c + d) * 0.5, (a + b) * 0.5), (0.006, d - c + 0.008, b - a + 0.008), DARK))
    parts.append(bevel(box("door_pull", (x + 0.004, 0.22, -0.11), (0.012, 0.035, 0.12), DARK), 0.006, 1))
    # Louvred vent and the charging socket on the left side.
    x = -SIDE - 0.002
    parts.append(bevel(box("vent", (x, 0.05, -0.12), (0.012, 0.16, 0.20), DARK), 0.006, 1))
    for k in range(5):
        parts.append(bevel(box("vent_slat", (x - 0.006, -0.01 + k * 0.03, -0.12), (0.01, 0.012, 0.18), GRAPHITE), 0.003, 1))
    parts.append(bevel(box("socket", (x - 0.03, 0.24, -0.14), (0.06, 0.08, 0.10), (STEEL)), 0.01, 2))
    parts.append(bevel(box("socket_handle", (x - 0.068, 0.24, -0.14), (0.02, 0.05, 0.09), STOP_RED), 0.006, 1))
    parts.append(sweep("socket_cable", [Vector((x - 0.03, 0.20, -0.14)), Vector((x - 0.03, 0.15, -0.14)),
        Vector((x - 0.01, 0.11, -0.14))], round_section(0.014, 8), RUBBER))
    # Mast frame between the drive tires.
    frame = prism("mast_frame", [(-0.70, BOTTOM - 0.04), (-0.675, -0.14), (-0.60, -0.14), (-0.60, BOTTOM - 0.04)],
        -0.23, 0.23, DARK)
    parts.append(bevel(frame, 0.012, 2))
    return parts


# ---------------------------------------------------------------- overhead guard


def guard():
    """Tube guard: front posts off the lid's front corners leaning back into the roof rails,
    straight rear posts on the back wall, a slatted roof, lamps, beacon and the entry grab."""
    parts = []
    for s in (-1.0, 1.0):
        x = s * GUARD_X
        frame = densify(fillet([(FRONT_FOOT.z, FRONT_FOOT.y - 0.01, 0.0), (ROOF_FRONT - 0.04, ROOF, 0.20),
            (POST_Z, ROOF, 0.08), (POST_Z, TOP + 0.02, 0.0)], step=math.pi / 16), 0.10)
        path = [Vector((x, y, z)) for z, y in frame]
        lengths = [0.0]
        for a, b in zip(path, path[1:]):
            lengths.append(lengths[-1] + (b - a).length)
        total = lengths[-1]

        def section(i, lengths=lengths, total=total):
            # Both posts deepen towards their feet.
            up = max(0.0, 1.0 - lengths[i] / 0.5)
            down = max(0.0, 1.0 - (total - lengths[i]) / 0.6)
            return tube(0.062, 0.066 + 0.05 * up ** 1.3 + 0.06 * down ** 1.3, 0.014)
        parts.append(sweep("frame", path, section, GRAPHITE))
        parts.append(bevel(box("front_foot", (x, FRONT_FOOT.y - 0.005, FRONT_FOOT.z), (0.10, 0.025, 0.15), GRAPHITE),
            0.01, 2))
        parts.append(bevel(box("rear_foot", (x, TOP + 0.022, POST_Z), (0.10, 0.025, 0.17), GRAPHITE), 0.01, 2))
        for k in range(2):
            parts.append(cylinder("foot_bolt", (x + s * 0.03, TOP + 0.038, POST_Z - 0.05 + k * 0.10), 0.01, 0.01, "y", 6,
                STEEL))
    for z in (ROOF_FRONT, POST_Z):
        path = [Vector((x, ROOF + 0.002, z)) for x in (-GUARD_X, -0.2, 0.2, GUARD_X)]
        parts.append(sweep("cross", path, tube(0.062, 0.06, 0.014), GRAPHITE, side=Vector((0, 0, 1))))
    # Crosswise roof slats, open enough to see the operator from above and behind.
    for k in range(7):
        z = ROOF_FRONT + 0.12 + k * (POST_Z - ROOF_FRONT - 0.24) / 6
        parts.append(bevel(box("slat", (0.0, ROOF + 0.004, z), (2 * GUARD_X - 0.03, 0.04, 0.035), GRAPHITE), 0.006, 1))
    for s in (-1.0, 1.0):
        parts.append(bevel(box("lamp", (s * 0.27, ROOF + 0.05, ROOF_FRONT - 0.01), (0.10, 0.08, 0.065), DARK), 0.014, 2))
        parts.append(bevel(box("lamp_lens", (s * 0.27, ROOF + 0.05, ROOF_FRONT - 0.045), (0.075, 0.056, 0.01), GLASS),
            0.003, 1))
    parts.append(cylinder("beacon_base", (0.24, ROOF + 0.05, POST_Z), 0.06, 0.04, "y", 20, DARK))
    parts.append(lathe("beacon", [(0.0, 0.0), (0.052, 0.0), (0.052, 0.05), (0.043, 0.088), (0.0, 0.096)], 20, AMBER,
        Vector((0.24, ROOF + 0.07, POST_Z))))
    # Blue pedestrian spot on the back cross tube, aimed down behind the truck.
    turn = Matrix.Translation((-0.15, ROOF - 0.03, POST_Z + 0.05)) @ Matrix.Rotation(0.6, 4, "X")
    for obj in (bevel(box("spot", (0, 0, 0), (0.08, 0.07, 0.07), DARK), 0.012, 2),
            cylinder("spot_lens", (0, 0, 0.037), 0.026, 0.008, "z", 14, BLUE)):
        obj.data.transform(turn)
        parts.append(obj)
    # Yellow grab handle up the inside of the left rear post, for stepping in.
    x = -GUARD_X + 0.035
    y0, y1 = 0.62, 1.10
    handle = [Vector((x, y0, POST_Z)), Vector((x + 0.01, y0 + 0.02, POST_Z - 0.065)), Vector((x + 0.01, y1 - 0.02,
        POST_Z - 0.065)), Vector((x, y1, POST_Z))]
    parts.append(sweep("grab", densify_path(handle), round_section(0.015, 10), HAZARD))
    return parts


# ---------------------------------------------------------------- narrow mast (MastMount frame)

RAIL_X = 0.29
INNER_X_RAIL = 0.225
OUTER_H = lpg.OUTER_H
INNER_H = lpg.INNER_H
CHAIN_X, CHAIN_Z = 0.13, 0.075
CARRIAGE_X = 0.34


def mast_outer():
    """Narrow outer rails with the nested middle channel, lift cylinders behind them, tilt
    cylinders off a cross member into the frame, hoses up the back."""
    parts = []
    for s in (-1.0, 1.0):
        x = s * RAIL_X
        parts.append(bevel(box("rail", (x, OUTER_H * 0.5, 0.06), (0.08, OUTER_H, 0.12), DARK), 0.012, 2))
        parts.append(box("channel", (x, OUTER_H * 0.5 - 0.02, -0.001), (0.04, OUTER_H - 0.12, 0.004), RUBBER))
        parts.append(bevel(box("middle", (s * (RAIL_X - 0.05), OUTER_H * 0.5 + 0.02, 0.055), (0.02, OUTER_H - 0.16, 0.10),
            DARK), 0.005, 1))
        parts.append(bevel(box("cap", (x, OUTER_H + 0.012, 0.10), (0.10, 0.034, 0.20), DARK), 0.012, 2))
        parts.append(bevel(box("mark", (x, 0.10, 0.121), (0.04, 0.12, 0.004), ORANGE), 0.002, 1))
        parts.append(cylinder("lift", (x, 0.84, 0.16), 0.034, 1.50, "y", 16, DARK))
        parts.append(cylinder("lift_rod", (x, 1.70, 0.16), 0.02, 0.24, "y", 12, STEEL))
        parts.append(cylinder("lift_foot", (x, 0.07, 0.16), 0.045, 0.10, "y", 16, DARK))
        parts.append(cylinder("lift_head", (x, 1.59, 0.16), 0.04, 0.05, "y", 16, DARK))
        parts.append(bevel(box("lift_cap", (x, 1.835, 0.15), (0.07, 0.03, 0.08), DARK), 0.008, 1))
        # Tilt cylinder: rod off the cross member, barrel back into the frame pocket.
        tilt = Matrix.Translation((s * 0.15, 0.36, 0.26)) @ Matrix.Rotation(math.pi * 0.5, 4, "X")
        barrel_obj = cylinder("tilt", (0, 0.05, 0), 0.034, 0.20, "y", 14, DARK)
        rod = cylinder("tilt_rod", (0, -0.09, 0), 0.015, 0.12, "y", 10, STEEL)
        for obj in (barrel_obj, rod):
            obj.data.transform(tilt)
            parts.append(obj)
        parts.append(cylinder("tilt_eye", (s * 0.15, 0.36, 0.14), 0.026, 0.06, "x", 12, DARK))
        hose = [Vector((s * 0.20, y, 0.15 + 0.004 * math.sin(y * 4.0))) for y in (0.10, 0.5, 1.0, 1.5, 1.85)]
        hose += [Vector((s * 0.20, 1.93, 0.12)), Vector((s * 0.20, 1.89, 0.07))]
        parts.append(sweep("hose", hose, round_section(0.012, 8), RUBBER))
        parts.append(cylinder("hose_sheave", (s * 0.20, 1.89, 0.115), 0.04, 0.03, "x", 18, DARK))
    parts.append(bevel(box("tilt_member", (0.0, 0.36, 0.12), (2 * RAIL_X - 0.06, 0.07, 0.04), DARK), 0.008, 1))
    parts.append(bevel(box("tie", (0.0, OUTER_H - 0.03, 0.185), (2 * RAIL_X - 0.04, 0.05, 0.03), DARK), 0.008, 1))
    parts.append(bevel(box("foot", (0.0, 0.045, 0.065), (2 * RAIL_X - 0.06, 0.08, 0.07), DARK), 0.012, 1))
    return parts


def mast_inner():
    parts = []
    for s in (-1.0, 1.0):
        x = s * INNER_X_RAIL
        parts.append(bevel(box("rail", (x, INNER_H * 0.5, 0.045), (0.055, INNER_H, 0.08), DARK), 0.01, 2))
        parts.append(box("face", (x, INNER_H * 0.5, 0.003), (0.026, INNER_H - 0.06, 0.004), RUBBER))
        # Chain sheave; the chain hangs from its front at (CHAIN_X, 1.60, CHAIN_Z).
        parts.append(cylinder("sheave", (s * CHAIN_X, 1.60, CHAIN_Z + 0.05), 0.05, 0.04, "x", 20, DARK))
        parts.append(cylinder("sheave_hub", (s * CHAIN_X, 1.60, CHAIN_Z + 0.05), 0.02, 0.055, "x", 10, STEEL))
    parts.append(bevel(box("crosshead", (0.0, 1.60, CHAIN_Z + 0.05), (2 * INNER_X_RAIL - 0.05, 0.05, 0.04), DARK), 0.01, 1))
    parts.append(bevel(box("top_tie", (0.0, INNER_H - 0.03, 0.06), (2 * INNER_X_RAIL - 0.05, 0.04, 0.03), DARK), 0.008, 1))
    parts.append(bevel(box("tie", (0.0, 0.10, 0.065), (2 * INNER_X_RAIL - 0.05, 0.06, 0.04), DARK), 0.01, 1))
    return parts


def carriage():
    """Narrow fork bars, side plates and load backrest, in the carriage frame. The LPG forks
    hook over the top bar at the same height."""
    parts = []
    w = 2 * CARRIAGE_X
    parts.append(bevel(box("top_bar", (0.0, 0.40, 0.02), (w, 0.09, 0.06), DARK), 0.012, 2))
    parts.append(bevel(box("bottom_bar", (0.0, 0.065, 0.02), (w, 0.07, 0.06), DARK), 0.012, 2))
    for s in (-1.0, 1.0):
        parts.append(bevel(box("plate", (s * 0.165, 0.23, 0.065), (0.03, 0.40, 0.06), DARK), 0.006, 1))
        parts.append(bevel(box("anchor", (s * CHAIN_X, 0.30, CHAIN_Z), (0.045, 0.05, 0.03), DARK), 0.006, 1))
        for y in (0.12, 0.40):
            parts.append(cylinder("roller", (s * 0.212, y, 0.065), 0.03, 0.026, "x", 14, STEEL))
    top = 0.92
    xr = CARRIAGE_X - 0.025
    frame = fillet([(-xr, 0.42, 0.0), (-xr, top, 0.08), (xr, top, 0.08), (xr, 0.42, 0.0)], step=math.pi / 16)
    path = [Vector((x, y, 0.02)) for x, y in frame]
    parts.append(sweep("backrest", path, rounded_rect(0.045, 0.05, 0.016, 2), DARK, side=Vector((0, 0, 1))))
    parts.append(bevel(box("rail", (0.0, 0.68, 0.02), (2 * xr, 0.04, 0.035), DARK), 0.008, 1))
    for k in range(4):
        x = -0.18 + k * 0.12
        parts.append(bevel(box("upright", (x, (0.44 + top) * 0.5, 0.02), (0.024, top - 0.44, 0.028), DARK), 0.005, 1))
    return parts


# ---------------------------------------------------------------- tires


def cushion(radius, width, holes):
    parts = lpg.cushion_tire(radius, width, holes)
    for part in parts:
        if part.name.split(".")[0] in ("wheel", "wheel_back", "hub"):
            part.data.materials[0] = RIM
    return parts


def main():
    body_plum = plum_body()
    shells = [lid(), console()]
    others = (shells + pads() + coaming() + floor_plate() + tiller() + control_handle() + dash() + details())
    guard_obj = join("Guard", guard())
    outer = join("MastOuter", mast_outer())
    inner = join("MastInner", mast_inner())
    carriage_obj = join("Carriage", carriage())
    fork_obj = join("Fork", compact.fork())
    tire_front = join("TireFront", cushion(FR, FW, 8))
    tire_rear = join("TireRear", cushion(RR, RW, 6))

    floor = box("floor", (0.0, GROUND - 0.01, 0.0), (6.0, 0.02, 6.0))
    rest = Matrix.Translation(MAST)
    carriage_at = MAST + Vector((0.0, 0.05, 0.0))
    staged = [place(outer, rest), place(inner, rest), place(carriage_obj, Matrix.Translation(carriage_at))]
    for x in (-lpg.TINE_SPACING, lpg.TINE_SPACING):
        staged.append(place(fork_obj, Matrix.Translation(carriage_at + Vector((x, 0.0, -lpg.TINE[2] * 0.5)))))
    for hub, tire_obj in ((Vector((FX, FY, FZ)), tire_front), (Vector((RX, RY, RZ)), tire_rear)):
        for right in (False, True):
            at = hub.copy()
            at.x = at.x if right else -at.x
            staged.append(place(tire_obj, hub_matrix(at, right)))
    bpy.data.objects.remove(fork_obj)
    # The plum shell takes no AO from the small parts on it, so their edges leave no dark
    # smudges across its large triangles.
    bake_ao([body_plum], shells + [guard_obj] + staged + [floor], 0.22)
    bake_ao(others + [guard_obj], [body_plum] + staged + [floor], 0.20)
    join("Body", [body_plum] + others)
    bake_ao([outer, inner, carriage_obj], [], 0.10)
    bake_ao([tire_front], [], 0.07, floor=0.35)
    bake_ao([tire_rear], [], 0.06, floor=0.35)
    for obj in staged + [floor]:
        bpy.data.objects.remove(obj)
    for obj in list(SCENE.objects):
        if obj.name not in ("Body", "Guard", "MastOuter", "MastInner", "Carriage", "TireFront", "TireRear"):
            print("dropping stray", obj.name)
            bpy.data.objects.remove(obj)
    export(OUT)


if __name__ == "__main__":
    main()
