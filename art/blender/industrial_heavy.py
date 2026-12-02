"""Heavy Diesel 7.5 t counterbalance for ForkLeft.

Run headless from the repo root:
    blender -b --factory-startup -P art/blender/industrial_heavy.py -- [output.glb]

Same frame and finish as diesel.py and rough_heavy.py: Godot truck metres (x right, y up,
z back, ground at y = GROUND in the playing pose), one mesh per part, ambient occlusion
baked into COLOR_0. Parts are Body, Guard, TireFront and TireRear. The tires are in the hub
frame (local Y on the axle, out on the left wheel; the game turns the right ones over). The
front tires are twins. The mast is gameplay geometry, so it only goes in the AO bake.
The heavy_orange and graphite materials are the repaintable ones.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import rough_heavy as rh  # noqa: E402
from common import *  # noqa: E402,F401,F403
import compact  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = ARGS[0] if ARGS else os.path.join(ROOT, "art", "models", "industrial_heavy.glb")

GRAPHITE = rh.GRAPHITE
LAMP_RED = rh.LAMP_RED
HAZARD = rh.HAZARD
ORANGE_PAINT = material("heavy_orange", "E0671F", 0.34)
RIM = material("rim_paint", "D9D3C3", 0.4)

across, plan, intersect = rh.across, rh.plan, rh.intersect
tube, round_section, densify_path = rh.tube, rh.round_section, rh.densify_path

# Hubs from truck.gd profile 8: front (x, z, radius, width), rear likewise, seat offset (0, 0.42, 0.30).
T = rh.spec(-0.65, (0.94, -1.32, 0.50, 0.32), (0.89, 1.32, 0.40, 0.28), -1.78, (0.0, 0.42, 0.30), lift=0.20)

# Orange body: mid body half width, counterweight half width, underside, step band top,
# counterweight front, top and back. The graphite hood under the seat sits at HOOD.
SIDE = 0.93
CW_SIDE = 0.99
BOTTOM = -0.30
STEP = 0.20
CW_FRONT, CW_TOP, REAR = 0.86, 1.22, 1.97
HOOD = 0.75
# Guard: roof tube centre, post line, rear post z (truck.gd guard roof 1.94..2.04, z -0.49..0.99).
ROOF = 1.965
GUARD_X = 0.79
POST_Z = 0.93
ROOF_FRONT = -0.44
# Front mudguard inner outline off the front hub, (z, y, fillet). The top leaves 0.05 m over
# the tire at full travel.
FENDER = [(-0.60, 0.15, 0.0), (-0.52, 0.75, 0.20), (0.46, 0.75, 0.20), (0.64, 0.04, 0.0)]
FENDER_TOP = T.fy + 0.75 + rh.FENDER_T
FRONT_FOOT = -1.10
STACK = Vector((0.62, CW_TOP, 1.10))
INTAKE = Vector((-0.62, CW_TOP, 1.10))
# Heavy mast rails (mast.gd configure_heavy), for the AO bake.
RAIL_X = 0.61


def cutters(front=True, rear=True):
    return rh.arch_cutters(T, FENDER, front, rear)


# ---------------------------------------------------------------- orange body and counterweight


def orange_body():
    # Mid body: step band behind the drive tires, a long diagonal up under the hood.
    side = fillet([(-0.74, BOTTOM, 0.0), (-0.74, STEP, 0.03), (-0.42, STEP, 0.08), (0.02, 0.56, 0.10),
        (CW_FRONT + 0.05, 0.56, 0.0), (CW_FRONT + 0.05, BOTTOM, 0.0)], closed=True)
    mid = prism("mid", side, -SIDE, SIDE)
    front_view = fillet([(-SIDE, BOTTOM - 0.01, 0.04), (-SIDE, 0.60, 0.05), (SIDE, 0.60, 0.05), (SIDE, BOTTOM - 0.01, 0.04)],
        closed=True)
    intersect(mid, [across("across", front_view, -0.9, 1.0)])
    # Counterweight: tall, wide and long, the top rolling down into a sloped back.
    cw_side = fillet([(CW_FRONT, BOTTOM, 0.0), (CW_FRONT, CW_TOP, 0.05), (1.56, CW_TOP, 0.30), (REAR, 0.62, 0.14),
        (REAR, BOTTOM + 0.08, 0.05), (REAR - 0.10, BOTTOM, 0.0)], closed=True)
    cw = prism("counterweight", cw_side, -CW_SIDE, CW_SIDE)
    cw_front = fillet([(-CW_SIDE, BOTTOM - 0.01, 0.04), (-CW_SIDE, CW_TOP, 0.16), (CW_SIDE, CW_TOP, 0.16),
        (CW_SIDE, BOTTOM - 0.01, 0.04)], closed=True)
    cw_plan = fillet([(-CW_SIDE, 0.70, 0.0), (-CW_SIDE, REAR, 0.42), (CW_SIDE, REAR, 0.42), (CW_SIDE, 0.70, 0.0)],
        closed=True)
    intersect(cw, [across("across", cw_front, 0.7, 2.1), plan("plan", cw_plan, -0.5, 1.3)])

    def shape(p):
        # Shallow recessed belt line along the counterweight sides at y 0.62.
        if CW_FRONT + 0.03 < p.z < 1.60 and abs(p.x) > CW_SIDE - 0.02:
            dent = math.exp(-((p.y - 0.62) / 0.014) ** 2)
            p.x -= math.copysign(0.009 * dent, p.x)
        # And a rubbing groove along the mid body sides.
        elif -0.70 < p.z < CW_FRONT and abs(p.x) > SIDE - 0.02:
            dent = math.exp(-((p.y - 0.02) / 0.016) ** 2)
            p.x -= math.copysign(0.010 * dent, p.x)
        return p
    body = remesh_solid("Orange", [mid, cw], 0.010, 8, ORANGE_PAINT, None, cutters(), shape=shape)
    decimate_smooth(body, 6400)
    return body


def bumper():
    """Dark bumper round the bottom of the counterweight, behind the rear tires."""
    outline = fillet([(-CW_SIDE - 0.012, 1.70, 0.0), (-CW_SIDE - 0.012, REAR + 0.03, 0.44),
        (CW_SIDE + 0.012, REAR + 0.03, 0.44), (CW_SIDE + 0.012, 1.70, 0.0)], closed=True)
    solid = plan("bumper", outline, BOTTOM - 0.03, -0.02)
    front_view = fillet([(-1.05, BOTTOM - 0.03, 0.05), (-1.05, -0.02, 0.0), (1.05, -0.02, 0.0), (1.05, BOTTOM - 0.03, 0.05)],
        closed=True)
    intersect(solid, [across("across", front_view, 1.6, 2.1)])
    part = remesh_solid("Bumper", [solid], 0.009, 8, DARK, None, cutters(front=False))
    decimate_smooth(part, 1000)
    return part


# ---------------------------------------------------------------- graphite upper body


def upper():
    """Hood under the seat, the riser above the step band, the bed between the drive tires
    and the inner fender walls."""
    pieces = []
    hood_side = fillet([(-0.02, 0.10, 0.0), (0.04, HOOD, 0.10), (CW_FRONT + 0.03, HOOD, 0.0), (CW_FRONT + 0.03, 0.10, 0.0)],
        closed=True)
    hood = prism("hood", hood_side, -0.88, 0.88)
    hood_front = fillet([(-0.88, 0.09, 0.0), (-0.88, HOOD, 0.08), (0.88, HOOD, 0.08), (0.88, 0.09, 0.0)], closed=True)
    intersect(hood, [across("across", hood_front, -0.2, 1.0)])
    pieces.append(hood)
    pieces.append(prism("riser", [(-0.76, -0.10), (-0.76, T.floor), (0.0, T.floor), (0.0, -0.10)], -0.86, 0.86))
    # The bed starts behind the heavy mast at full back tilt.
    pieces.append(prism("bed", [(-1.30, BOTTOM + 0.06), (-1.30, 0.42), (-1.12, T.floor), (-0.70, T.floor),
        (-0.70, BOTTOM + 0.06)], -0.71, 0.71))
    pieces += rh.inner_walls(T, FENDER, 0.71, 0.75, 0.10)
    part = remesh_solid("Graphite", pieces, 0.009, 10, GRAPHITE, None, cutters())
    decimate_smooth(part, 3200)
    return part


def cap():
    """Graphite deck over the counterweight top, rolling a little way down its back."""
    side = fillet([(CW_FRONT - 0.012, CW_TOP - 0.06, 0.0), (CW_FRONT - 0.012, CW_TOP + 0.03, 0.03),
        (1.50, CW_TOP + 0.03, 0.10), (1.62, CW_TOP - 0.03, 0.0), (1.62, CW_TOP - 0.12, 0.0),
        (CW_FRONT + 0.10, CW_TOP - 0.12, 0.0)], closed=True)
    solid = prism("cap", side, -CW_SIDE - 0.01, CW_SIDE + 0.01)
    front_view = fillet([(-CW_SIDE - 0.01, CW_TOP - 0.20, 0.0), (-CW_SIDE - 0.01, CW_TOP - 0.10, 0.0),
        (-CW_SIDE + 0.12, CW_TOP + 0.03, 0.06), (CW_SIDE - 0.12, CW_TOP + 0.03, 0.06), (CW_SIDE + 0.01, CW_TOP - 0.10, 0.0),
        (CW_SIDE + 0.01, CW_TOP - 0.20, 0.0)], closed=True)
    intersect(solid, [across("across", front_view, 0.7, 1.8)])
    part = remesh_solid("Cap", [solid], 0.008, 6, GRAPHITE, None)
    decimate_smooth(part, 1300)
    return part


# ---------------------------------------------------------------- cab


def cab():
    """Wide dash cowl, mast frame and tilt brackets, ribbed floor, steering wheel, levers and
    the LPG's seat, all moved with the cab offset like the operator."""
    parts = []
    move = Matrix.Translation(T.cab)
    # The LPG's dash pod, widened into a cowl across the front of the cab.
    # Its nose slopes down over the bed towards the mast, clear of it at full back tilt.
    cowl = fillet([(-1.30, 0.18, 0.0), (-1.30, 0.30, 0.04), (-0.74, 0.56, 0.10), (-0.66, 0.60, 0.05), (-0.49, 0.60, 0.05),
        (-0.455, 0.48, 0.04), (-0.475, 0.18, 0.0)], closed=True)
    pod = prism("cowl", cowl, -0.62, 0.62)
    pod_front = fillet([(-0.62, 0.15, 0.0), (-0.62, 0.52, 0.10), (-0.40, 0.60, 0.06), (0.40, 0.60, 0.06), (0.62, 0.52, 0.10),
        (0.62, 0.15, 0.0)], closed=True)
    intersect(pod, [across("across", pod_front, -1.4, -0.3)])
    pod.data.transform(move)
    pod = remesh_solid("Cowl", [pod], 0.008, 6, GRAPHITE, None)
    decimate_smooth(pod, 1200)
    parts.append(pod)
    # Dark frame between the drive tires carrying the mast pivots, clear of the heavy rails.
    m = T.mast
    frame = prism("frame", [(m.z + 0.28, m.y + 0.20), (m.z + 0.38, 0.36), (m.z + 0.50, 0.36), (m.z + 0.50, m.y + 0.20)],
        -0.50, 0.50, DARK)
    parts.append(bevel(frame, 0.014, 2))
    for s in (-1.0, 1.0):
        parts.append(bevel(box("tilt_bracket", (s * 0.44, m.y + 0.36, m.z + 0.42), (0.12, 0.13, 0.11), DARK), 0.012, 1))
        parts.append(cylinder("tilt_pin", (s * 0.44, m.y + 0.36, m.z + 0.40), 0.026, 0.15, "x", 10, STEEL))
    fy = T.floor
    parts.append(bevel(box("floor", (0.0, fy + 0.008, -0.33), (1.30, 0.016, 0.62)), 0.005, 1))
    parts[-1].data.materials.append(DARK)
    for k in range(9):
        parts.append(box("rib", (0.0, fy + 0.019, -0.59 + k * 0.057), (0.90, 0.008, 0.022), RUBBER))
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
    # Gauge pod on the left of the cowl.
    gauge = box("gauge", (0.0, 0.0, 0.0), (0.16, 0.008, 0.06), GLASS)
    gauge.data.transform(move @ Matrix.Translation((-0.34, 0.604, -0.585)) @ Matrix.Rotation(-0.22, 4, "X"))
    parts.append(gauge)
    # The LPG's seat, moved with the cab like the operator.
    for part in compact.seat():
        if part.name.startswith("arm"):
            bpy.data.objects.remove(part)
            continue
        part.data.transform(Matrix.Translation(T.cab + Vector((0.0, -0.005, 0.06))))
        parts.append(part)
    return parts


def details():
    parts = []
    # Radiator grille in the sloped counterweight back.
    parts.append(bevel(box("grille", (0.0, 0.40, REAR - 0.004), (0.62, 0.30, 0.024), DARK), 0.02, 3))
    for k in range(8):
        parts.append(bevel(box("louvre", (0.0, 0.285 + k * 0.033, REAR + 0.007), (0.56, 0.014, 0.014), GRAPHITE), 0.003, 1))
    # Engine outlet on the deck.
    parts.append(bevel(box("deck_grille", (0.0, CW_TOP + 0.026, 1.18), (0.86, 0.016, 0.36), DARK), 0.012, 2))
    for k in range(13):
        parts.append(bevel(box("deck_louvre", (-0.36 + k * 0.06, CW_TOP + 0.036, 1.18), (0.022, 0.012, 0.33), GRAPHITE),
            0.003, 1))
    # Tow jaw in the bumper.
    parts.append(bevel(box("tow_jaw", (0.0, BOTTOM + 0.12, REAR + 0.045), (0.26, 0.18, 0.06), DARK), 0.012, 2))
    parts.append(cylinder("tow_pin", (0.0, BOTTOM + 0.12, REAR + 0.06), 0.034, 0.24, "y", 12, STEEL))
    parts += rh.hazard_panel(REAR + 0.032, BOTTOM - 0.02, -0.03, 0.17, 0.58)
    for s in (-1.0, 1.0):
        # Lamp clusters in the counterweight back corners: amber, red and reversing.
        x = s * 0.47
        parts.append(bevel(box("lamp_bezel", (x, 0.40, REAR - 0.008), (0.16, 0.32, 0.03), DARK), 0.014, 2))
        parts.append(bevel(box("lamp_amber", (x, 0.505, REAR + 0.009), (0.12, 0.07, 0.012), AMBER), 0.005, 1))
        parts.append(bevel(box("lamp_red", (x, 0.40, REAR + 0.009), (0.12, 0.11, 0.012), LAMP_RED), 0.005, 1))
        parts.append(bevel(box("lamp_reverse", (x, 0.30, REAR + 0.009), (0.12, 0.06, 0.012), GLASS), 0.005, 1))
        # Lifting eyes on the counterweight top corners.
        parts.append(cylinder("lift_eye", (s * 0.80, CW_TOP + 0.02, 1.40), 0.06, 0.035, "x", 14, DARK))
        # Louvred engine panel on each counterweight side.
        x = s * (CW_SIDE + 0.002)
        parts.append(bevel(box("side_grille", (x, 0.90, 1.20), (0.016, 0.22, 0.46), DARK), 0.01, 2))
        for k in range(5):
            parts.append(bevel(box("side_louvre", (x + s * 0.008, 0.81 + k * 0.042, 1.20), (0.012, 0.016, 0.42), GRAPHITE),
                0.003, 1))
        parts.append(bevel(box("side_marker", (s * (CW_SIDE + 0.006), 1.05, CW_FRONT + 0.12), (0.014, 0.05, 0.09), AMBER),
            0.004, 1))
        # Grab rail up the counterweight front beside the seat.
        y0, y1 = 0.82, 1.14
        rail = [Vector((s * 0.86, y0, CW_FRONT - 0.005)), Vector((s * 0.86, y0 + 0.02, CW_FRONT - 0.06)),
            Vector((s * 0.86, y1 - 0.02, CW_FRONT - 0.06)), Vector((s * 0.86, y1, CW_FRONT - 0.005))]
        parts.append(sweep("rail", densify_path(rail), round_section(0.016, 10), HAZARD))
        # Head lamps in square housings on the front mudguards.
        z = T.fz - 0.30
        parts.append(bevel(box("head_housing", (s * T.fx, FENDER_TOP + 0.07, z), (0.22, 0.14, 0.14), DARK), 0.016, 2))
        parts.append(bevel(box("head_lens", (s * T.fx, FENDER_TOP + 0.07, z - 0.072), (0.18, 0.10, 0.01), GLASS), 0.003, 1))
        parts.append(bevel(box("indicator", (s * (T.fx + 0.15), FENDER_TOP + 0.05, z - 0.03), (0.05, 0.05, 0.05), AMBER),
            0.006, 1))
        # Dark sill and tie-down lug under the mid body.
        parts.append(bevel(box("sill", (s * (SIDE - 0.01), BOTTOM + 0.025, 0.08), (0.05, 0.07, 1.40), DARK), 0.01, 1))
    # Fuel filler on the left, hydraulic oil filler on the right of the mid body.
    parts.append(cylinder("fuel_ring", (-(SIDE + 0.002), 0.12, 0.40), 0.07, 0.02, "x", 20, DARK))
    parts.append(cylinder("fuel_cap", (-(SIDE + 0.014), 0.12, 0.40), 0.05, 0.022, "x", 16, STEEL))
    parts.append(bevel(box("oil_cap", (SIDE + 0.008, 0.12, 0.40), (0.02, 0.10, 0.10), DARK), 0.008, 1))
    parts.append(bevel(box("sight_glass", (SIDE + 0.008, 0.30, 0.40), (0.02, 0.10, 0.03), GLASS), 0.004, 1))
    return parts


def exhaust():
    """Twin-wall exhaust stack on the right behind the guard post, cyclone pre-cleaner on the left."""
    parts = []
    s = STACK
    parts.append(bevel(box("muffler", (s.x, CW_TOP + 0.11, s.z), (0.22, 0.16, 0.24), DARK), 0.025, 2))
    top = ROOF + 0.16
    path = [Vector((s.x, CW_TOP + 0.15, s.z)), Vector((s.x, top - 0.08, s.z))]
    path += [Vector((s.x, top - 0.08 + 0.07 * math.sin(a), s.z + 0.07 - 0.07 * math.cos(a)))
        for a in (math.radians(15.0 * k) for k in range(1, 5))]
    parts.append(sweep("stack", path, round_section(0.05, 14), STEEL))
    parts.append(bevel(box("shield", (s.x, 1.55, s.z), (0.14, 0.50, 0.14), DARK), 0.02, 2))
    for y in (1.36, 1.48, 1.60, 1.72):
        parts.append(bevel(box("shield_slot", (s.x, y, s.z + 0.071), (0.09, 0.02, 0.004), GRAPHITE), 0.002, 1))
    for y in (1.40, 1.72):
        parts.append(sweep("stack_clamp", [Vector((s.x + 0.0, y, s.z - 0.06)), Vector((GUARD_X + 0.02, y, POST_Z + 0.05))],
            tube(0.024, 0.032), DARK, side=Vector((0, 1, 0))))
    i = INTAKE
    parts.append(sweep("intake", [Vector((i.x, CW_TOP + 0.02, i.z)), Vector((i.x, 1.46, i.z))], round_section(0.042, 12),
        DARK))
    parts.append(cylinder("cleaner_collar", (i.x, 1.48, i.z), 0.054, 0.04, "y", 16, DARK))
    parts.append(rh.solid_lathe("cleaner", [(0.0, 1.50), (0.095, 1.50), (0.095, 1.63), (0.083, 1.66), (0.0, 1.67)], 20,
        GRAPHITE, Vector((i.x, 0, i.z))))
    parts.append(cylinder("cleaner_bowl", (i.x, 1.485, i.z), 0.078, 0.04, "y", 16, DARK))
    parts.append(sweep("intake_clamp", [Vector((i.x, 1.36, i.z - 0.04)), Vector((-GUARD_X - 0.02, 1.36, POST_Z + 0.05))],
        tube(0.024, 0.032), DARK, side=Vector((0, 1, 0))))
    return parts


# ---------------------------------------------------------------- overhead guard


def guard():
    """Chunky square-tube guard: raked front posts off the mudguards, upright rear posts on
    the counterweight, three cross tubes and a slatted roof."""
    parts = []
    post = lambda y: FRONT_FOOT + (y - FENDER_TOP) / (ROOF - FENDER_TOP) * (ROOF_FRONT - 0.10 - FRONT_FOOT)
    for s in (-1.0, 1.0):
        x = s * GUARD_X
        frame = densify(fillet([(FRONT_FOOT, FENDER_TOP - 0.01, 0.0), (ROOF_FRONT - 0.10, ROOF, 0.16), (POST_Z, ROOF, 0.12),
            (POST_Z, CW_TOP + 0.04, 0.0)], step=math.pi / 16), 0.10)
        path = [Vector((x, y, z)) for z, y in frame]
        lengths = [0.0]
        for a, b in zip(path, path[1:]):
            lengths.append(lengths[-1] + (b - a).length)
        total = lengths[-1]

        def section(i, lengths=lengths, total=total):
            # The rear post deepens towards its foot.
            down = max(0.0, 1.0 - (total - lengths[i]) / 0.55)
            return tube(0.10, 0.11 + 0.08 * down ** 1.2, 0.016)
        parts.append(sweep("frame", path, section, GRAPHITE))
        parts.append(bevel(box("front_foot", (x, FENDER_TOP + 0.012, FRONT_FOOT), (0.15, 0.035, 0.20), GRAPHITE), 0.01, 2))
        parts.append(bevel(box("rear_foot", (x, CW_TOP + 0.05, POST_Z), (0.16, 0.035, 0.28), GRAPHITE), 0.01, 2))
        for k in range(3):
            parts.append(cylinder("foot_bolt", (x + s * 0.045, FENDER_TOP + 0.032, FRONT_FOOT - 0.06 + k * 0.06), 0.014, 0.014,
                "y", 6, STEEL))
        # Gusset plates where the posts meet the roof rail.
        for z, y in ((ROOF_FRONT - 0.03, ROOF - 0.14), (POST_Z - 0.10, ROOF - 0.10)):
            parts.append(bevel(box("gusset", (x - s * 0.0, y, z), (0.012, 0.12, 0.12), GRAPHITE), 0.004, 1))
    for z in (ROOF_FRONT, 0.25, POST_Z):
        path = [Vector((x, ROOF + 0.002, z)) for x in (-GUARD_X, -0.2, 0.2, GUARD_X)]
        parts.append(sweep("cross", path, tube(0.10, 0.08, 0.016), GRAPHITE, side=Vector((0, 0, 1))))
    # Roof slats along the truck.
    for k in range(8):
        x = -0.595 + k * 0.17
        parts.append(bevel(box("slat", (x, ROOF + 0.014, (POST_Z + ROOF_FRONT) * 0.5), (0.06, 0.024, POST_Z - ROOF_FRONT),
            GRAPHITE), 0.005, 1))
    parts += rh.roof_lamps(ROOF, ROOF_FRONT - 0.02, POST_Z + 0.03, 0.44, -0.26)
    parts += rh.mirror(post, -GUARD_X - 0.05, 1.45)
    parts += rh.grab(post, -GUARD_X + 0.05, 0.95, 1.40)
    return parts


# ---------------------------------------------------------------- tires (hub frame, axle +Y facing out)


def twin_tire(radius, width, lugs, depth):
    """Two narrow air tires on one hub with a dark spacer drum between them. The outer one
    carries the rim face and hub."""
    gap = 0.02
    each = (width - gap) * 0.5
    off = (each + gap) * 0.5
    outer = rh.pneumatic_tire(radius, each, lugs, depth, RIM)
    for part in outer:
        part.data.transform(Matrix.Translation((0.0, off, 0.0)))
    inner = rh.pneumatic_tire(radius, each, lugs, depth, RIM)
    keep = inner[:2] + [p for p in inner[2:] if p.name.startswith("rim_back")]
    for part in inner:
        if part in keep:
            part.data.transform(Matrix.Translation((0.0, -off, 0.0)))
        else:
            bpy.data.objects.remove(part)
    drum = cylinder("spacer", (0.0, 0.0, 0.0), radius * 0.53, gap + 0.06, "y", 32, DARK)
    return outer + keep + [drum]


# ---------------------------------------------------------------- bake and export


def heavy_mast():
    """Stand-ins for the heavy mast and carriage at rest, for the AO bake only."""
    m = T.mast
    staged = []
    for x in (-RAIL_X, RAIL_X):
        staged.append(box("rail", (x, m.y + 1.76, m.z + 0.13), (0.14, 3.36, 0.17)))
    staged.append(box("carriage", (0.0, m.y + 0.27, m.z - 0.02), (1.40, 0.40, 0.13)))
    for x in (-0.45, 0.45):
        staged.append(box("tine", (x, m.y + 0.04, m.z - 0.80), (0.17, 0.07, 1.50)))
    return staged


def finish(paint, shells, others, guard_parts, tire_front, tire_rear):
    guard_obj = join("Guard", guard_parts)
    floor = box("floor", (0.0, T.ground - 0.01, 0.0), (8.0, 0.02, 8.0))
    staged = heavy_mast()
    for hub, tire_obj in ((Vector((T.fx, T.fy, T.fz)), tire_front), (Vector((T.rx, T.ry, T.rz)), tire_rear)):
        for right in (False, True):
            at = hub.copy()
            at.x = at.x if right else -at.x
            staged.append(place(tire_obj, hub_matrix(at, right)))
    # The paint shell takes no AO from the small parts on it, so their edges leave no dark
    # smudges across its large triangles.
    bake_ao([paint], shells + [guard_obj] + staged + [floor], 0.30)
    bake_ao(others + [guard_obj], [paint] + staged + [floor], 0.24)
    join("Body", [paint] + others)
    bake_ao([tire_front], [], 0.09, floor=0.35)
    bake_ao([tire_rear], [], 0.08, floor=0.35)
    for obj in staged + [floor]:
        bpy.data.objects.remove(obj)
    for obj in list(SCENE.objects):
        if obj.name not in ("Body", "Guard", "TireFront", "TireRear"):
            print("dropping stray", obj.name)
            bpy.data.objects.remove(obj)
    export(OUT)


def main():
    body = orange_body()
    shells = [bumper(), upper(), cap()]
    others = (shells + rh.fender(T, FENDER, 0.44, ORANGE_PAINT) + cab()
        + rh.steps(SIDE - 0.04, STEP, -0.57, 0.28, (SIDE + 0.05, BOTTOM + 0.08), SIDE + 0.02)
        + details() + exhaust())
    tire_front = join("TireFront", twin_tire(T.fr, T.fw, 20, 0.045))
    tire_rear = join("TireRear", rh.pneumatic_tire(T.rr, T.rw, 16, 0.042, RIM))
    finish(body, shells, others, guard(), tire_front, tire_rear)


if __name__ == "__main__":
    main()
