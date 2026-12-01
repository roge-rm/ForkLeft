"""Compact electric forklift for ForkLeft.

Run headless from the repo root:
    blender -b --factory-startup -P art/blender/compact.py -- [output.glb]

Everything is modelled in Godot truck metres (x right, y up, z back, ground at y = -0.437)
and written to art/models/compact.glb as one mesh per part. Each part sits in the frame
of the node it hangs on in the game (see art/kit/compact_truck.gd). Ambient occlusion is
baked into the AO colour attribute, which glTF exports as COLOR_0.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *  # noqa: E402,F401,F403
from mathutils import Matrix, Vector  # noqa: E402

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = ARGS[0] if ARGS else os.path.join(ROOT, "art", "models", "compact.glb")

GROUND = -0.437
FRONT_R, FRONT_W = 0.33, 0.235
REAR_R, REAR_W = 0.21, 0.165
FRONT_HUB = Vector((-0.53, GROUND + FRONT_R, -0.61))
REAR_HUB = Vector((-0.53, GROUND + REAR_R, 0.61))
# MastMount in the truck, and the carriage at its lowest fork height.
MAST = Vector((0.0, -0.40, -1.00))
CARRIAGE = MAST + Vector((0.0, 0.05, 0.0))
TINE = (0.11, 0.045, 1.04)
TINE_SPACING = 0.31
# Drive tire arch: inner and outer radius of the fender round the tire.
ARCH_IN, ARCH_OUT = FRONT_R + 0.078, FRONT_R + 0.12
# Side-shift carrier frame inside the carriage frame (mast.gd _update_shapes).
CARRIER = Vector((0.0, 0.13, 0.005))
# Lift chain x in the mast frame, as CHAIN in compact_truck.gd.
CHAIN_X = 0.20


# ---------------------------------------------------------------- yellow body


def shell():
    # Side outline (z, y): low between the axles, up under the cream panel, then the counterweight.
    side = fillet([(-0.37, -0.29, 0.0), (-0.37, 0.04, 0.0), (0.0, 0.04, 0.0), (0.0, 0.33, 0.12),
        (0.50, 0.33, 0.0), (0.56, 0.465, 0.06), (0.86, 0.47, 0.12), (0.905, 0.25, 0.10),
        (0.905, -0.12, 0.06), (0.84, -0.29, 0.06)], closed=True)
    solid = prism("shell", side, -0.555, 0.555)
    # Large rounds along the top edges (front view) and the tail corners (plan view).
    across = fillet([(-0.555, -0.30, 0.04), (-0.555, 0.48, 0.11), (0.555, 0.48, 0.11), (0.555, -0.30, 0.04)], closed=True)
    across_solid = prism("across", across, -0.40, 0.95)
    across_solid.data.transform(Matrix(((0, 0, 1, 0), (0, 1, 0, 0), (1, 0, 0, 0), (0, 0, 0, 1))))
    plan = fillet([(-0.555, -0.40, 0.0), (-0.555, 0.905, 0.12), (0.555, 0.905, 0.12), (0.555, -0.40, 0.0)], closed=True)
    plan_solid = prism("plan", [(z, x) for x, z in plan], -0.35, 0.50)
    plan_solid.data.transform(Matrix(((0, 1, 0, 0), (1, 0, 0, 0), (0, 0, 1, 0), (0, 0, 0, 1))))
    for other in (across_solid, plan_solid):
        mod = solid.modifiers.new("shape", "BOOLEAN")
        mod.operation = "INTERSECT"
        mod.solver = "EXACT"
        mod.object = other
        apply_modifiers(solid)
        bpy.data.objects.remove(other)
    # Fender over each drive tire, from the front ledge round behind the tire.
    pieces = []
    for s in (-1.0, 1.0):
        outer = [(FRONT_HUB.z + ARCH_OUT * math.sin(a), FRONT_HUB.y + ARCH_OUT * math.cos(a))
            for a in (math.radians(-32.0 + 144.0 * k / 26) for k in range(27))]
        inner = [(FRONT_HUB.z + ARCH_IN * math.sin(a), FRONT_HUB.y + ARCH_IN * math.cos(a))
            for a in (math.radians(112.0 - 144.0 * k / 26) for k in range(27))]
        pieces.append(prism("fender", outer + inner, s * 0.40, s * 0.572))
    # Yellow ledge across the front under the cowl, clear of the mast at full back tilt.
    pieces.append(box("ledge", (0.0, 0.222, -0.6075), (0.80, 0.045, 0.215)))
    cutters = []
    for s in (-1.0, 1.0):
        # The steered rear tire sweeps a barrel round its upright, lifted or dropped by axle roll.
        hub = Vector((s * 0.53, REAR_HUB.y, REAR_HUB.z))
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
        cutters.append(cylinder("front_arch", (s * 0.52, FRONT_HUB.y, FRONT_HUB.z), ARCH_IN, 0.30, "x", 56))

    def shape(p):
        out = abs(p.x)
        if out > 0.30:
            sign = 1.0 if p.x > 0 else -1.0
            # Gentle bulge over the side panel, strongest in its middle.
            u = (p.z - 0.36) / 0.62
            v = (p.y - 0.05) / 0.42
            bump = max(0.0, 1.0 - u * u) * max(0.0, 1.0 - v * v)
            # The skirt below the crease line tucks in a little.
            crease = -0.01 + 0.06 * (p.z + 0.30)
            tuck = 1.0 / (1.0 + math.exp((p.y - crease) / 0.006))
            weight = min(1.0, max(0.0, (out - 0.30) / 0.15))
            p.x += sign * weight * (0.02 * bump - 0.022 * tuck)
        return p
    body = remesh_solid("Yellow", [solid] + pieces, 0.009, 14, YELLOW, None, cutters, shape=shape)
    decimate_smooth(body, 7500)
    return [body]


def cream_panels():
    panels = []
    for s in (-1.0, 1.0):
        # L-shaped hip panel: a post up from the step, rounding back along the seat to the rear post.
        outline = fillet([(-0.095, 0.035, 0.0), (0.03, 0.035, 0.0), (0.03, 0.32, 0.10), (0.50, 0.32, 0.0),
            (0.548, 0.38, 0.03), (0.548, 0.465, 0.025), (0.45, 0.465, 0.04), (0.38, 0.40, 0.04),
            (-0.095, 0.40, 0.11)], closed=True)
        pieces = [prism("hip", outline, s * 0.39, s * 0.576)]
        panels.append(remesh_solid("Cream", pieces, 0.007, 12, CREAM, None))
    panel = join("Cream", panels)

    def bulge(p):
        if abs(p.x) > 0.5:
            p.x += (1.0 if p.x > 0 else -1.0) * 0.008 * max(0.0, 1.0 - ((p.y - 0.30) / 0.25) ** 2)
        return p
    displace(panel, bulge)
    decimate_smooth(panel, 2400)
    return panel


# ---------------------------------------------------------------- cab


def cab():
    dark = []
    # Floor riser, seat hood and the front frame between the drive tires. Everything between
    # the mast rails slopes back to clear the mast at full back tilt.
    dark.append(box("riser", (0.0, 0.155, -0.21), (0.80, 0.25, 0.30)))
    dark.append(box("hood", (0.0, 0.22, 0.20), (0.78, 0.34, 0.62)))
    dark.append(prism("frame", [(-0.80, -0.22), (-0.72, 0.22), (-0.36, 0.22), (-0.36, -0.22)], -0.35, 0.35))
    cowl = fillet([(-0.725, 0.20, 0.0), (-0.668, 0.50, 0.06), (-0.645, 0.625, 0.05), (-0.45, 0.625, 0.05),
        (-0.41, 0.50, 0.04), (-0.43, 0.20, 0.0)], closed=True)
    dark.append(prism("cowl", cowl, -0.38, 0.38))
    dark_solid = remesh_solid("Dark", dark, 0.008, 6, DARK, None)
    decimate_smooth(dark_solid, 1400)

    parts = [dark_solid]
    # Floor plate with rubber ribs and the side step plates.
    parts.append(bevel(box("floor", (0.0, 0.272, -0.4425), (0.78, 0.03, 0.525), DARK), 0.006, 1))
    for k in range(8):
        parts.append(box("rib", (0.0, 0.29, -0.67 + k * 0.058), (0.56, 0.008, 0.022), RUBBER))
    for s in (-1.0, 1.0):
        parts.append(bevel(box("step", (s * 0.48, 0.05, -0.16), (0.17, 0.025, 0.22), RUBBER), 0.006, 1))
        for k in range(4):
            parts.append(box("tread", (s * 0.48, 0.066, -0.24 + k * 0.055), (0.15, 0.008, 0.016), STEEL))

    # Steering column, wheel and spinner knob.
    column = Matrix.Rotation(0.86, 4, "X")
    parts += steering_wheel((0.0, 0.635, -0.40), 0.86, 0.14, 0.20)
    # Lift, tilt, side-shift and spacing levers on the right of the cowl.
    for i in range(4):
        x = 0.19 + i * 0.05
        stem = cylinder("lever", (0, 0, 0), 0.009, 0.11, "y", 8, STEEL)
        stem.data.transform(Matrix.Translation((x, 0.60, -0.47)) @ column)
        knob = bevel(box("lever_knob", (0, 0, 0), (0.03, 0.045, 0.038), ORANGE if i == 0 else VINYL), 0.008, 2)
        knob.data.transform(Matrix.Translation((x, 0.637, -0.427)) @ column)
        parts += [stem, knob]
    # Dash display.
    dash = box("dash", (0.0, 0.0, 0.0), (0.20, 0.008, 0.07), GLASS)
    dash.data.transform(Matrix.Translation((0.0, 0.629, -0.56)) @ Matrix.Rotation(-0.22, 4, "X"))
    parts.append(dash)
    return parts


def smoothstep(a, b, t):
    t = min(1.0, max(0.0, (t - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def seat():
    """Sculpted vinyl seat: cushion with raised bolsters, tall winged back with a rounded
    top, stitched panels, padded armrests and a dark base."""
    pieces = []
    cushion = fillet([(-0.15, 0.36, 0.0), (-0.17, 0.432, 0.04), (0.31, 0.445, 0.03), (0.33, 0.36, 0.0)], closed=True)
    pieces.append(prism("cushion", cushion, -0.215, 0.215))
    back = fillet([(0.30, 0.42, 0.0), (0.348, 0.99, 0.11), (0.49, 1.0, 0.08), (0.47, 0.42, 0.0)], closed=True)
    pieces.append(prism("back", back, -0.215, 0.215))
    for s in (-1.0, 1.0):
        bolster = fillet([(-0.14, 0.38, 0.0), (-0.165, 0.475, 0.035), (0.29, 0.492, 0.035), (0.31, 0.38, 0.0)],
            closed=True)
        pieces.append(prism("bolster", bolster, s * 0.165, s * 0.262))
        # Wings either side of the back reach forward round the operator.
        wing = fillet([(0.25, 0.45, 0.0), (0.29, 0.89, 0.08), (0.45, 0.91, 0.05), (0.45, 0.45, 0.0)], closed=True)
        pieces.append(prism("wing", wing, s * 0.17, s * 0.272))

    def taper(p):
        # The back narrows towards its rounded top.
        if p.y > 0.6:
            p.x *= 1.0 - 0.16 * smoothstep(0.72, 1.0, p.y)
        return p
    vinyl = remesh_solid("Seat", pieces, 0.006, 10, VINYL, None, factor=0.6, shape=taper)

    def stitch(p):
        # Sunken seams: two across the back, one across the cushion, and where the
        # bolsters and wings meet the centre panels.
        dent = 0.0
        if p.y > 0.47 and p.z < 0.40 and abs(p.x) < 0.17:
            for y in (0.61, 0.77):
                dent = max(dent, math.exp(-((p.y - y) / 0.006) ** 2))
        if p.y > 0.42 and p.z < 0.30 and abs(p.x) < 0.165:
            dent = max(dent, math.exp(-((p.z - 0.07) / 0.006) ** 2))
        if p.y > 0.42 and p.z < 0.42:
            dent = max(dent, math.exp(-((abs(p.x) - 0.168) / 0.005) ** 2))
        if dent > 0.01:
            normal = Vector((0.0, 1.0, 0.0)) if p.z < 0.30 and p.y < 0.50 else Vector((0.0, 0.0, -1.0))
            p -= normal * 0.006 * dent
        return p
    displace(vinyl, stitch)
    decimate_smooth(vinyl, 2600)
    parts = [vinyl, bevel(box("seat_base", (0.0, 0.345, 0.10), (0.50, 0.04, 0.46), DARK), 0.008, 1)]
    for s in (-1.0, 1.0):
        # Padded armrest loop from the wing forward and down to the cushion side.
        path = [Vector((s * 0.305, y, z)) for z, y in fillet([(0.40, 0.64, 0.0), (0.02, 0.64, 0.09),
            (-0.01, 0.47, 0.0)])]
        parts.append(sweep("arm", path, rounded_rect(0.06, 0.06, 0.024, 2), VINYL))
        parts.append(bevel(box("arm_post", (s * 0.29, 0.55, 0.40), (0.05, 0.18, 0.04), DARK), 0.008, 1))
        parts.append(bevel(box("belt", (s * 0.268, 0.405, 0.06), (0.02, 0.05, 0.045), ORANGE), 0.004, 1))
    return parts


def rear_details():
    parts = []
    for y in (0.02, 0.06, 0.10):
        parts.append(bevel(box("grille", (0.0, y, 0.905), (0.30, 0.016, 0.012), DARK), 0.003, 1))
    parts.append(cylinder("pin", (0.0, -0.13, 0.92), 0.035, 0.07, "z", 12, STEEL))
    parts.append(bevel(box("pin_plate", (0.0, -0.13, 0.902), (0.16, 0.10, 0.02), DARK), 0.008, 1))
    for s in (-1.0, 1.0):
        parts.append(bevel(box("tail_lamp", (s * 0.40, 0.31, 0.905), (0.11, 0.05, 0.016), AMBER), 0.005, 1))
        parts.append(bevel(box("tail_bezel", (s * 0.40, 0.31, 0.898), (0.13, 0.068, 0.012), DARK), 0.004, 1))
        # Recessed door handle near the back of each side panel.
        parts.append(bevel(box("handle", (s * 0.565, 0.24, 0.74), (0.03, 0.13, 0.055), DARK), 0.012, 2))
    return parts


# ---------------------------------------------------------------- overhead guard


def guard():
    parts = []
    roof = 1.44
    tube = lambda w, h: rounded_rect(w, h, min(w, h) * 0.46, 2)
    for s in (-1.0, 1.0):
        x = s * 0.475
        # One tube per side: rear post, roof rail, then the front post leaning forward onto the fender.
        frame = densify(fillet([(0.47, 0.40, 0.0), (0.47, roof, 0.22), (-0.31, roof, 0.24), (-0.60, 0.33, 0.0)],
            step=math.pi / 16), 0.10)
        path = [Vector((x, y, z)) for z, y in frame]
        lengths = [0.0]
        for a, b in zip(path, path[1:]):
            lengths.append(lengths[-1] + (b - a).length)

        def section(i, lengths=lengths):
            # The rear post is broad at its foot and narrows to the roof tube.
            depth = 0.082 + 0.07 * max(0.0, 1.0 - lengths[i] / 0.75) ** 1.5
            return tube(0.078, depth)
        parts.append(sweep("frame", path, section, CREAM))
    for z in (-0.30, 0.40):
        path = [Vector((x, roof + 0.004, z)) for x in (-0.47, -0.2, 0.2, 0.47)]
        parts.append(sweep("cross", path, tube(0.075, 0.07), CREAM, side=Vector((0, 0, 1))))
    # Separate slats across the roof between the cross tubes.
    for k in range(6):
        z = -0.20 + k * 0.10
        parts.append(bevel(box("slat", (0.0, roof + 0.012, z), (0.90, 0.022, 0.05), CREAM), 0.006, 1))
    # Work lamp on the roof front, beacon at the back, mirror on the left front post.
    parts.append(bevel(box("lamp", (-0.30, roof + 0.005, -0.375), (0.10, 0.095, 0.075), DARK), 0.015, 2))
    parts.append(bevel(box("lamp_lens", (-0.30, roof + 0.005, -0.414), (0.074, 0.068, 0.01), GLASS), 0.003, 1))
    parts.append(cylinder("beacon_base", (0.0, roof + 0.06, 0.40), 0.068, 0.04, "y", 20, DARK))
    dome = lathe("beacon", [(0.0, 0.0), (0.06, 0.0), (0.06, 0.06), (0.05, 0.10), (0.0, 0.11)], 20, AMBER,
        Vector((0.0, roof + 0.08, 0.40)))
    parts.append(dome)
    arm = sweep("mirror_arm", [Vector((-0.50, 1.13, -0.385)), Vector((-0.56, 1.14, -0.39)),
        Vector((-0.59, 1.17, -0.39))], tube(0.024, 0.024), DARK)
    parts.append(arm)
    # Mirror head faces back towards the operator.
    turn = Matrix.Translation((-0.615, 1.22, -0.39)) @ Matrix.Rotation(0.3, 4, "Y")
    head = bevel(box("mirror", (0, 0, 0), (0.12, 0.17, 0.032), DARK), 0.014, 2)
    head.data.transform(turn)
    glass = box("mirror_glass", (0.0, 0.0, 0.017), (0.10, 0.15, 0.004), STEEL)
    glass.data.transform(turn)
    parts += [head, glass]
    return parts


# ---------------------------------------------------------------- mast, carriage and forks (MastMount frame)


def mast_outer():
    """Outer rails between the drive tires, capped, with a slim tie at the back of the top."""
    parts = []
    height = 1.92
    for s in (-1.0, 1.0):
        parts.append(bevel(box("rail", (s * 0.345, height * 0.5, 0.05), (0.10, height, 0.10), DARK), 0.014, 2))
        parts.append(box("channel", (s * 0.345, height * 0.5 - 0.02, -0.001), (0.05, height - 0.12, 0.004), RUBBER))
        parts.append(bevel(box("cap", (s * 0.35, height + 0.012, 0.04), (0.13, 0.034, 0.13), DARK), 0.012, 2))
        parts.append(bevel(box("mark", (s * 0.345, 0.10, 0.101), (0.05, 0.12, 0.004), ORANGE), 0.002, 1))
        # Lift cylinder behind each rail, tilt eye at its back.
        parts.append(cylinder("lift", (s * 0.345, 0.80, 0.125), 0.028, 1.50, "y", 16, STEEL))
        parts.append(cylinder("lift_foot", (s * 0.345, 0.06, 0.125), 0.042, 0.08, "y", 16, DARK))
        parts.append(cylinder("lift_head", (s * 0.345, 1.56, 0.125), 0.036, 0.05, "y", 16, DARK))
        parts.append(cylinder("tilt_eye", (s * 0.345, 0.55, 0.12), 0.035, 0.07, "x", 12, DARK))
        hose = [Vector((s * 0.25, y, 0.095 + 0.006 * math.sin(y * 3.0))) for y in (0.08, 0.4, 0.8, 1.2, 1.5)]
        parts.append(sweep("hose", hose, [(math.cos(a) * 0.013, math.sin(a) * 0.013)
            for a in (math.tau * j / 8 for j in range(8))], RUBBER))
    parts.append(bevel(box("tie", (0.0, height - 0.05, 0.085), (0.63, 0.045, 0.03), DARK), 0.008, 1))
    parts.append(bevel(box("foot", (0.0, 0.04, 0.06), (0.63, 0.07, 0.08), DARK), 0.012, 1))
    # Work lamp on the outside of the left rail, near the top.
    parts.append(bevel(box("lamp", (-0.44, height - 0.24, 0.0), (0.08, 0.10, 0.085), DARK), 0.014, 2))
    parts.append(bevel(box("lamp_lens", (-0.44, height - 0.24, -0.043), (0.06, 0.075, 0.008), GLASS), 0.003, 1))
    parts.append(bevel(box("lamp_arm", (-0.405, height - 0.24, 0.02), (0.04, 0.03, 0.03), DARK), 0.006, 1))
    return parts


def mast_inner():
    parts = []
    for s in (-1.0, 1.0):
        parts.append(bevel(box("rail", (s * 0.272, 0.83, 0.04), (0.065, 1.60, 0.08), DARK), 0.012, 2))
        parts.append(box("face", (s * 0.272, 0.83, -0.001), (0.03, 1.54, 0.004), RUBBER))
        # Chain sheave; the chain hangs from its front at CHAIN in compact_truck.gd.
        parts.append(cylinder("sheave", (s * CHAIN_X, 1.60, 0.06), 0.055, 0.04, "x", 20, DARK))
        parts.append(cylinder("sheave_hub", (s * CHAIN_X, 1.60, 0.06), 0.022, 0.055, "x", 10, STEEL))
        parts.append(bevel(box("stub", (s * 0.228, 1.60, 0.06), (0.03, 0.035, 0.035), DARK), 0.006, 1))
    parts.append(bevel(box("tie", (0.0, 0.10, 0.06), (0.53, 0.06, 0.04), DARK), 0.01, 1))
    return parts


def load_guard():
    """Square-tube load backrest and the lower carriage plate, in the carriage frame. The
    frame sits in front of the fork shanks so spread forks slide behind its posts."""
    parts = []
    z = -0.11
    top = 0.95
    frame = fillet([(-0.415, 0.0, 0.0), (-0.415, top, 0.10), (0.415, top, 0.10), (0.415, 0.0, 0.0)], step=math.pi / 16)
    path = [Vector((x, y, z)) for x, y in frame]
    parts.append(sweep("frame", path, rounded_rect(0.045, 0.055, 0.016, 2), DARK, side=Vector((0, 0, 1))))
    parts.append(bevel(box("bar", (0.0, 0.58, z), (0.80, 0.045, 0.04), DARK), 0.01, 1))
    for k in range(7):
        x = -0.30 + k * 0.10
        parts.append(bevel(box("upright", (x, (0.58 + top) * 0.5, z), (0.026, top - 0.58, 0.03), DARK), 0.006, 1))
    # Lower plate behind the shanks, joined to the posts by brackets.
    parts.append(bevel(box("plate", (0.0, 0.13, -0.036), (0.80, 0.08, 0.048), DARK), 0.008, 1))
    for s in (-1.0, 1.0):
        for y in (0.13, 0.40):
            parts.append(bevel(box("bracket", (s * 0.405, y, -0.075), (0.06, 0.07, 0.03), DARK), 0.006, 1))
            parts.append(cylinder("bolt", (s * 0.415, y, -0.135), 0.013, 0.012, "z", 8, STEEL))
        parts.append(bevel(box("anchor", (s * CHAIN_X, 0.30, -0.004), (0.05, 0.05, 0.016), DARK), 0.006, 1))
    return parts


def carrier():
    """Side-shift fork bar in the backrest frame; the fork hooks hang on it."""
    at = Vector((0.0, 0.40, -0.039)) - CARRIER
    return [bevel(box("carrier", at, (0.80, 0.09, 0.054), DARK), 0.012, 2)]


def fork():
    """Orange fork in the tine frame, tapering to the tip, long shank up the carriage face
    with a hook over the fork bar."""
    heel = TINE[2] * 0.5
    top = TINE[1] * 0.5
    shank = heel - 0.08
    outline = fillet([(-heel, top, 0.0), (shank, top, 0.035), (shank, 0.475, 0.012), (heel - 0.01, 0.475, 0.012),
        (heel - 0.01, -top, 0.045), (-heel + 0.36, -top, 0.1), (-heel, top - 0.017, 0.0)], closed=True)
    blade = prism("fork", outline, -TINE[0] * 0.5, TINE[0] * 0.5, ORANGE)
    return [bevel(blade, 0.008, 2, 30.0)]


def main():
    yellow = shell()[0]
    cream = cream_panels()
    cab_parts = cab() + seat()
    details = rear_details()
    guard_obj = join("Guard", guard())
    outer = join("MastOuter", mast_outer())
    inner = join("MastInner", mast_inner())
    grille = join("LoadGuard", load_guard())
    carrier_obj = join("Carrier", carrier())
    fork_obj = join("Fork", fork())
    tire_front = join("TireFront", tire(FRONT_R, FRONT_W, 18))
    tire_rear = join("TireRear", tire(REAR_R, REAR_W, 15))

    # Bake context: the truck posed at rest, with the floor under it.
    floor = box("floor", (0.0, GROUND - 0.01, 0.0), (6.0, 0.02, 6.0))
    rest = Matrix.Translation(MAST)
    staged = [place(outer, rest), place(inner, rest), place(grille, Matrix.Translation(CARRIAGE)),
        place(carrier_obj, Matrix.Translation(CARRIAGE + CARRIER))]
    for x in (-TINE_SPACING, TINE_SPACING):
        staged.append(place(fork_obj, Matrix.Translation(CARRIAGE + Vector((x, 0.0, -TINE[2] * 0.5)))))
    for hub, tire_obj in ((FRONT_HUB, tire_front), (REAR_HUB, tire_rear)):
        for right in (False, True):
            at = hub.copy()
            at.x = -at.x if right else at.x
            staged.append(place(tire_obj, hub_matrix(at, right)))
    # The yellow shell takes no AO from the cream panels and small details on it, so their
    # edges leave no dark smudges across its large triangles.
    bake_ao([yellow], cab_parts + [guard_obj] + staged + [floor], 0.22)
    bake_ao([cream, guard_obj] + cab_parts + details, [yellow] + staged + [floor], 0.22)
    body = join("Body", [yellow, cream] + cab_parts + details)
    bake_ao([outer, inner, grille, carrier_obj, fork_obj], [], 0.12)
    bake_ao([tire_front], [], 0.08, floor=0.35)
    bake_ao([tire_rear], [], 0.06, floor=0.35)
    for obj in staged + [floor]:
        bpy.data.objects.remove(obj)

    export(OUT)


# counterbalance.py imports the seat and fork from here.
if __name__ == "__main__":
    main()
