"""Nimble rough-terrain counterbalance for ForkLeft: short, rounded and quick-looking.

Run headless from the repo root:
    blender -b --factory-startup -P art/blender/rough_nimble.py -- [output.glb]

Same frame, parts and finish as rough_heavy.py, whose helpers it uses: Godot truck metres,
parts Body, Guard, TireFront and TireRear, tires in the hub frame, AO baked into COLOR_0.
The game hangs the LPG Counterbalance's mast on this truck.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *  # noqa: E402,F401,F403
import rough_heavy as rh  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = ARGS[0] if ARGS else os.path.join(rh.ROOT, "art", "models", "rough_nimble.glb")

T = rh.spec(-0.50, (0.67, -0.81, 0.40, 0.25), (0.64, 0.81, 0.33, 0.22), -1.13, (0.0, 0.07, -0.04))

BLUE = material("rough_blue", "2E63A6", 0.34)
GRAPHITE = rh.GRAPHITE
across, plan, intersect = rh.across, rh.plan, rh.intersect

# Blue body: mid body half width, counterweight half width, underside, step band top,
# counterweight front, top and back. The graphite hood under the seat sits at HOOD.
SIDE = 0.57
CW_SIDE = 0.595
BOTTOM = -0.24
STEP = 0.0
CW_FRONT, CW_TOP, REAR = 0.53, 0.76, 1.20
HOOD = 0.40
ROOF = 1.53
GUARD_X = 0.53
POST_Z = 0.60
# Front mudguard inner outline round the front hub, (z, y, fillet) off the hub centre: a
# rounded arch with 0.04 m over the tire at full travel.
FENDER = [(-0.52, 0.06, 0.0), (-0.42, 0.66, 0.30), (0.36, 0.66, 0.30), (0.52, 0.10, 0.0)]
FENDER_TOP = T.fy + 0.66 + rh.FENDER_T
FRONT_FOOT = -0.70


def cutters(front=True, rear=True):
    return rh.arch_cutters(T, FENDER, front, rear)


def blue_body():
    # Mid body: step band behind the drive tire, sweeping up under the hood.
    side = fillet([(-0.33, BOTTOM, 0.0), (-0.33, STEP, 0.04), (-0.10, STEP, 0.10), (0.18, 0.33, 0.16),
        (CW_FRONT + 0.05, 0.33, 0.0), (CW_FRONT + 0.05, BOTTOM, 0.0)], closed=True)
    mid = prism("mid", side, -SIDE, SIDE)
    front_view = fillet([(-SIDE, BOTTOM - 0.01, 0.06), (-SIDE, 0.36, 0.06), (SIDE, 0.36, 0.06), (SIDE, BOTTOM - 0.01, 0.06)],
        closed=True)
    intersect(mid, [across("across", front_view, -0.5, 0.7)])
    # Counterweight: short, domed on top and rounded down the back.
    cw_side = fillet([(CW_FRONT, BOTTOM, 0.0), (CW_FRONT, CW_TOP, 0.06), (0.90, CW_TOP, 0.22), (REAR, 0.38, 0.16),
        (REAR, -0.03, 0.04), (1.06, -0.03, 0.0), (1.06, BOTTOM, 0.0)], closed=True)
    cw = prism("counterweight", cw_side, -CW_SIDE, CW_SIDE)
    cw_front = fillet([(-CW_SIDE, BOTTOM - 0.01, 0.05), (-CW_SIDE, CW_TOP, 0.16), (CW_SIDE, CW_TOP, 0.16),
        (CW_SIDE, BOTTOM - 0.01, 0.05)], closed=True)
    cw_plan = fillet([(-CW_SIDE, 0.40, 0.0), (-CW_SIDE, REAR, 0.30), (CW_SIDE, REAR, 0.30), (CW_SIDE, 0.40, 0.0)],
        closed=True)
    intersect(cw, [across("across", cw_front, 0.4, 1.4), plan("plan", cw_plan, -0.4, 1.0)])

    def shape(p):
        # The sides bow out a little mid-panel.
        if abs(p.x) > 0.45 and -0.30 < p.z < CW_FRONT:
            u = (p.z - 0.12) / 0.42
            v = (p.y - 0.06) / 0.26
            bulge = 0.014 * max(0.0, 1.0 - u * u) * max(0.0, 1.0 - v * v)
            p.x += math.copysign(bulge * min(1.0, (abs(p.x) - 0.45) / 0.10), p.x)
        return p
    body = remesh_solid("Blue", [mid, cw], 0.008, 14, BLUE, None, cutters(), shape=shape)
    decimate_smooth(body, 5200)
    return body


def bumper():
    """Rounded dark bumper wrapping the counterweight bottom."""
    outline = fillet([(-CW_SIDE - 0.012, 0.96, 0.0), (-CW_SIDE - 0.012, REAR + 0.022, 0.30),
        (CW_SIDE + 0.012, REAR + 0.022, 0.30), (CW_SIDE + 0.012, 0.96, 0.0)], closed=True)
    solid = plan("bumper", outline, BOTTOM - 0.025, 0.02)
    front_view = fillet([(-0.70, BOTTOM - 0.025, 0.06), (-0.70, 0.02, 0.0), (0.70, 0.02, 0.0), (0.70, BOTTOM - 0.025, 0.06)],
        closed=True)
    intersect(solid, [across("across", front_view, 0.9, 1.3)])
    part = remesh_solid("Bumper", [solid], 0.007, 10, DARK, None, cutters(front=False))
    decimate_smooth(part, 1000)
    return part


def upper():
    """Graphite hood under the seat, riser, floor bed and inner fender walls."""
    pieces = []
    hood_side = fillet([(-0.20, -0.02, 0.0), (-0.14, HOOD, 0.10), (CW_FRONT + 0.03, HOOD, 0.0), (CW_FRONT + 0.03, -0.02, 0.0)],
        closed=True)
    hood = prism("hood", hood_side, -0.555, 0.555)
    hood_front = fillet([(-0.555, -0.03, 0.0), (-0.555, HOOD, 0.09), (0.555, HOOD, 0.09), (0.555, -0.03, 0.0)], closed=True)
    intersect(hood, [across("across", hood_front, -0.4, 0.7)])
    pieces.append(hood)
    pieces.append(prism("riser", [(-0.34, -0.10), (-0.34, T.floor), (-0.10, T.floor), (-0.10, -0.10)], -0.49, 0.49))
    pieces.append(prism("bed", [(T.mast.z + 0.43, BOTTOM + 0.06), (T.mast.z + 0.43, T.floor), (-0.32, T.floor),
        (-0.32, BOTTOM + 0.06)], -0.47, 0.47))
    pieces += rh.inner_walls(T, FENDER, 0.475, 0.51, 0.06)
    part = remesh_solid("Graphite", pieces, 0.008, 10, GRAPHITE, None, cutters())
    decimate_smooth(part, 2800)
    return part


def details():
    parts = []
    # Rear grille low in the counterweight back, round lamps in dark pods above it.
    parts.append(bevel(box("grille", (0.0, 0.20, REAR - 0.004), (0.40, 0.24, 0.024), DARK), 0.03, 3))
    for k in range(6):
        parts.append(bevel(box("louvre", (0.0, 0.11 + k * 0.036, REAR + 0.007), (0.34, 0.014, 0.014), GRAPHITE), 0.003, 1))
    tilt = Matrix.Rotation(-0.62, 4, "X")
    for s in (-1.0, 1.0):
        at = Matrix.Translation((s * 0.36, 0.50, 1.105)) @ tilt
        pod = bevel(box("lamp_pod", (0.0, 0.0, 0.0), (0.20, 0.11, 0.08), DARK), 0.03, 3)
        pod.data.transform(at)
        parts.append(pod)
        for dx, mat in ((-0.045, LAMP_RED_N), (0.045, AMBER)):
            lens = cylinder("lamp", (dx * s, 0.0, 0.043), 0.033, 0.012, "z", 18, mat)
            lens.data.transform(at)
            parts.append(lens)
        # Round head lamps on the front mudguards, with an indicator outboard.
        z = T.fz - 0.22
        y = FENDER_TOP + 0.055
        parts.append(cylinder("head_shell", (s * T.fx, y, z + 0.02), 0.068, 0.10, "z", 24, DARK))
        parts.append(cylinder("head_lens", (s * T.fx, y, z - 0.034), 0.054, 0.012, "z", 24, GLASS))
        parts.append(bevel(box("head_foot", (s * T.fx, FENDER_TOP + 0.01, z + 0.02), (0.06, 0.03, 0.08), DARK), 0.008, 1))
        parts.append(cylinder("indicator", (s * (T.fx + 0.11), FENDER_TOP + 0.035, z), 0.026, 0.03, "z", 14, AMBER))
        # Side vents on the counterweight front corners.
        x = s * (CW_SIDE - 0.005)
        parts.append(bevel(box("vent", (x, 0.56, 0.68), (0.02, 0.10, 0.16), DARK), 0.008, 1))
        for k in range(3):
            parts.append(bevel(box("vent_slat", (x + s * 0.008, 0.53 + k * 0.03, 0.68), (0.012, 0.012, 0.14), GRAPHITE),
                0.003, 1))
        parts.append(cylinder("lift_eye", (s * 0.38, BOTTOM + 0.04, REAR + 0.02), 0.04, 0.03, "x", 14, DARK))
        # Grab rail on the counterweight front beside the seat.
        y0, y1 = 0.44, 0.70
        rail = [Vector((s * 0.52, y0, CW_FRONT - 0.005)), Vector((s * 0.52, y0 + 0.02, CW_FRONT - 0.055)),
            Vector((s * 0.52, y1 - 0.02, CW_FRONT - 0.055)), Vector((s * 0.52, y1, CW_FRONT - 0.005))]
        parts.append(sweep("rail", rh.densify_path(rail), rh.round_section(0.014, 10), rh.HAZARD))
    # Vent on the counterweight top, tailpipe out under the bumper on the right.
    parts.append(bevel(box("top_vent", (0.0, CW_TOP + 0.004, 0.72), (0.44, 0.014, 0.16), DARK), 0.01, 2))
    for k in range(7):
        parts.append(bevel(box("top_slat", (-0.18 + k * 0.06, CW_TOP + 0.012, 0.72), (0.02, 0.01, 0.13), GRAPHITE), 0.003, 1))
    pipe = [Vector((0.30, -0.12, 1.02)), Vector((0.30, -0.12, 1.16)), Vector((0.30, -0.135, REAR + 0.07))]
    parts.append(sweep("tailpipe", pipe, rh.round_section(0.032, 14), STEEL))
    parts.append(cylinder("tailpipe_end", (0.30, -0.135, REAR + 0.06), 0.026, 0.03, "z", 14, DARK))
    parts.append(bevel(box("tow_jaw", (0.0, BOTTOM + 0.10, REAR + 0.035), (0.18, 0.13, 0.05), DARK), 0.012, 2))
    parts.append(cylinder("tow_pin", (0.0, BOTTOM + 0.10, REAR + 0.05), 0.026, 0.18, "y", 12, STEEL))
    parts += rh.hazard_panel(REAR + 0.024, BOTTOM - 0.005, 0.0, 0.12, 0.40)
    # Fuel filler on the left, oil filler on the right.
    parts.append(cylinder("fuel_ring", (-(SIDE + 0.012), 0.10, 0.34), 0.05, 0.02, "x", 20, DARK))
    parts.append(cylinder("fuel_cap", (-(SIDE + 0.024), 0.10, 0.34), 0.035, 0.022, "x", 16, STEEL))
    parts.append(bevel(box("oil_cap", (SIDE + 0.018, 0.10, 0.34), (0.02, 0.07, 0.07), DARK), 0.008, 1))
    return parts


LAMP_RED_N = rh.LAMP_RED


def guard():
    """Rounded hoop guard: each side one bent tube from the mudguard, leaning well back into
    the roof and down onto the counterweight, with cross slats over the roof."""
    parts = []
    roof_front = -0.40
    lean = -0.50
    post = lambda y: FRONT_FOOT + (y - FENDER_TOP) / (ROOF - FENDER_TOP) * (lean - FRONT_FOOT)
    for s in (-1.0, 1.0):
        x = s * GUARD_X
        frame = densify(fillet([(FRONT_FOOT, FENDER_TOP - 0.01, 0.0), (lean, ROOF, 0.34), (POST_Z, ROOF, 0.22),
            (POST_Z + 0.04, CW_TOP - 0.05, 0.0)], step=math.pi / 20), 0.08)
        path = [Vector((x, y, z)) for z, y in frame]
        lengths = [0.0]
        for a, b in zip(path, path[1:]):
            lengths.append(lengths[-1] + (b - a).length)
        total = lengths[-1]

        def section(i, lengths=lengths, total=total):
            # Both posts flare a little towards their feet.
            foot = max(0.0, 1.0 - min(lengths[i], total - lengths[i]) / 0.35)
            return rh.tube(0.066, 0.072 + 0.04 * foot ** 1.5)
        parts.append(sweep("frame", path, section, GRAPHITE))
        parts.append(bevel(box("front_foot", (x, FENDER_TOP + 0.01, FRONT_FOOT), (0.10, 0.03, 0.15), GRAPHITE), 0.01, 2))
        parts.append(bevel(box("rear_foot", (x, CW_TOP - 0.035, POST_Z + 0.04), (0.11, 0.03, 0.17), GRAPHITE), 0.01, 2))
    # Roof: front and back cross tubes, cross slats between them.
    for z in (roof_front, POST_Z - 0.02):
        path = [Vector((x, ROOF + 0.002, z)) for x in (-GUARD_X, -0.2, 0.2, GUARD_X)]
        parts.append(sweep("cross", path, rh.tube(0.066, 0.064), GRAPHITE, side=Vector((0, 0, 1))))
    for k in range(5):
        z = roof_front + (POST_Z - 0.02 - roof_front) * (k + 1) / 6
        parts.append(bevel(box("slat", (0.0, ROOF + 0.012, z), (2 * GUARD_X - 0.04, 0.02, 0.05), GRAPHITE), 0.005, 1))
    for s in (-1.0, 1.0):
        parts.append(bevel(box("rail_strip", (s * (GUARD_X - 0.05), ROOF + 0.016, (roof_front + POST_Z) * 0.5),
            (0.03, 0.022, POST_Z - roof_front), GRAPHITE), 0.005, 1))
    parts += rh.roof_lamps(ROOF, roof_front - 0.015, POST_Z + 0.0, 0.30, 0.16)
    parts += rh.mirror(post, -GUARD_X - 0.035, 1.12)
    parts += rh.grab(post, -GUARD_X + 0.035, 0.72, 1.08)
    return parts


def main():
    body_blue = blue_body()
    shells = [bumper(), upper()]
    others = (shells + rh.fender(T, FENDER, 0.34, BLUE, lip=0.02) + rh.rear_flares(T, 0.70, 0.14, GRAPHITE, (-62.0, 48.0))
        + rh.cab(T, T.floor - 0.12, 0.28, (0.88, 0.50), -0.48)
        + rh.steps(SIDE - 0.035, STEP, -0.215, 0.20, (CW_SIDE - 0.005, BOTTOM + 0.045), SIDE - 0.04)
        + details())
    tire_front = join("TireFront", rh.pneumatic_tire(T.fr, T.fw, 16, 0.042, BLUE))
    tire_rear = join("TireRear", rh.pneumatic_tire(T.rr, T.rw, 14, 0.036, BLUE))
    rh.finish(T, OUT, body_blue, shells, others, guard(), tire_front, tire_rear)


if __name__ == "__main__":
    main()
