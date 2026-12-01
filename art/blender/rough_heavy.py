"""Heavy rough-terrain counterbalance for ForkLeft.

Run headless from the repo root:
    blender -b --factory-startup -P art/blender/rough_heavy.py -- [output.glb]

Same frame and finish as diesel.py: Godot truck metres (x right, y up, z back, ground at
y = GROUND in the playing pose), one mesh per part, ambient occlusion baked into COLOR_0.
Parts are Body, Guard, TireFront and TireRear. The tires are in the hub frame (local Y on
the axle, out on the left wheel; the game turns the right ones over). The game hangs the
LPG Counterbalance's mast on this truck, so the mast only goes in the AO bake.
rough_nimble.py builds the nimble truck with the helpers here.
"""

import math
import os
import sys
from types import SimpleNamespace

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *  # noqa: E402,F401,F403
import compact  # noqa: E402
import counterbalance as lpg  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

GRAPHITE = lpg.GRAPHITE
LAMP_RED = lpg.RED
HAZARD = material("hazard_yellow", "F2B915", 0.4)
GREEN = material("rough_green", "5C7A2E", 0.36)

across = lpg.across
plan = lpg.plan
intersect = lpg.intersect


def spec(ground, front, rear, mast_z, cab, lift=0.20):
    """Truck layout. `front` and `rear` are (hub x, hub z, radius, width); `lift` is the
    hub travel the arches leave room for, suspension and axle roll together."""
    fx, fz, fr, fw = front
    rx, rz, rr, rw = rear
    return SimpleNamespace(ground=ground, fx=fx, fz=fz, fr=fr, fw=fw, fy=ground + fr, rx=rx, rz=rz, rr=rr, rw=rw,
        ry=ground + rr, mast=Vector((0.0, ground + 0.005, mast_z)), cab=Vector(cab), lift=lift,
        floor=0.27 + cab[1] - 0.03)


T = spec(-0.60, (0.80, -1.08, 0.49, 0.31), (0.77, 1.08, 0.39, 0.265), -1.43, (0.0, 0.16, -0.06))

# Green body: mid body half width, bonnet half width, underside, step band top, bonnet
# front, top and back. The graphite hood under the seat sits at HOOD.
SIDE = 0.70
CW_SIDE = 0.745
BOTTOM = -0.30
STEP = 0.08
CW_FRONT, CW_TOP, REAR = 0.60, 0.98, 1.49
HOOD = 0.49
ROOF = 1.62
GUARD_X = 0.66
POST_Z = 0.70
# Front mudguard inner outline round the front hub, (z, y, fillet) off the hub centre. The
# flat top leaves 0.04 m over the tire at full travel.
FENDER = [(-0.60, 0.12, 0.0), (-0.50, 0.73, 0.18), (0.42, 0.73, 0.18), (0.62, 0.04, 0.0)]
FENDER_T = 0.035
FENDER_TOP = T.fy + 0.73 + FENDER_T
FRONT_FOOT = -0.98
STACK = Vector((0.50, CW_TOP, 0.94))
INTAKE = Vector((-0.50, CW_TOP, 0.94))


# ---------------------------------------------------------------- shared helpers


def tube(w, h, r=None):
    return rounded_rect(w, h, min(w, h) * 0.42 if r is None else r, 2)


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


def densify_path(points, steps=4):
    out = [points[0]]
    for a, b in zip(points, points[1:]):
        for k in range(1, steps + 1):
            out.append(a.lerp(b, k / steps))
    return out


def offset_path(points, d, centre):
    """Moves each (z, y) point of an open path d along its normal, away from `centre`."""
    out = []
    n = len(points)
    for i, (z, y) in enumerate(points):
        a, b = points[max(i - 1, 0)], points[min(i + 1, n - 1)]
        tz, ty = b[0] - a[0], b[1] - a[1]
        length = math.hypot(tz, ty)
        nz, ny = -ty / length, tz / length
        if (z - centre[0]) * nz + (y - centre[1]) * ny < 0.0:
            nz, ny = -nz, -ny
        out.append((z + nz * d, y + ny * d))
    return out


def fender_outline(t, corners, grow=0.0):
    """Mudguard inner outline in truck (z, y), grown outward by `grow`."""
    pts = fillet([(t.fz + z, t.fy + y, r) for z, y, r in corners], step=math.pi / 20)
    return offset_path(pts, grow, (t.fz, t.fy + 0.25)) if grow else pts


def arch_cutters(t, corners, front=True, rear=True, front_x=0.03):
    """Front cutters follow the mudguard outline; the steered rear tire sweeps a barrel round
    its upright, lifted by suspension travel and axle roll."""
    cutters = []
    for s in (-1.0, 1.0):
        if rear:
            hub = Vector((s * t.rx, t.ry + t.lift + 0.06, t.rz))
            reach = math.hypot(t.rr, t.rw * 0.5) + 0.03
            cutters.append(solid_lathe("rear_arch", [(0.0, -0.60), (reach, -0.60), (reach, 0.0), (reach * 0.87, reach * 0.5),
                (reach * 0.5, reach * 0.87), (0.0, reach)], 40, None, hub))
        if front:
            arch = fender_outline(t, corners, 0.012)
            outline = [(arch[0][0], t.ground - 0.4)] + arch + [(arch[-1][0], t.ground - 0.4)]
            inner = t.fx - t.fw * 0.5 - front_x
            x0, x1 = (inner, t.fx + 0.6) if s > 0 else (-t.fx - 0.6, -inner)
            cutters.append(prism("front_arch", outline, x0, x1))
    return cutters


def fender(t, corners, width, mat, lip=0.022, flap=True, x=None):
    """Mudguard swept along its outline, a rolled outer lip and a rubber flap at the back."""
    parts = []
    mid = fender_outline(t, corners, FENDER_T * 0.5)
    x = t.fx if x is None else x
    for s in (-1.0, 1.0):
        path = [Vector((s * x, y, z)) for z, y in mid]
        parts.append(sweep("mudguard", path, rounded_rect(width, FENDER_T, 0.012, 1), mat))
        for side in (1.0, -1.0):
            edge = [p + Vector((s * side * width * 0.5, 0.0, 0.0)) for p in path]
            parts.append(sweep("mudguard_edge", edge, round_section(lip if side > 0 else lip * 0.6, 8), mat))
        if flap:
            end = path[-1]
            hang = box("flap", (0.0, -0.07, 0.0), (width - 0.06, 0.16, 0.012), RUBBER)
            hang.data.transform(Matrix.Translation(end + Vector((0, 0.0, 0.008))) @ Matrix.Rotation(-0.08, 4, "X"))
            parts.append(bevel(hang, 0.004, 1))
    return parts


def inner_walls(t, corners, x_in, x_out, bottom):
    """Inner fender walls from `bottom` up under each mudguard."""
    arch = [p for p in fender_outline(t, corners, 0.012) if p[1] > bottom + 0.02]
    wall = arch + [(arch[-1][0], bottom), (arch[0][0], bottom)]
    return [prism("wall", wall, s * x_in, s * x_out) for s in (-1.0, 1.0)]


def rear_flares(t, x, width, mat, span=(-60.0, 50.0)):
    """Flares over the steered rear tires, clear of their swept barrel."""
    parts = []
    reach = math.hypot(t.rr, t.rw * 0.5) + 0.03
    lift = 0.12
    r = reach + t.lift + 0.06 - lift + 0.045
    for s in (-1.0, 1.0):
        path = [Vector((s * x, t.ry + lift + r * math.cos(a), t.rz + r * math.sin(a)))
            for a in (math.radians(span[0] + (span[1] - span[0]) * k / 18) for k in range(19))]
        parts.append(sweep("flare", path, rounded_rect(width, 0.03, 0.012, 1), mat))
        edge = [p + Vector((s * width * 0.5, 0.0, 0.0)) for p in path]
        parts.append(sweep("flare_edge", edge, round_section(0.018, 6), mat))
    return parts


def hazard_panel(z, y0, y1, lo, hi):
    """Black and yellow diagonal stripes either side of the tow pin."""
    parts = []
    width, slant = 0.05, (y1 - y0) * 0.8
    for s in (-1.0, 1.0):
        parts.append(bevel(box("hazard_back", (s * (lo + hi) * 0.5, (y0 + y1) * 0.5, z - 0.004), (hi - lo, y1 - y0, 0.012),
            RUBBER), 0.004, 1))
        x = lo - slant
        while x < hi:
            pts = clip_x([(x, y0), (x + width, y0), (x + width + slant, y1), (x + slant, y1)], lo + 0.006, hi - 0.006)
            if pts:
                stripe = across("stripe", [(s * px, py) for px, py in pts], z + 0.002, z + 0.006)
                stripe.data.materials.append(HAZARD)
                parts.append(stripe)
            x += width * 2.0
    return parts


def cab(t, frame_top, cowl_x=0.29, floor_size=(0.92, 0.50), floor_z=-0.57):
    """Dash pod, mast frame and tilt brackets, ribbed floor, steering wheel, levers and the
    LPG's seat, all moved with the cab offset. The frame and brackets follow the mast."""
    parts = []
    move = Matrix.Translation(t.cab)
    cowl = fillet([(-0.80, 0.18, 0.0), (-0.715, 0.50, 0.06), (-0.68, 0.60, 0.05), (-0.49, 0.60, 0.05),
        (-0.455, 0.48, 0.04), (-0.475, 0.18, 0.0)], closed=True)
    pod = prism("cowl", cowl, -cowl_x, cowl_x)
    pod_front = fillet([(-cowl_x, 0.15, 0.0), (-cowl_x, 0.60, 0.07), (cowl_x, 0.60, 0.07), (cowl_x, 0.15, 0.0)],
        closed=True)
    intersect(pod, [across("across", pod_front, -0.95, -0.3)])
    pod.data.transform(move)
    pod = remesh_solid("Cowl", [pod], 0.007, 6, GRAPHITE, None)
    decimate_smooth(pod, 800)
    parts.append(pod)
    m = t.mast
    frame = prism("frame", [(m.z + 0.24, m.y + 0.195), (m.z + 0.34, frame_top), (m.z + 0.44, frame_top),
        (m.z + 0.44, m.y + 0.195)], -0.30, 0.30, DARK)
    parts.append(bevel(frame, 0.012, 2))
    for s in (-1.0, 1.0):
        parts.append(bevel(box("tilt_bracket", (s * 0.40, m.y + 0.325, m.z + 0.37), (0.10, 0.11, 0.09), DARK), 0.01, 1))
        parts.append(cylinder("tilt_pin", (s * 0.40, m.y + 0.325, m.z + 0.35), 0.022, 0.12, "x", 10, STEEL))
    fy = t.floor
    parts.append(bevel(box("floor", (0.0, fy + 0.008, floor_z), (floor_size[0], 0.016, floor_size[1])), 0.005, 1))
    parts[-1].data.materials.append(DARK)
    for k in range(8):
        parts.append(box("rib", (0.0, fy + 0.019, floor_z - 0.21 + k * 0.057), (floor_size[0] * 0.68, 0.008, 0.022),
            RUBBER))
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
    # The LPG's seat, moved with the cab like the operator.
    for part in compact.seat():
        if part.name.startswith("arm"):
            bpy.data.objects.remove(part)
            continue
        part.data.transform(Matrix.Translation(t.cab + Vector((0.0, -0.005, 0.06))))
        parts.append(part)
    return parts


def steps(x, y, z, length, low=None, hanger_x=None):
    """Rubber step on the body band at height y, and a hung steel step at `low` below it."""
    parts = []
    for s in (-1.0, 1.0):
        parts.append(bevel(box("step", (s * x, y + 0.01, z), (0.08, 0.022, length), RUBBER), 0.006, 1))
        for k in range(4):
            parts.append(box("tread", (s * x, y + 0.024, z - length * 0.38 + k * length * 0.253), (0.065, 0.007, 0.018),
                STEEL))
        if low is None:
            continue
        lx, ly = low
        parts.append(bevel(box("low_step", (s * lx, ly, z), (0.13, 0.025, length), STEEL), 0.006, 1))
        for k in range(4):
            parts.append(box("low_tread", (s * lx, ly + 0.015, z - length * 0.36 + k * length * 0.24),
                (0.11, 0.008, 0.016), DARK))
        hx = hanger_x if hanger_x is not None else lx - 0.025
        for dz in (-length * 0.42, length * 0.42):
            parts.append(bevel(box("step_hanger", (s * hx, (ly + y) * 0.5, z + dz), (0.05, y - ly, 0.03), DARK), 0.006, 1))
    return parts


def roof_lamps(roof, front_z, back_z, x, beacon_x):
    parts = []
    for s in (-1.0, 1.0):
        for z, face in ((front_z, -1.0), (back_z, 1.0)):
            parts.append(bevel(box("lamp", (s * x, roof + 0.05, z), (0.11, 0.09, 0.07), DARK), 0.015, 2))
            parts.append(bevel(box("lamp_lens", (s * x, roof + 0.05, z + face * 0.037), (0.082, 0.064, 0.01), GLASS),
                0.003, 1))
    parts.append(cylinder("beacon_base", (beacon_x, roof + 0.05, back_z), 0.066, 0.04, "y", 20, DARK))
    parts.append(lathe("beacon", [(0.0, 0.0), (0.058, 0.0), (0.058, 0.055), (0.048, 0.095), (0.0, 0.105)], 20, AMBER,
        Vector((beacon_x, roof + 0.07, back_z))))
    return parts


def mirror(post, x, y):
    """Mirror on an arm off the left front post. `post(y)` gives the post z at height y."""
    z = post(y)
    parts = [sweep("mirror_arm", [Vector((x, y, z)), Vector((x - 0.07, y + 0.01, z)), Vector((x - 0.10, y + 0.04, z))],
        tube(0.024, 0.024), DARK)]
    turn = Matrix.Translation((x - 0.125, y + 0.09, z)) @ Matrix.Rotation(0.3, 4, "Y")
    head = bevel(box("mirror", (0, 0, 0), (0.12, 0.16, 0.032), DARK), 0.014, 2)
    head.data.transform(turn)
    glass = box("mirror_glass", (0.0, 0.0, 0.017), (0.10, 0.14, 0.004), STEEL)
    glass.data.transform(turn)
    return parts + [head, glass]


def grab(post, x, y0, y1):
    """Grab handle on the inside of the left front post."""
    handle = [Vector((x, y0, post(y0))), Vector((x + 0.054, y0 + 0.03, post(y0) - 0.005)),
        Vector((x + 0.054, y1 - 0.03, post(y1) - 0.005)), Vector((x, y1, post(y1)))]
    return [sweep("grab", densify_path(handle), round_section(0.016, 10), HAZARD)]


# ---------------------------------------------------------------- pneumatic tires (hub frame, axle +Y facing out)


def pneumatic_tire(radius, width, lugs, depth, rim_mat, hub_mat=DARK, spokes=8):
    """Air tire on a dished steel rim: round shouldered carcass and deep angled lugs that
    cross the centre, staggered side to side, with a big hub, nut ring and cap."""
    half = width * 0.5
    rim_r = radius * 0.56
    base = radius - depth
    wall = base - rim_r
    parts = []
    carcass = [(rim_r, -half * 0.80), (rim_r + wall * 0.35, -half), (rim_r + wall * 0.75, -half * 0.97),
        (base - 0.012, -half * 0.86), (base, -half * 0.68), (base, half * 0.68), (base - 0.012, half * 0.86),
        (rim_r + wall * 0.75, half * 0.97), (rim_r + wall * 0.35, half), (rim_r, half * 0.80)]
    parts.append(lathe("carcass", carcass, 44, RUBBER))

    def floor_at(y):
        a = abs(y)
        for (r0, y0), (r1, y1) in zip(carcass[5:9], carcass[6:10]):
            if y0 <= a <= y1:
                return r0 + (r1 - r0) * (a - y0) / (y1 - y0)
        return base

    pitch = math.tau / lugs
    bar = 0.046 / radius
    stations = [-0.20, 0.22, 0.58, 0.76, 0.88, 0.96]
    for row in (-1.0, 1.0):
        for k in range(lugs):
            a0 = pitch * (k + (0.5 if row > 0 else 0.0))
            verts = []
            for u in stations:
                y = row * u * half
                a = a0 + 0.62 * pitch * max(0.0, u)
                inner = floor_at(y) - 0.006
                outer = radius if u <= 0.68 else floor_at(y) + depth * (1.0 - (u - 0.68) / 0.28 * 0.35)
                w = bar * (1.0 + 0.3 * max(0.0, u))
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
    face = half * 0.80
    disc = [(rim_r + 0.012, face + 0.004), (rim_r - 0.004, face + 0.008), (rim_r - 0.014, face - 0.012),
        (rim_r * 0.82, face - 0.034), (rim_r * 0.60, face - 0.040)]
    parts.append(lathe("rim", disc, 36, rim_mat))
    parts.append(lathe("rim_back", [(rim_r * 0.58, -face + 0.044), (rim_r + 0.004, -face + 0.004)], 24, rim_mat))
    ring = [Vector(((rim_r - 0.006) * math.cos(a), face + 0.006, (rim_r - 0.006) * math.sin(a)))
        for a in (math.tau * k / 32 for k in range(32))]
    parts.append(sweep("lock_ring", ring, round_section(0.007, 4), STEEL, side=Vector((0, 1, 0)), caps=False, closed=True))
    for k in range(spokes):
        a = math.tau * (k + 0.5) / spokes
        parts.append(cylinder("hole", (math.cos(a) * rim_r * 0.72, face - 0.03, math.sin(a) * rim_r * 0.72),
            rim_r * 0.08, 0.008, "y", 8, RUBBER))
    # Big planetary hub standing proud of the disc.
    parts.append(cylinder("hub", (0.0, face - 0.03, 0.0), rim_r * 0.60, 0.03, "y", 32, rim_mat))
    parts.append(cylinder("hub_boss", (0.0, face - 0.005, 0.0), rim_r * 0.42, 0.06, "y", 28, hub_mat))
    parts.append(cylinder("hub_cap", (0.0, face + 0.03, 0.0), rim_r * 0.24, 0.03, "y", 20, hub_mat))
    parts.append(cylinder("hub_plug", (0.0, face + 0.046, 0.0), rim_r * 0.07, 0.008, "y", 10, STEEL))
    for k in range(10):
        a = math.tau * k / 10
        parts.append(cylinder("nut", (math.cos(a) * rim_r * 0.50, face - 0.008, math.sin(a) * rim_r * 0.50),
            rim_r * 0.04, 0.024, "y", 6, STEEL))
    for k in range(6):
        a = math.tau * (k + 0.5) / 6
        parts.append(cylinder("hub_bolt", (math.cos(a) * rim_r * 0.33, face + 0.026, math.sin(a) * rim_r * 0.33),
            rim_r * 0.03, 0.012, "y", 6, STEEL))
    return parts


def finish(t, out, paint, shells, others, guard_parts, tire_front, tire_rear):
    """Bakes AO with the truck posed at rest (LPG mast, tires, floor) and exports the four parts."""
    guard_obj = join("Guard", guard_parts)
    outer = join("MastOuter", lpg.mast_outer())
    inner = join("MastInner", lpg.mast_inner())
    carriage_obj = join("Carriage", lpg.carriage())
    fork_obj = join("Fork", compact.fork())
    floor = box("floor", (0.0, t.ground - 0.01, 0.0), (7.0, 0.02, 7.0))
    rest = Matrix.Translation(t.mast)
    carriage_at = t.mast + Vector((0.0, 0.05, 0.0))
    staged = [place(outer, rest), place(inner, rest), place(carriage_obj, Matrix.Translation(carriage_at))]
    for x in (-lpg.TINE_SPACING, lpg.TINE_SPACING):
        staged.append(place(fork_obj, Matrix.Translation(carriage_at + Vector((x, 0.0, -lpg.TINE[2] * 0.5)))))
    for hub, tire_obj in ((Vector((t.fx, t.fy, t.fz)), tire_front), (Vector((t.rx, t.ry, t.rz)), tire_rear)):
        for right in (False, True):
            at = hub.copy()
            at.x = at.x if right else -at.x
            staged.append(place(tire_obj, hub_matrix(at, right)))
    for obj in (outer, inner, carriage_obj, fork_obj):
        bpy.data.objects.remove(obj)
    # The paint shell takes no AO from the small parts on it, so their edges leave no dark
    # smudges across its large triangles.
    bake_ao([paint], shells + [guard_obj] + staged + [floor], 0.26)
    bake_ao(others + [guard_obj], [paint] + staged + [floor], 0.22)
    join("Body", [paint] + others)
    bake_ao([tire_front], [], 0.09, floor=0.35)
    bake_ao([tire_rear], [], 0.08, floor=0.35)
    for obj in staged + [floor]:
        bpy.data.objects.remove(obj)
    for obj in list(SCENE.objects):
        if obj.name not in ("Body", "Guard", "TireFront", "TireRear"):
            print("dropping stray", obj.name)
            bpy.data.objects.remove(obj)
    export(out)


# ---------------------------------------------------------------- green bodywork


def green_body():
    # Mid body: tall step band behind the drive tire, a straight diagonal up under the hood.
    side = fillet([(-0.42, BOTTOM, 0.0), (-0.42, STEP, 0.02), (-0.14, STEP, 0.06), (0.22, 0.42, 0.06),
        (CW_FRONT + 0.05, 0.42, 0.0), (CW_FRONT + 0.05, BOTTOM, 0.0)], closed=True)
    mid = prism("mid", side, -SIDE, SIDE)
    front_view = fillet([(-SIDE, BOTTOM - 0.01, 0.03), (-SIDE, 0.46, 0.03), (SIDE, 0.46, 0.03), (SIDE, BOTTOM - 0.01, 0.03)],
        closed=True)
    intersect(mid, [across("across", front_view, -0.6, 0.8)])
    # Engine bonnet and counterweight: tall and square, the top sloping down at the back.
    cw_side = fillet([(CW_FRONT, BOTTOM, 0.0), (CW_FRONT, CW_TOP, 0.035), (1.24, CW_TOP, 0.10), (REAR, 0.80, 0.05),
        (REAR, -0.06, 0.03), (1.34, -0.06, 0.0), (1.34, BOTTOM, 0.0)], closed=True)
    cw = prism("bonnet", cw_side, -CW_SIDE, CW_SIDE)
    chamfer = 0.035
    cw_front = fillet([(-CW_SIDE, BOTTOM - 0.01, 0.03), (-CW_SIDE, CW_TOP - chamfer * 1.6, 0.015),
        (-CW_SIDE + chamfer, CW_TOP, 0.02), (CW_SIDE - chamfer, CW_TOP, 0.02), (CW_SIDE, CW_TOP - chamfer * 1.6, 0.015),
        (CW_SIDE, BOTTOM - 0.01, 0.03)], closed=True)
    cw_plan = fillet([(-CW_SIDE, 0.40, 0.0), (-CW_SIDE, REAR, 0.14), (CW_SIDE, REAR, 0.14), (CW_SIDE, 0.40, 0.0)],
        closed=True)
    intersect(cw, [across("across", cw_front, 0.4, 1.7), plan("plan", cw_plan, -0.5, 1.2)])

    def shape(p):
        # Shallow recessed belt line round the bonnet at y 0.50.
        if p.z > CW_FRONT + 0.03 and abs(p.x) > CW_SIDE - 0.02:
            dent = math.exp(-((p.y - 0.50) / 0.012) ** 2)
            p.x -= math.copysign(0.008 * dent, p.x)
        return p
    body = remesh_solid("Green", [mid, cw], 0.009, 8, GREEN, None, arch_cutters(T, FENDER), shape=shape)
    decimate_smooth(body, 6000)
    return body


def bumper():
    """Heavy dark bumper across the bonnet bottom, behind the rear tires."""
    outline = fillet([(-CW_SIDE - 0.012, 1.28, 0.0), (-CW_SIDE - 0.012, REAR + 0.03, 0.14),
        (CW_SIDE + 0.012, REAR + 0.03, 0.14), (CW_SIDE + 0.012, 1.28, 0.0)], closed=True)
    solid = plan("bumper", outline, BOTTOM - 0.03, -0.04)
    front_view = fillet([(-0.80, BOTTOM - 0.03, 0.05), (-0.80, -0.04, 0.0), (0.80, -0.04, 0.0), (0.80, BOTTOM - 0.03, 0.05)],
        closed=True)
    intersect(solid, [across("across", front_view, 1.2, 1.6)])
    part = remesh_solid("Bumper", [solid], 0.008, 8, DARK, None, arch_cutters(T, FENDER, front=False))
    decimate_smooth(part, 1000)
    return part


def upper():
    """Graphite hood under the seat, the riser above the step band, the floor bed between the
    drive tires and the inner fender walls."""
    pieces = []
    hood_side = fillet([(-0.24, 0.0, 0.0), (-0.19, HOOD, 0.08), (CW_FRONT + 0.03, HOOD, 0.0), (CW_FRONT + 0.03, 0.0, 0.0)],
        closed=True)
    hood = prism("hood", hood_side, -0.68, 0.68)
    hood_front = fillet([(-0.68, -0.01, 0.0), (-0.68, HOOD, 0.06), (0.68, HOOD, 0.06), (0.68, -0.01, 0.0)], closed=True)
    intersect(hood, [across("across", hood_front, -0.4, 0.8)])
    pieces.append(hood)
    pieces.append(prism("riser", [(-0.43, -0.10), (-0.43, T.floor), (-0.16, T.floor), (-0.16, -0.10)], -0.60, 0.60))
    pieces.append(prism("bed", [(T.mast.z + 0.43, BOTTOM + 0.06), (T.mast.z + 0.43, T.floor), (-0.40, T.floor),
        (-0.40, BOTTOM + 0.06)], -0.58, 0.58))
    pieces += inner_walls(T, FENDER, 0.575, 0.61, 0.10)
    part = remesh_solid("Graphite", pieces, 0.008, 10, GRAPHITE, None, arch_cutters(T, FENDER))
    decimate_smooth(part, 3200)
    return part


def deck():
    """Graphite deck plate over the bonnet with the engine outlet, wrapping the top edges."""
    side = fillet([(CW_FRONT - 0.012, CW_TOP - 0.05, 0.0), (CW_FRONT - 0.012, CW_TOP + 0.03, 0.02),
        (1.20, CW_TOP + 0.03, 0.08), (1.30, CW_TOP - 0.03, 0.0), (1.30, CW_TOP - 0.10, 0.0), (CW_FRONT + 0.10, CW_TOP - 0.10, 0.0)],
        closed=True)
    solid = prism("deck", side, -CW_SIDE - 0.01, CW_SIDE + 0.01)
    front_view = fillet([(-CW_SIDE - 0.01, CW_TOP - 0.12, 0.0), (-CW_SIDE - 0.01, CW_TOP - 0.05, 0.02),
        (-CW_SIDE + 0.03, CW_TOP + 0.03, 0.02), (CW_SIDE - 0.03, CW_TOP + 0.03, 0.02), (CW_SIDE + 0.01, CW_TOP - 0.05, 0.02),
        (CW_SIDE + 0.01, CW_TOP - 0.12, 0.0)], closed=True)
    intersect(solid, [across("across", front_view, 0.4, 1.5)])
    part = remesh_solid("Deck", [solid], 0.007, 6, GRAPHITE, None)
    decimate_smooth(part, 1200)
    return part


def details():
    parts = []
    # Radiator grille in the bonnet back between the lamp pods.
    parts.append(bevel(box("grille", (0.0, 0.46, REAR - 0.004), (0.66, 0.40, 0.024), DARK), 0.02, 3))
    for k in range(10):
        parts.append(bevel(box("louvre", (0.0, 0.30 + k * 0.034, REAR + 0.007), (0.60, 0.014, 0.014), GRAPHITE), 0.003, 1))
    # Engine outlet on the deck.
    parts.append(bevel(box("deck_grille", (0.0, CW_TOP + 0.026, 1.0), (0.70, 0.016, 0.30), DARK), 0.012, 2))
    for k in range(11):
        parts.append(bevel(box("deck_louvre", (-0.30 + k * 0.06, CW_TOP + 0.036, 1.0), (0.022, 0.012, 0.27), GRAPHITE),
            0.003, 1))
    # Tow jaw in the bumper.
    parts.append(bevel(box("tow_jaw", (0.0, BOTTOM + 0.07, REAR + 0.045), (0.22, 0.16, 0.06), DARK), 0.012, 2))
    parts.append(cylinder("tow_pin", (0.0, BOTTOM + 0.07, REAR + 0.06), 0.03, 0.22, "y", 12, STEEL))
    parts += hazard_panel(REAR + 0.032, BOTTOM - 0.02, -0.06, 0.14, 0.62)
    for s in (-1.0, 1.0):
        # Square lamp pods in the bonnet back corners: amber over red, with a reversing lamp.
        x = s * 0.515
        parts.append(bevel(box("lamp_bezel", (x, 0.58, REAR - 0.012), (0.15, 0.30, 0.03), DARK), 0.014, 2))
        parts.append(bevel(box("lamp_amber", (x, 0.675, REAR + 0.003), (0.115, 0.07, 0.012), AMBER), 0.005, 1))
        parts.append(bevel(box("lamp_red", (x, 0.575, REAR + 0.003), (0.115, 0.11, 0.012), LAMP_RED), 0.005, 1))
        parts.append(bevel(box("lamp_reverse", (x, 0.475, REAR + 0.003), (0.115, 0.06, 0.012), GLASS), 0.005, 1))
        # Louvred engine panel on each bonnet side.
        x = s * (CW_SIDE + 0.002)
        parts.append(bevel(box("side_grille", (x, 0.75, 1.02), (0.016, 0.26, 0.48), DARK), 0.01, 2))
        for k in range(6):
            parts.append(bevel(box("side_louvre", (x + s * 0.008, 0.645 + k * 0.042, 1.02), (0.012, 0.016, 0.44), GRAPHITE),
                0.003, 1))
        # Side marker on the bonnet front corner, and a lifting eye on the bumper.
        parts.append(bevel(box("side_marker", (s * (CW_SIDE + 0.006), 0.80, CW_FRONT + 0.10), (0.014, 0.05, 0.09), AMBER),
            0.004, 1))
        parts.append(cylinder("lift_eye", (s * 0.46, BOTTOM + 0.02, REAR + 0.05), 0.045, 0.03, "x", 14, DARK))
        # Grab rail up the bonnet front beside the seat.
        y0, y1 = 0.56, 0.90
        rail = [Vector((s * 0.66, y0, CW_FRONT - 0.005)), Vector((s * 0.66, y0 + 0.02, CW_FRONT - 0.06)),
            Vector((s * 0.66, y1 - 0.02, CW_FRONT - 0.06)), Vector((s * 0.66, y1, CW_FRONT - 0.005))]
        parts.append(sweep("rail", densify_path(rail), round_section(0.015, 10), HAZARD))
        # Head lamps in square housings on the front mudguards.
        z = T.fz - 0.36
        parts.append(bevel(box("head_housing", (s * T.fx, FENDER_TOP + 0.06, z), (0.20, 0.12, 0.12), DARK), 0.015, 2))
        parts.append(bevel(box("head_lens", (s * T.fx, FENDER_TOP + 0.06, z - 0.062), (0.16, 0.085, 0.01), GLASS), 0.003, 1))
        parts.append(bevel(box("indicator", (s * (T.fx + 0.13), FENDER_TOP + 0.05, z - 0.03), (0.05, 0.05, 0.05), AMBER),
            0.006, 1))
    # Fuel filler on the left, hydraulic oil filler on the right of the mid body.
    parts.append(cylinder("fuel_ring", (-(SIDE + 0.002), 0.18, 0.40), 0.06, 0.02, "x", 20, DARK))
    parts.append(cylinder("fuel_cap", (-(SIDE + 0.014), 0.18, 0.40), 0.042, 0.022, "x", 16, STEEL))
    parts.append(bevel(box("oil_cap", (SIDE + 0.008, 0.18, 0.40), (0.02, 0.09, 0.09), DARK), 0.008, 1))
    # Dark sill under the mid body.
    for s in (-1.0, 1.0):
        parts.append(bevel(box("sill", (s * (SIDE - 0.01), BOTTOM + 0.02, 0.10), (0.05, 0.06, 0.95), DARK), 0.01, 1))
    return parts


def exhaust():
    """Square-shrouded exhaust stack on the right behind the guard post, cyclone pre-cleaner
    on the left."""
    parts = []
    s = STACK
    parts.append(bevel(box("muffler", (s.x, CW_TOP + 0.09, s.z), (0.18, 0.12, 0.18), DARK), 0.02, 2))
    top = ROOF + 0.18
    path = [Vector((s.x, CW_TOP + 0.12, s.z)), Vector((s.x, top - 0.08, s.z))]
    path += [Vector((s.x, top - 0.08 + 0.06 * math.sin(a), s.z + 0.06 - 0.06 * math.cos(a)))
        for a in (math.radians(15.0 * k) for k in range(1, 5))]
    parts.append(sweep("stack", path, round_section(0.042, 14), STEEL))
    parts.append(bevel(box("shield", (s.x, 1.30, s.z), (0.12, 0.44, 0.12), DARK), 0.02, 2))
    for y in (1.12, 1.24, 1.36, 1.48):
        parts.append(bevel(box("shield_slot", (s.x, y, s.z + 0.061), (0.08, 0.02, 0.004), GRAPHITE), 0.002, 1))
    for y in (1.16, 1.46):
        parts.append(sweep("stack_clamp", [Vector((s.x + 0.05, y, s.z - 0.03)), Vector((GUARD_X - 0.01, y, POST_Z + 0.05))],
            tube(0.022, 0.03), DARK, side=Vector((0, 1, 0))))
    i = INTAKE
    parts.append(sweep("intake", [Vector((i.x, CW_TOP + 0.02, i.z)), Vector((i.x, 1.20, i.z))], round_section(0.036, 12),
        DARK))
    parts.append(cylinder("cleaner_collar", (i.x, 1.22, i.z), 0.048, 0.04, "y", 16, DARK))
    parts.append(solid_lathe("cleaner", [(0.0, 1.24), (0.08, 1.24), (0.08, 1.35), (0.07, 1.375), (0.0, 1.385)], 20,
        GRAPHITE, Vector((i.x, 0, i.z))))
    parts.append(cylinder("cleaner_bowl", (i.x, 1.225, i.z), 0.066, 0.035, "y", 16, DARK))
    parts.append(sweep("intake_clamp", [Vector((i.x - 0.03, 1.10, i.z - 0.02)), Vector((-GUARD_X + 0.01, 1.10, POST_Z + 0.05))],
        tube(0.022, 0.03), DARK, side=Vector((0, 1, 0))))
    return parts


# ---------------------------------------------------------------- open high guard


def guard():
    """Square-section high guard: raked front posts off the mudguards, straight rear posts
    on the bonnet and a slatted roof."""
    parts = []
    roof_front = -0.70
    post = lambda y: FRONT_FOOT + (y - FENDER_TOP) / (ROOF - FENDER_TOP) * (-0.80 - FRONT_FOOT)
    for s in (-1.0, 1.0):
        x = s * GUARD_X
        frame = densify(fillet([(FRONT_FOOT, FENDER_TOP - 0.01, 0.0), (-0.80, ROOF, 0.14), (POST_Z, ROOF, 0.10),
            (POST_Z, CW_TOP + 0.02, 0.0)], step=math.pi / 16), 0.10)
        path = [Vector((x, y, z)) for z, y in frame]
        lengths = [0.0]
        for a, b in zip(path, path[1:]):
            lengths.append(lengths[-1] + (b - a).length)
        total = lengths[-1]

        def section(i, lengths=lengths, total=total):
            # The rear post deepens towards its foot.
            down = max(0.0, 1.0 - (total - lengths[i]) / 0.55)
            return tube(0.08, 0.09 + 0.07 * down ** 1.2, 0.014)
        parts.append(sweep("frame", path, section, GRAPHITE))
        parts.append(bevel(box("front_foot", (x, FENDER_TOP + 0.01, FRONT_FOOT), (0.12, 0.03, 0.17), GRAPHITE), 0.01, 2))
        parts.append(bevel(box("rear_foot", (x, CW_TOP + 0.04, POST_Z), (0.13, 0.03, 0.24), GRAPHITE), 0.01, 2))
        for k in range(3):
            parts.append(cylinder("foot_bolt", (x + s * 0.035, FENDER_TOP + 0.028, FRONT_FOOT - 0.05 + k * 0.05), 0.012, 0.012,
                "y", 6, STEEL))
    for z in (roof_front, -0.05, POST_Z):
        path = [Vector((x, ROOF + 0.002, z)) for x in (-GUARD_X, -0.2, 0.2, GUARD_X)]
        parts.append(sweep("cross", path, tube(0.08, 0.07, 0.014), GRAPHITE, side=Vector((0, 0, 1))))
    # Roof slats along the truck, open enough to see the operator from behind and above.
    for k in range(7):
        x = -0.45 + k * 0.15
        parts.append(bevel(box("slat", (x, ROOF + 0.012, (POST_Z + roof_front) * 0.5), (0.05, 0.022, POST_Z - roof_front),
            GRAPHITE), 0.005, 1))
    parts += roof_lamps(ROOF, roof_front - 0.015, POST_Z + 0.02, 0.36, -0.20)
    parts += mirror(post, -GUARD_X - 0.04, 1.20)
    parts += grab(post, -GUARD_X + 0.04, 0.82, 1.22)
    return parts


def main():
    body_green = green_body()
    shells = [bumper(), upper(), deck()]
    others = (shells + fender(T, FENDER, 0.38, GREEN) + rear_flares(T, 0.82, 0.16, GRAPHITE)
        + cab(T, T.floor - 0.12, 0.30, (1.10, 0.56), -0.62)
        + steps(SIDE - 0.04, STEP, -0.29, 0.24, (CW_SIDE - 0.01, BOTTOM + 0.05), SIDE - 0.05)
        + details() + exhaust())
    tire_front = join("TireFront", pneumatic_tire(T.fr, T.fw, 18, 0.05, GREEN))
    tire_rear = join("TireRear", pneumatic_tire(T.rr, T.rw, 16, 0.042, GREEN))
    finish(T, ARGS[0] if ARGS else os.path.join(ROOT, "art", "models", "rough_heavy.glb"), body_green, shells, others,
        guard(), tire_front, tire_rear)


if __name__ == "__main__":
    main()
