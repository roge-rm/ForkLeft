"""Empty Container Handler for ForkLeft.

Run headless from the repo root:
    blender -b --factory-startup -P art/blender/container_handler.py -- [output.glb]

Same frame and finish as diesel.py and rough_heavy.py: Godot truck metres (x right, y up,
z back, ground at y = GROUND in the playing pose), one mesh per part, ambient occlusion
baked into COLOR_0. Parts are Body and Guard (the enclosed cab on the right) in the truck
frame, TireFront and TireRear in the hub frame (local Y on the axle, out on the left wheel;
the game turns the right ones over), and Spreader with its origin at the centre of the four
twistlocks on the lock plane. The mast is gameplay geometry, so it only goes in the AO bake.
The handler_ivory and graphite materials are the repaintable ones.

The cab glass is single sided, facing out, with backface culling, so it reads dark from
outside and the in-cab camera sees through it.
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
ARGS = [a for a in ARGS if a != "--spreader"]
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = ARGS[0] if ARGS else os.path.join(ROOT, "art", "models", "container_handler.glb")

GRAPHITE = rh.GRAPHITE
LAMP_RED = rh.LAMP_RED
HAZARD = rh.HAZARD
IVORY = material("handler_ivory", "E6DECA", 0.36)
CAB_GLASS = material("cab_glass", "1E2630", 0.08, specular=0.7)
CAB_GLASS.use_backface_culling = True

across, plan, intersect = rh.across, rh.plan, rh.intersect
tube, round_section, densify_path = rh.tube, rh.round_section, rh.densify_path

# Hubs from truck.gd profile 9: front (x, z, radius, width), rear likewise, seat offset (0.47, 0.81, 0.49).
T = rh.spec(-0.80, (1.32, -1.78, 0.64, 0.40), (1.19, 1.78, 0.49, 0.34), -2.34, (0.47, 0.81, 0.49), lift=0.24)

# Ivory body: chassis half width, counterweight half width, underside, chassis deck top,
# counterweight front, top and back.
SIDE = 1.36
CW_SIDE = 1.40
BOTTOM = -0.36
DECK = 0.70
CW_FRONT, CW_TOP, REAR = 1.36, 1.58, 2.47
# Front mudguard inner outline off the front hub, (z, y, fillet). The top leaves 0.04 m
# over the tire at full travel.
FENDER = [(-0.74, 0.20, 0.0), (-0.66, 0.92, 0.26), (0.60, 0.92, 0.26), (0.80, 0.05, 0.0)]
FENDER_TOP = T.fy + 0.92 + rh.FENDER_T
# Cab box (truck.gd guard roof: x -0.245..1.185, y 2.48..2.60, z -0.395..1.295).
CX0, CX1 = -0.245, 1.185
CZ0, CZ1 = -0.395, 1.295
ROOF_Y = 2.48
PILLAR = 0.08
STACK = Vector((-1.02, CW_TOP, 1.62))
RAIL_X = 0.61


def cutters(front=True, rear=True):
    return rh.arch_cutters(T, FENDER, front, rear, front_x=0.03)


# ---------------------------------------------------------------- ivory chassis and counterweight


def ivory_body():
    pieces = []
    # Long chassis between the axles, flat deck on top.
    side = fillet([(-0.96, BOTTOM, 0.0), (-0.96, DECK, 0.04), (CW_FRONT + 0.05, DECK, 0.0), (CW_FRONT + 0.05, BOTTOM, 0.0)],
        closed=True)
    mid = prism("mid", side, -SIDE, SIDE)
    front_view = fillet([(-SIDE, BOTTOM - 0.01, 0.05), (-SIDE, DECK, 0.06), (SIDE, DECK, 0.06), (SIDE, BOTTOM - 0.01, 0.05)],
        closed=True)
    intersect(mid, [across("across", front_view, -1.2, 1.6)])
    pieces.append(mid)
    # Front frame between the drive tires, sloped back to clear the mast rails at full back tilt.
    frame = fillet([(-2.00, BOTTOM, 0.0), (-1.76, 0.60, 0.04), (-0.90, 0.60, 0.0), (-0.90, BOTTOM, 0.0)], closed=True)
    pieces.append(prism("front_frame", frame, -1.05, 1.05))
    # Counterweight: tall block across the back, rounded over the top and at the corners.
    cw_side = fillet([(CW_FRONT, BOTTOM, 0.0), (CW_FRONT, CW_TOP, 0.05), (2.14, CW_TOP, 0.28), (REAR, 1.16, 0.12),
        (REAR, BOTTOM + 0.08, 0.05), (REAR - 0.10, BOTTOM, 0.0)], closed=True)
    cw = prism("counterweight", cw_side, -CW_SIDE, CW_SIDE)
    cw_front = fillet([(-CW_SIDE, BOTTOM - 0.01, 0.05), (-CW_SIDE, CW_TOP, 0.20), (CW_SIDE, CW_TOP, 0.20),
        (CW_SIDE, BOTTOM - 0.01, 0.05)], closed=True)
    cw_plan = fillet([(-CW_SIDE, 1.20, 0.0), (-CW_SIDE, REAR, 0.38), (CW_SIDE, REAR, 0.38), (CW_SIDE, 1.20, 0.0)],
        closed=True)
    intersect(cw, [across("across", cw_front, 1.2, 2.6), plan("plan", cw_plan, -0.5, 1.8)])
    pieces.append(cw)

    def shape(p):
        # Rubbing groove along the chassis sides and a belt line round the counterweight.
        if abs(p.x) > SIDE - 0.02 and -0.90 < p.z < CW_FRONT:
            p.x -= math.copysign(0.011 * math.exp(-((p.y - 0.12) / 0.018) ** 2), p.x)
        elif abs(p.x) > CW_SIDE - 0.02 and CW_FRONT + 0.03 < p.z < 2.05:
            p.x -= math.copysign(0.010 * math.exp(-((p.y - 1.00) / 0.016) ** 2), p.x)
        return p
    body = remesh_solid("Ivory", pieces, 0.012, 8, IVORY, None, cutters(), shape=shape)
    decimate_smooth(body, 5200)
    return body


def bumper():
    """Dark bumper round the bottom of the counterweight, behind the rear tires."""
    outline = fillet([(-CW_SIDE - 0.012, 2.20, 0.0), (-CW_SIDE - 0.012, REAR + 0.03, 0.40),
        (CW_SIDE + 0.012, REAR + 0.03, 0.40), (CW_SIDE + 0.012, 2.20, 0.0)], closed=True)
    solid = plan("bumper", outline, BOTTOM - 0.03, 0.0)
    front_view = fillet([(-1.46, BOTTOM - 0.03, 0.05), (-1.46, 0.0, 0.0), (1.46, 0.0, 0.0), (1.46, BOTTOM - 0.03, 0.05)],
        closed=True)
    intersect(solid, [across("across", front_view, 2.1, 2.6)])
    part = remesh_solid("Bumper", [solid], 0.012, 6, DARK, None, cutters(front=False))
    decimate_smooth(part, 700)
    return part


# ---------------------------------------------------------------- graphite upper body


def upper():
    """Engine hood on the left of the deck, the cab pedestal on the right and the inner
    fender walls."""
    pieces = []
    hood_side = fillet([(-0.92, DECK - 0.05, 0.0), (-0.92, 1.02, 0.06), (0.10, 1.30, 0.10), (CW_FRONT + 0.04, 1.30, 0.0),
        (CW_FRONT + 0.04, DECK - 0.05, 0.0)], closed=True)
    hood = prism("hood", hood_side, -1.34, -0.31)
    hood_front = fillet([(-1.34, DECK - 0.06, 0.0), (-1.34, 1.30, 0.08), (-0.31, 1.30, 0.04), (-0.31, DECK - 0.06, 0.0)],
        closed=True)
    intersect(hood, [across("across", hood_front, -1.0, 1.5)])
    pieces.append(hood)
    pieces.append(prism("pedestal", [(CZ0 + 0.03, DECK - 0.05), (CZ0 + 0.03, T.floor), (CZ1 - 0.03, T.floor),
        (CZ1 - 0.03, DECK - 0.05)], CX0 + 0.03, CX1 - 0.03))
    pieces += rh.inner_walls(T, FENDER, 1.05, 1.09, 0.10)
    part = remesh_solid("Graphite", pieces, 0.012, 8, GRAPHITE, None, cutters())
    decimate_smooth(part, 2200)
    return part


# ---------------------------------------------------------------- cab interior (Body)


def cab_inside():
    """Dash, mast frame and tilt brackets, floor, steering wheel, levers and the LPG's seat,
    all moved with the cab offset like the operator."""
    parts = []
    move = Matrix.Translation(T.cab)
    cx = T.cab.x
    # The LPG's dash pod, run forward to the windscreen.
    cowl = fillet([(-0.88, 0.24, 0.0), (-0.88, 0.50, 0.04), (-0.70, 0.60, 0.05), (-0.49, 0.60, 0.05),
        (-0.455, 0.48, 0.04), (-0.475, 0.24, 0.0)], closed=True)
    pod = prism("cowl", cowl, -0.34, 0.34)
    pod_front = fillet([(-0.34, 0.20, 0.0), (-0.34, 0.60, 0.06), (0.34, 0.60, 0.06), (0.34, 0.20, 0.0)], closed=True)
    intersect(pod, [across("across", pod_front, -1.0, -0.3)])
    pod.data.transform(move)
    pod = remesh_solid("Cowl", [pod], 0.009, 5, GRAPHITE, None)
    decimate_smooth(pod, 500)
    parts.append(pod)
    m = T.mast
    frame = prism("frame", [(m.z + 0.30, m.y + 0.25), (m.z + 0.42, 0.30), (m.z + 0.52, 0.30), (m.z + 0.52, m.y + 0.25)],
        -0.50, 0.50, DARK)
    parts.append(bevel(frame, 0.014, 1))
    for s in (-1.0, 1.0):
        parts.append(bevel(box("tilt_bracket", (s * 0.44, m.y + 0.40, m.z + 0.45), (0.13, 0.14, 0.12), DARK), 0.012, 1))
        parts.append(cylinder("tilt_pin", (s * 0.44, m.y + 0.40, m.z + 0.43), 0.03, 0.16, "x", 10, STEEL))
    fy = T.floor
    parts.append(bevel(box("floor", (cx, fy + 0.008, (CZ0 + CZ1) * 0.5), (CX1 - CX0 - 0.12, 0.016, CZ1 - CZ0 - 0.12)), 0.005, 1))
    parts[-1].data.materials.append(DARK)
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
    for part in compact.seat():
        if part.name.startswith("arm"):
            bpy.data.objects.remove(part)
            continue
        part.data.transform(Matrix.Translation(T.cab + Vector((0.0, -0.005, 0.06))))
        parts.append(part)
    return parts


def details():
    parts = []
    # Radiator grille in the counterweight back, lamps either side, tow jaw and stripes.
    parts.append(bevel(box("grille", (0.0, 0.62, REAR - 0.004), (0.90, 0.46, 0.024), DARK), 0.02, 2))
    for k in range(10):
        parts.append(box("louvre", (0.0, 0.43 + k * 0.042, REAR + 0.008), (0.84, 0.016, 0.014), GRAPHITE))
    parts.append(bevel(box("tow_jaw", (0.0, BOTTOM + 0.16, REAR + 0.045), (0.30, 0.20, 0.06), DARK), 0.012, 1))
    parts.append(cylinder("tow_pin", (0.0, BOTTOM + 0.16, REAR + 0.06), 0.04, 0.26, "y", 10, STEEL))
    parts += rh.hazard_panel(REAR + 0.032, BOTTOM - 0.02, -0.01, 0.20, 0.90)
    for s in (-1.0, 1.0):
        x = s * 0.74
        parts.append(bevel(box("lamp_bezel", (x, 0.62, REAR - 0.008), (0.18, 0.36, 0.03), DARK), 0.014, 1))
        parts.append(box("lamp_amber", (x, 0.74, REAR + 0.009), (0.14, 0.08, 0.012), AMBER))
        parts.append(box("lamp_red", (x, 0.62, REAR + 0.009), (0.14, 0.12, 0.012), LAMP_RED))
        parts.append(box("lamp_reverse", (x, 0.50, REAR + 0.009), (0.14, 0.07, 0.012), GLASS))
        parts.append(cylinder("lift_eye", (s * 1.10, CW_TOP + 0.03, 1.95), 0.07, 0.04, "x", 12, DARK))
        # Louvred panel on each counterweight side.
        x = s * (CW_SIDE + 0.002)
        parts.append(bevel(box("side_grille", (x, 1.22, 1.78), (0.016, 0.26, 0.56), DARK), 0.01, 1))
        for k in range(5):
            parts.append(box("side_louvre", (x + s * 0.008, 1.12 + k * 0.05, 1.78), (0.012, 0.018, 0.52), GRAPHITE))
        parts.append(box("side_marker", (s * (SIDE + 0.006), 0.45, -0.70), (0.014, 0.06, 0.10), AMBER))
        # Head lamps on the front mudguards.
        z = T.fz - 0.40
        parts.append(bevel(box("head_housing", (s * T.fx, FENDER_TOP + 0.08, z), (0.26, 0.16, 0.16), DARK), 0.016, 1))
        parts.append(box("head_lens", (s * T.fx, FENDER_TOP + 0.08, z - 0.082), (0.21, 0.11, 0.01), GLASS))
        parts.append(box("indicator", (s * (T.fx + 0.17), FENDER_TOP + 0.06, z - 0.03), (0.06, 0.06, 0.06), AMBER))
        parts.append(bevel(box("sill", (s * (SIDE - 0.01), BOTTOM + 0.03, 0.12), (0.05, 0.08, 1.90), DARK), 0.01, 1))
    # Louvres and the fuel filler on the left hood.
    parts.append(bevel(box("hood_grille", (-0.83, 1.31, 0.75), (0.70, 0.016, 0.70), DARK), 0.012, 1))
    for k in range(10):
        parts.append(box("hood_louvre", (-1.12 + k * 0.064, 1.32, 0.75), (0.024, 0.012, 0.64), GRAPHITE))
    parts.append(cylinder("fuel_ring", (-(SIDE + 0.002), 0.40, 0.60), 0.08, 0.02, "x", 16, DARK))
    parts.append(cylinder("fuel_cap", (-(SIDE + 0.014), 0.40, 0.60), 0.055, 0.022, "x", 14, STEEL))
    parts.append(bevel(box("oil_cap", (SIDE + 0.008, 0.40, 0.90), (0.02, 0.10, 0.10), DARK), 0.008, 1))
    # Exhaust stack on the left behind the hood, with a heat shield and rain bend.
    s = STACK
    parts.append(bevel(box("muffler", (s.x, CW_TOP + 0.10, s.z), (0.26, 0.14, 0.26), DARK), 0.025, 1))
    top = ROOF_Y + 0.22
    path = [Vector((s.x, CW_TOP + 0.15, s.z)), Vector((s.x, top - 0.08, s.z))]
    path += [Vector((s.x, top - 0.08 + 0.08 * math.sin(a), s.z + 0.08 - 0.08 * math.cos(a)))
        for a in (math.radians(22.5 * k) for k in range(1, 5))]
    parts.append(sweep("stack", path, round_section(0.055, 12), STEEL))
    parts.append(bevel(box("shield", (s.x, 2.05, s.z), (0.15, 0.60, 0.15), DARK), 0.02, 1))
    # Pre-cleaner on the hood beside the cab.
    parts.append(cylinder("intake", (-0.50, 1.45, 1.10), 0.045, 0.30, "y", 12, DARK))
    parts.append(rh.solid_lathe("cleaner", [(0.0, 1.58), (0.10, 1.58), (0.10, 1.72), (0.085, 1.75), (0.0, 1.76)], 16,
        GRAPHITE, Vector((-0.50, 0, 1.10))))
    return parts


def steps_right():
    """Ladder up the right side to the cab door: two hung steps, the deck walkway and a rail."""
    parts = []
    z, length = -0.05, 0.42
    for y, x in ((-0.38, SIDE + 0.07), (0.18, SIDE + 0.05)):
        parts.append(bevel(box("step", (x, y, z), (0.18, 0.03, length), STEEL), 0.006, 1))
        for k in range(5):
            parts.append(box("tread", (x, y + 0.019, z - 0.17 + k * 0.085), (0.15, 0.008, 0.02), DARK))
    for dz in (-length * 0.5 - 0.02, length * 0.5 + 0.02):
        parts.append(bevel(box("stringer", (SIDE + 0.07, -0.10, z + dz), (0.05, 0.62, 0.035), DARK), 0.006, 1))
    parts.append(bevel(box("walkway", (SIDE - 0.08, DECK + 0.012, 0.45), (0.18, 0.024, 1.60), RUBBER), 0.006, 1))
    # Hand rails up the cab side, beside the door.
    for zz in (-0.30, 0.40):
        path = [Vector((CX1 + 0.015, 1.20, zz)), Vector((CX1 + 0.07, 1.24, zz)), Vector((CX1 + 0.07, 2.06, zz)),
            Vector((CX1 + 0.015, 2.10, zz))]
        parts.append(sweep("grab", densify_path(path, 2), round_section(0.017, 8), HAZARD))
    return parts


# ---------------------------------------------------------------- cab shell (Guard)


def cab_shell():
    """Pillars, lower panels, roof frame and cream roof of the enclosed cab. The glass is
    built separately in glass()."""
    parts = []
    y0, y1 = T.floor, ROOF_Y
    h = PILLAR * 0.5
    corners = [(CX0 + h, CZ0 + h), (CX1 - h, CZ0 + h), (CX0 + h, CZ1 - h), (CX1 - h, CZ1 - h)]
    for x, z in corners + [(CX0 + h, 0.50), (CX1 - h, 0.50)]:
        parts.append(bevel(box("pillar", (x, (y0 + y1) * 0.5, z), (PILLAR, y1 - y0, PILLAR), GRAPHITE), 0.014, 1))
    # Lower panels: low at the front for the view down, waist height at the sides and back.
    for centre, size in (((0.47, y0 + 0.11, CZ0 + 0.025), (CX1 - CX0, 0.22, 0.05)),
            ((0.47, y0 + 0.28, CZ1 - 0.025), (CX1 - CX0, 0.56, 0.05)),
            ((CX0 + 0.025, y0 + 0.20, 0.45), (0.05, 0.40, CZ1 - CZ0)),
            ((CX1 - 0.025, y0 + 0.20, 0.45), (0.05, 0.40, CZ1 - CZ0))):
        parts.append(bevel(box("panel", centre, size, GRAPHITE), 0.012, 1))
    # Roof frame band and the cream roof with a short sun visor at the front.
    parts.append(bevel(box("roof_band", (0.47, y1 - 0.03, 0.45), (CX1 - CX0, 0.06, CZ1 - CZ0)), 0.012, 1))
    parts[-1].data.materials.append(GRAPHITE)
    roof = bevel(box("roof", (0.47, y1 + 0.06, 0.42), (CX1 - CX0 + 0.04, 0.12, CZ1 - CZ0 + 0.10), CREAM), 0.04, 2)
    parts.append(roof)
    # Door seam, handle and hinges on the right side.
    for z in (-0.33, 0.43):
        parts.append(box("door_seam", (CX1 + 0.002, y0 + 0.75, z), (0.006, 1.30, 0.012), DARK))
    parts.append(box("door_handle", (CX1 + 0.02, y0 + 0.48, 0.34), (0.03, 0.03, 0.12), STEEL))
    # Wiper parked across the bottom of the windscreen.
    wiper = box("wiper", (0.0, 0.0, 0.0), (0.62, 0.02, 0.015), DARK)
    wiper.data.transform(Matrix.Translation((0.40, y0 + 0.30, CZ0 - 0.012)) @ Matrix.Rotation(0.12, 4, "Z"))
    parts.append(wiper)
    # Work lamps front and back on the roof edge, beacon on top.
    for x in (CX0 + 0.20, CX1 - 0.20):
        for z, face in ((CZ0 - 0.02, -1.0), (CZ1 + 0.02, 1.0)):
            parts.append(bevel(box("lamp", (x, y1 + 0.02, z), (0.13, 0.09, 0.08), DARK), 0.015, 1))
            parts.append(box("lamp_lens", (x, y1 + 0.02, z + face * 0.042), (0.10, 0.065, 0.01), GLASS))
    parts.append(cylinder("beacon_base", (0.06, y1 + 0.13, 1.10), 0.07, 0.04, "y", 16, DARK))
    parts.append(lathe("beacon", [(0.0, 0.0), (0.06, 0.0), (0.06, 0.06), (0.05, 0.10), (0.0, 0.11)], 16, AMBER,
        Vector((0.06, y1 + 0.15, 1.10))))
    # Mirrors on arms off the front pillars.
    for x, s in ((CX0, -1.0), (CX1, 1.0)):
        y = y0 + 1.00
        parts.append(sweep("mirror_arm", [Vector((x, y, CZ0 + 0.04)), Vector((x + s * 0.16, y, CZ0 - 0.02)),
            Vector((x + s * 0.24, y + 0.06, CZ0 - 0.02))], tube(0.026, 0.026), DARK))
        head = bevel(box("mirror", (0, 0, 0), (0.14, 0.22, 0.035), DARK), 0.014, 1)
        head.data.transform(Matrix.Translation((x + s * 0.28, y + 0.14, CZ0 - 0.02)) @ Matrix.Rotation(-s * 0.3, 4, "Y"))
        parts.append(head)
    return parts


def pane(name, corners):
    """Single-sided glass quad; `corners` run counter-clockwise seen from outside."""
    return mesh_object(name, corners, [(0, 1, 2, 3)], CAB_GLASS, closed=False)


def glass():
    y0, y1 = T.floor, ROOF_Y - 0.06
    zf, zb = CZ0 + 0.02, CZ1 - 0.02
    xl, xr = CX0 + 0.02, CX1 - 0.02
    lo_f, lo_s, lo_b = y0 + 0.22, y0 + 0.40, y0 + 0.56
    panes = [
        # Front, seen from -z.
        pane("glass_front", [(xr, lo_f, zf), (xl, lo_f, zf), (xl, y1, zf), (xr, y1, zf)]),
        # Back, seen from +z.
        pane("glass_back", [(xl, lo_b, zb), (xr, lo_b, zb), (xr, y1, zb), (xl, y1, zb)]),
        # Left, seen from -x.
        pane("glass_left", [(xl, lo_s, zf), (xl, lo_s, zb), (xl, y1, zb), (xl, y1, zf)]),
        # Right, seen from +x.
        pane("glass_right", [(xr, lo_s, zb), (xr, lo_s, zf), (xr, y1, zf), (xr, y1, zb)]),
    ]
    for p in panes:
        p.data.shade_flat()
    return panes


# ---------------------------------------------------------------- spreader (lock frame)


def spreader():
    """Top-lift spreader for one 20 ft container, origin at the centre of the four twistlocks
    on the lock plane (y = 0). Only the twistlock cones go below the plane, and nothing rises
    more than 0.48 above it. The headblock reaches back to the carriage at z +1.33."""
    parts = []
    # Main beam across the container, tapered at the ends.
    beam = fillet([(-2.86, 0.14, 0.0), (-2.86, 0.32, 0.0), (-2.40, 0.42, 0.06), (2.40, 0.42, 0.06), (2.86, 0.32, 0.0),
        (2.86, 0.14, 0.0)], closed=True)
    parts.append(bevel(across("main_beam", beam, -0.15, 0.15), 0.02, 1))
    parts[-1].data.materials.append(HAZARD)
    for s in (-1.0, 1.0):
        x = s * 2.93
        # End beam along the container end, carrying the two corner fittings.
        parts.append(bevel(box("end_beam", (x, 0.20, 0.0), (0.24, 0.26, 2.40), DARK), 0.02, 1))
        parts.append(bevel(box("end_cap", (x, 0.34, 0.0), (0.20, 0.04, 0.70), HAZARD), 0.01, 1))
        for z in (-1.10, 1.10):
            parts.append(bevel(box("lock_housing", (x, 0.06, z), (0.26, 0.12, 0.22), DARK), 0.012, 1))
            parts.append(cylinder("lock_cone", (x, -0.03, z), 0.045, 0.06, "y", 8, STEEL, radius2=0.06))
            # Landing pin flag that shows the lock is seated.
            parts.append(box("flag", (x - s * 0.15, 0.13, z), (0.04, 0.08, 0.06), HAZARD))
    # Headblock: two arms back to a plate on the carriage, braced to the main beam.
    for s in (-1.0, 1.0):
        parts.append(bevel(box("arm", (s * 0.32, 0.26, 0.74), (0.14, 0.22, 1.18), DARK), 0.015, 1))
        brace = box("brace", (0.0, 0.0, 0.0), (0.08, 0.10, 1.40), DARK)
        a = math.atan2(1.0, 0.95)
        brace.data.transform(Matrix.Translation((s * 0.80, 0.24, 0.55)) @ Matrix.Rotation(s * a, 4, "Y"))
        parts.append(brace)
    parts.append(bevel(box("plate", (0.0, 0.26, 1.30), (1.10, 0.38, 0.06), DARK), 0.012, 1))
    parts.append(bevel(box("rotator", (0.0, 0.40, 0.55), (0.50, 0.12, 0.50), GRAPHITE), 0.02, 1))
    for s in (-1.0, 1.0):
        parts.append(cylinder("hose", (s * 0.14, 0.44, 0.92), 0.025, 0.70, "z", 8, RUBBER))
    return parts


# ---------------------------------------------------------------- tires (hub frame, axle +Y facing out)


def tire(radius, width, lugs, depth):
    return rh.pneumatic_tire(radius, width, lugs, depth, HAZARD, spokes=8)


# ---------------------------------------------------------------- bake and export


def heavy_mast():
    """Stand-ins for the heavy mast and carriage at rest, for the AO bake only."""
    m = T.mast
    staged = []
    for x in (-RAIL_X, RAIL_X):
        staged.append(box("rail", (x, m.y + 1.76, m.z + 0.13), (0.14, 3.36, 0.17)))
    staged.append(box("carriage", (0.0, m.y + 0.27, m.z - 0.02), (1.40, 0.40, 0.13)))
    return staged


def main():
    paint = ivory_body()
    shells = [bumper(), upper()]
    others = (shells + rh.fender(T, FENDER, 0.52, IVORY) + cab_inside() + details() + steps_right())
    guard_obj = join("Guard", cab_shell())
    panes = glass()
    spreader_obj = join("Spreader", spreader())
    tire_front = join("TireFront", tire(T.fr, T.fw, 14, 0.055))
    tire_rear = join("TireRear", tire(T.rr, T.rw, 12, 0.048))

    floor = box("floor", (0.0, T.ground - 0.01, 0.0), (9.0, 0.02, 9.0))
    staged = heavy_mast()
    for hub, tire_obj in ((Vector((T.fx, T.fy, T.fz)), tire_front), (Vector((T.rx, T.ry, T.rz)), tire_rear)):
        for right in (False, True):
            at = hub.copy()
            at.x = at.x if right else -at.x
            staged.append(place(tire_obj, hub_matrix(at, right)))
    # The paint shell takes no AO from the small parts on it. The glass stays out of the
    # bake so the cab inside is not shaded as if shut in.
    bake_ao([paint], shells + [guard_obj] + staged + [floor], 0.34)
    bake_ao(others + [guard_obj], [paint] + staged + [floor], 0.26)
    bake_ao(panes, [], 0.05, samples=8)
    join("Body", [paint] + others)
    join("Guard", [guard_obj] + panes)
    bake_ao([spreader_obj], [], 0.14)
    bake_ao([tire_front], [], 0.10, floor=0.35)
    bake_ao([tire_rear], [], 0.09, floor=0.35)
    for obj in staged + [floor]:
        bpy.data.objects.remove(obj)
    for obj in list(SCENE.objects):
        if obj.name not in ("Body", "Guard", "Spreader", "TireFront", "TireRear"):
            print("dropping stray", obj.name)
            bpy.data.objects.remove(obj)
    export(OUT)


if __name__ == "__main__":
    main()
