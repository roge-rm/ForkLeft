"""Mini Electric forklift for ForkLeft.

Run headless from the repo root:
    blender -b --factory-startup -P art/blender/mini.py -- [output.glb]

Same frame and finish as compact.py: Godot truck metres (x right, y up, z back, ground at
y = -0.437), one mesh per part in the frame of the node it hangs on (see
art/kit/starter_truck.gd), ambient occlusion baked into COLOR_0. The game does not scale
the Mini's bodywork.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *  # noqa: E402,F401,F403
from mathutils import Matrix, Vector  # noqa: E402

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = ARGS[0] if ARGS else os.path.join(ROOT, "art", "models", "mini.glb")

GROUND = -0.437
FRONT_HUB = Vector((-0.379, -0.245, -0.49))
REAR_HUB = Vector((0.0, -0.294, 0.49))
FRONT_R, FRONT_W = 0.192, 0.137
REAR_R, REAR_W = 0.143, 0.126
# MastMount in the truck, and the carriage at its lowest fork height.
MAST = Vector((0.0, -0.40, -0.65))
CARRIAGE = MAST + Vector((0.0, 0.05, 0.0))
TINE = (0.11, 0.045, 1.04)
TINE_SPACING = 0.31
# Lift chains hang this far out from the mast centre (starter_truck.gd CHAIN_X), just in
# front of the outer rails so the cab view between the rails stays clear.
CHAIN_X = 0.225

# Body: half width, top of the side walls, front and rear faces, underside.
SIDE = 0.38
TOP = 0.40
FRONT = -0.585
REAR = 0.66
BOTTOM = -0.29
# Battery bay opening in the sides: front and back edges and its sill.
BAY_FRONT, BAY_REAR, SILL = -0.44, 0.56, 0.05
FLOOR = 0.25
ROOF = 1.44


# ---------------------------------------------------------------- yellow body

def shell():
    side = fillet([(FRONT, BOTTOM + 0.04, 0.0), (FRONT, TOP, 0.035), (REAR, TOP, 0.06), (REAR, BOTTOM, 0.05),
        (FRONT + 0.04, BOTTOM, 0.0)], closed=True)
    solid = prism("shell", side, -SIDE, SIDE)
    # Rounds along the top edges (front view) and on the corners (plan view).
    across = fillet([(-SIDE, BOTTOM - 0.01, 0.03), (-SIDE, TOP, 0.035), (SIDE, TOP, 0.035), (SIDE, BOTTOM - 0.01, 0.03)],
        closed=True)
    across_solid = prism("across", across, FRONT - 0.05, REAR + 0.05)
    across_solid.data.transform(Matrix(((0, 0, 1, 0), (0, 1, 0, 0), (1, 0, 0, 0), (0, 0, 0, 1))))
    plan = fillet([(-SIDE, FRONT, 0.03), (-SIDE, REAR, 0.10), (SIDE, REAR, 0.10), (SIDE, FRONT, 0.03)], closed=True)
    plan_solid = prism("plan", [(z, x) for x, z in plan], BOTTOM - 0.05, TOP + 0.05)
    plan_solid.data.transform(Matrix(((0, 1, 0, 0), (1, 0, 0, 0), (0, 0, 1, 0), (0, 0, 0, 1))))
    for other in (across_solid, plan_solid):
        mod = solid.modifiers.new("shape", "BOOLEAN")
        mod.operation = "INTERSECT"
        mod.solver = "EXACT"
        mod.object = other
        apply_modifiers(solid)
        bpy.data.objects.remove(other)
    cutters = []
    # Battery bay right through the top half, leaving the sill, the front cheeks and the rear band.
    bay = fillet([(BAY_FRONT, 0.8, 0.0), (BAY_FRONT, SILL, 0.03), (BAY_REAR, SILL, 0.12), (BAY_REAR, 0.8, 0.0)],
        closed=True)
    cutters.append(prism("bay", bay, -0.6, 0.6))
    # Toe board between the front cheeks, level with the floor.
    cutters.append(box("toe", (0.0, FLOOR + 0.3, (FRONT + BAY_FRONT) * 0.5 - 0.02), (0.60, 0.6, BAY_FRONT - FRONT + 0.1)))
    for s in (-1.0, 1.0):
        cutters.append(cylinder("front_arch", (s * 0.40, FRONT_HUB.y, FRONT_HUB.z), FRONT_R + 0.025, 0.21, "x", 48))
    # The rear steering tire sweeps a ball round its hub at any lock.
    reach = math.hypot(REAR_R, REAR_W * 0.5) + 0.03
    dome = lathe("rear_arch", [(0.0, -0.32), (reach, -0.32), (reach, 0.0), (reach * 0.87, reach * 0.5),
        (reach * 0.5, reach * 0.87), (0.0, reach)], 40, centre=REAR_HUB)
    bm = bmesh.new()
    bm.from_mesh(dome.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.holes_fill(bm, edges=bm.edges, sides=0)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(dome.data)
    bm.free()
    cutters.append(dome)
    # Gussets where the guard posts rise out of the front cheeks and the rear band.
    pieces = [solid]
    for s in (-1.0, 1.0):
        for outline in ([(FRONT, TOP - 0.03), (BAY_FRONT, TOP - 0.03), (-0.49, 0.52), (FRONT + 0.012, 0.54)],
                [(BAY_REAR, TOP - 0.03), (REAR, TOP - 0.03), (0.648, 0.50), (0.553, 0.50)]):
            pieces.append(prism("gusset", outline, s * (SIDE - 0.048), s * SIDE))
    body = remesh_solid("Yellow", pieces, 0.008, 10, YELLOW, None, cutters)
    decimate_smooth(body, 4200)
    return [body]


def side_trim():
    """Dark stripe along the lower sides ending in hatching, rear vents and bumper feet."""
    parts = []
    for s in (-1.0, 1.0):
        x = s * (SIDE + 0.0005)
        parts.append(bevel(box("stripe", (x, -0.13, 0.11), (0.006, 0.08, 0.82), DARK), 0.002, 1))
        for k in range(5):
            parts.append(box("hatch", (x, -0.13, 0.545 + k * 0.016), (0.006, 0.08, 0.007), DARK))
        for k in range(6):
            parts.append(bevel(box("vent", (x, 0.13 + k * 0.03, 0.615), (0.006, 0.012, 0.055), DARK), 0.002, 1))
        parts.append(bevel(box("foot", (s * 0.30, BOTTOM - 0.012, REAR - 0.05), (0.08, 0.03, 0.08), RUBBER), 0.008, 1))
    return parts


def rear_details():
    parts = []
    for y in (0.0, 0.035, 0.07):
        parts.append(bevel(box("grille", (0.0, y, REAR + 0.002), (0.24, 0.014, 0.012), DARK), 0.003, 1))
    parts.append(cylinder("pin", (0.0, -0.17, REAR + 0.015), 0.028, 0.06, "z", 12, STEEL))
    parts.append(bevel(box("pin_plate", (0.0, -0.17, REAR + 0.004), (0.13, 0.08, 0.016), DARK), 0.006, 1))
    for s in (-1.0, 1.0):
        parts.append(bevel(box("tail_lamp", (s * 0.25, 0.30, REAR + 0.006), (0.09, 0.045, 0.014), AMBER), 0.005, 1))
        parts.append(bevel(box("tail_bezel", (s * 0.25, 0.30, REAR + 0.001), (0.11, 0.062, 0.012), DARK), 0.004, 1))
    return parts


# ---------------------------------------------------------------- battery, cab and seat

def cab():
    # Battery block under the seat and the footwell tub, one dark solid.
    dark = [box("battery", (0.0, 0.1925, (BAY_FRONT + BAY_REAR) * 0.5), (0.66, 0.385, BAY_REAR - BAY_FRONT))]
    well = box("well", (0.0, FLOOR + 0.3, (BAY_FRONT - 0.03 - 0.01) * 0.5), (0.60, 0.6, -0.01 - BAY_FRONT + 0.03))
    dark_solid = remesh_solid("Battery", dark, 0.008, 6, VINYL, None, [well])
    decimate_smooth(dark_solid, 1200)
    parts = [dark_solid]
    # Battery lid with a lifting handle at its front.
    parts.append(bevel(box("lid", (0.0, 0.395, 0.275), (0.67, 0.024, 0.575), VINYL), 0.008, 2))
    parts.append(bevel(box("lid_handle", (0.0, 0.40, -0.02), (0.16, 0.02, 0.03), STEEL), 0.006, 1))
    # Floor plate over the toe board and well, with rubber ribs.
    parts.append(bevel(box("floor", (0.0, FLOOR - 0.012, (FRONT + 0.005 - 0.01) * 0.5), (0.60, 0.024, -0.01 - FRONT - 0.005),
        DARK), 0.006, 1))
    for k in range(7):
        parts.append(box("rib", (0.0, FLOOR + 0.004, -0.42 + k * 0.06), (0.46, 0.008, 0.022), RUBBER))
    # Steering pedestal rising from the toe board.
    pedestal = fillet([(FRONT + 0.005, FLOOR - 0.01, 0.0), (FRONT + 0.005, 0.52, 0.04), (-0.53, 0.56, 0.03),
        (-0.47, 0.52, 0.03), (-0.47, FLOOR - 0.01, 0.0)], closed=True)
    ped = remesh_solid("Pedestal", [prism("pedestal", pedestal, -0.10, 0.10)], 0.006, 6, DARK, None)
    decimate_smooth(ped, 700)
    parts.append(ped)
    parts += steering_wheel((0.0, 0.62, -0.46), 0.90, 0.135, 0.14)
    # Lift and tilt levers on a console right of the pedestal.
    parts.append(bevel(box("console", (0.26, 0.47, -0.54), (0.13, 0.10, 0.09), DARK), 0.015, 2))
    column = Matrix.Rotation(0.5, 4, "X")
    for i, x in enumerate((0.235, 0.29)):
        stem = cylinder("lever", (0, 0, 0), 0.008, 0.10, "y", 8, STEEL)
        stem.data.transform(Matrix.Translation((x, 0.565, -0.57)) @ column)
        knob = bevel(box("lever_knob", (0, 0, 0), (0.028, 0.042, 0.034), ORANGE if i == 0 else VINYL), 0.008, 2)
        knob.data.transform(Matrix.Translation((x, 0.622, -0.539)) @ column)
        parts += [stem, knob]
    return parts


# ---------------------------------------------------------------- overhead guard

def guard():
    parts = []
    bar = rounded_rect(0.045, 0.10, 0.012, 2)
    for s in (-1.0, 1.0):
        # One flat bar per side: front post up from the cheek, roof rail, rear post down into the rear band.
        frame = densify(fillet([(0.60, 0.30, 0.0), (0.60, ROOF, 0.16), (-0.32, ROOF, 0.26), (-0.53, 0.30, 0.0)],
            step=math.pi / 16), 0.10)
        x = s * (SIDE - 0.026)
        parts.append(sweep("frame", [Vector((x, y, z)) for z, y in frame], bar, YELLOW))
        # Rubber trim along the inner edge of the frame.
        trim = []
        for i, (z, y) in enumerate(frame):
            a = Vector(frame[max(i - 1, 0)])
            b = Vector(frame[min(i + 1, len(frame) - 1)])
            t = (b - a).normalized()
            trim.append(Vector((x, y + t.x * 0.051, z - t.y * 0.051)))
        parts.append(sweep("trim", trim, rounded_rect(0.034, 0.008, 0.003, 1), RUBBER))
    flat = rounded_rect(0.09, 0.05, 0.02, 2)
    for z in (-0.10, 0.44):
        path = [Vector((x, ROOF, z)) for x in (-0.33, -0.1, 0.1, 0.33)]
        parts.append(sweep("cross", path, flat, YELLOW, side=Vector((0, 0, 1))))
    for k in range(5):
        x = -0.24 + k * 0.12
        parts.append(bevel(box("slat", (x, ROOF + 0.012, 0.17), (0.075, 0.014, 0.50), YELLOW), 0.004, 1))
    # Grab handle inside the left front post.
    grip = [Vector((-0.318, y, z)) for z, y in fillet([(-0.437, 0.82, 0.0), (-0.39, 0.84, 0.03), (-0.345, 1.07, 0.03),
        (-0.386, 1.10, 0.0)])]
    parts.append(sweep("grip", grip, rounded_rect(0.022, 0.022, 0.01, 2), DARK))
    # Work lamp under the front cross bar, beacon on the rear one.
    parts.append(bevel(box("lamp", (-0.20, ROOF - 0.06, -0.11), (0.085, 0.07, 0.065), DARK), 0.012, 2))
    parts.append(bevel(box("lamp_lens", (-0.20, ROOF - 0.06, -0.144), (0.062, 0.05, 0.008), GLASS), 0.003, 1))
    parts.append(cylinder("beacon_base", (0.20, ROOF + 0.04, 0.44), 0.05, 0.03, "y", 20, DARK))
    parts.append(lathe("beacon", [(0.0, 0.0), (0.045, 0.0), (0.045, 0.045), (0.037, 0.075), (0.0, 0.083)], 20, AMBER,
        Vector((0.20, ROOF + 0.055, 0.44))))
    return parts


# ---------------------------------------------------------------- mast, carriage and forks (MastMount frame)

def mast_outer():
    parts = []
    height = 1.95
    for s in (-1.0, 1.0):
        parts.append(bevel(box("rail", (s * 0.255, height * 0.5, 0.015), (0.08, height, 0.09), DARK), 0.012, 2))
        parts.append(box("channel", (s * 0.255, height * 0.5, -0.031), (0.036, height - 0.08, 0.004), RUBBER))
        parts.append(bevel(box("mark", (s * 0.255, 0.10, 0.061), (0.04, 0.10, 0.004), ORANGE), 0.002, 1))
        # Lift cylinder right behind each inner rail, so the view between the rails stays clear.
        parts.append(cylinder("lift", (s * 0.165, 0.78, 0.035), 0.022, 1.40, "y", 16, DARK))
        parts.append(cylinder("lift_foot", (s * 0.165, 0.06, 0.035), 0.03, 0.06, "y", 16, DARK))
        parts.append(cylinder("lift_head", (s * 0.165, 1.48, 0.035), 0.028, 0.04, "y", 16, DARK))
        parts.append(cylinder("tilt", (s * 0.255, 0.60, 0.11), 0.022, 0.12, "z", 12, STEEL))
        parts.append(cylinder("tilt_eye", (s * 0.255, 0.60, 0.065), 0.034, 0.05, "x", 12, DARK))
        hose = [Vector((s * 0.225, y, 0.05 + 0.006 * math.sin(y * 3.0))) for y in (0.08, 0.4, 0.8, 1.2, 1.45)]
        parts.append(sweep("hose", hose, [(math.cos(a) * 0.011, math.sin(a) * 0.011)
            for a in (math.tau * j / 8 for j in range(8))], RUBBER))
    # Top tie at the back of the rails, foot tie at the bottom.
    parts.append(bevel(box("head", (0.0, height - 0.035, 0.045), (0.55, 0.07, 0.03), DARK), 0.01, 2))
    parts.append(bevel(box("foot", (0.0, 0.04, 0.02), (0.44, 0.07, 0.08), DARK), 0.012, 1))
    return parts


def mast_inner():
    parts = []
    height = 1.89
    for s in (-1.0, 1.0):
        parts.append(bevel(box("rail", (s * 0.165, height * 0.5 + 0.02, -0.02), (0.065, height, 0.06), DARK), 0.01, 2))
        parts.append(box("face", (s * 0.165, height * 0.5 + 0.02, -0.051), (0.026, height - 0.06, 0.004), RUBBER))
        # Chain sheave on a pin out of the rail, in front of the outer rail.
        parts.append(cylinder("sheave", (s * CHAIN_X, 1.60, -0.05), 0.042, 0.035, "x", 20, DARK))
        parts.append(cylinder("sheave_pin", (s * (CHAIN_X - 0.02), 1.60, -0.05), 0.014, 0.09, "x", 10, STEEL))
        # Ram rod from the crosshead down into the lift cylinder on the outer stage.
        parts.append(cylinder("rod", (s * 0.165, 1.18, 0.035), 0.013, 1.40, "y", 10, STEEL))
    parts.append(bevel(box("crosshead", (0.0, height - 0.01, 0.0), (0.40, 0.07, 0.08), DARK), 0.012, 2))
    parts.append(bevel(box("tie", (0.0, 0.10, -0.035), (0.30, 0.06, 0.03), DARK), 0.008, 1))
    return parts


def load_guard():
    """Carriage plates the forks hang from, in the carriage frame."""
    parts = []
    z = -0.072
    parts.append(bevel(box("plate", (0.0, 0.06, z), (0.80, 0.10, 0.035), DARK), 0.01, 2))
    parts.append(bevel(box("plate", (0.0, 0.30, z), (0.80, 0.08, 0.035), DARK), 0.01, 2))
    for s in (-1.0, 1.0):
        parts.append(bevel(box("end", (s * 0.385, 0.18, z), (0.04, 0.32, 0.035), DARK), 0.008, 1))
        parts.append(bevel(box("bracket", (s * 0.12, 0.21, -0.045), (0.04, 0.32, 0.03), DARK), 0.008, 1))
        parts.append(bevel(box("anchor", (s * CHAIN_X, 0.30, -0.05), (0.05, 0.06, 0.04), DARK), 0.008, 1))
        parts.append(cylinder("roller", (s * 0.155, 0.30, -0.04), 0.022, 0.03, "x", 12, STEEL))
    return parts


def fork():
    """Dark fork in the tine frame with an orange tip, shank up the carriage face."""
    heel = TINE[2] * 0.5
    top = TINE[1] * 0.5
    shank = heel - 0.08
    outline = fillet([(-heel, top, 0.0), (shank, top, 0.035), (shank, 0.42, 0.012), (shank + 0.07, 0.42, 0.012),
        (shank + 0.07, -top, 0.045), (-heel + 0.36, -top, 0.1), (-heel, top - 0.017, 0.0)], closed=True)
    blade = bevel(prism("fork", outline, -TINE[0] * 0.5, TINE[0] * 0.5, DARK), 0.008, 2, 30.0)
    # Tip cap over the first 14 cm, following the blade's taper.
    tip = 0.14
    under = (top - 0.017) + (-top - (top - 0.017)) * tip / 0.36
    cap = [(-heel - 0.001, top + 0.001), (-heel + tip, top + 0.001), (-heel + tip, under - 0.001),
        (-heel - 0.001, top - 0.018)]
    tip_cap = bevel(prism("tip", cap, -TINE[0] * 0.5 - 0.001, TINE[0] * 0.5 + 0.001, ORANGE), 0.004, 1, 30.0)
    return [blade, tip_cap]


# ---------------------------------------------------------------- export

def main():
    body = join("Body", shell() + side_trim() + rear_details() + cab()
        + seat(Vector((0.0, 0.03, -0.07)), 0.86, 0.72))
    guard_obj = join("Guard", guard())
    outer = join("MastOuter", mast_outer())
    inner = join("MastInner", mast_inner())
    grille = join("LoadGuard", load_guard())
    fork_obj = join("Fork", fork())
    # Even lug counts with no phase keep each tire exactly 2 * radius across.
    tire_front = join("TireFront", tire(FRONT_R, FRONT_W, 16, YELLOW, phase=0.0))
    tire_rear = join("TireRear", tire(REAR_R, REAR_W, 16, YELLOW, phase=0.0, both_faces=True))

    # Bake context: the truck posed at rest, with the floor under it.
    floor = box("floor", (0.0, GROUND - 0.01, 0.0), (6.0, 0.02, 6.0))
    rest = Matrix.Translation(MAST)
    staged = [place(outer, rest), place(inner, rest), place(grille, Matrix.Translation(CARRIAGE))]
    for x in (-TINE_SPACING, TINE_SPACING):
        staged.append(place(fork_obj, Matrix.Translation(CARRIAGE + Vector((x, 0.0, -TINE[2] * 0.5)))))
    for right in (False, True):
        at = FRONT_HUB.copy()
        at.x = -at.x if right else at.x
        staged.append(place(tire_front, hub_matrix(at, right)))
    staged.append(place(tire_rear, hub_matrix(REAR_HUB)))
    bake_ao([body, guard_obj], staged + [floor], 0.18)
    bake_ao([outer, inner, grille, fork_obj], [], 0.10)
    bake_ao([tire_front], [], 0.06, floor=0.35)
    bake_ao([tire_rear], [], 0.05, floor=0.35)
    for obj in staged + [floor]:
        bpy.data.objects.remove(obj)

    export(OUT)


main()
