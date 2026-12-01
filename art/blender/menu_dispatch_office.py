"""Dispatch office background: a quiet office corner with a big window over Juniper
Freight's yard in the late afternoon.

Run headless from the repo root:
    ${BLENDER:-blender} -b --factory-startup -P art/blender/menu_dispatch_office.py -- [out.jpg] [samples] [scale%]

Writes art/menu/dispatch-office.jpg (1600 x 900) by default. Built in world metres with
the camera at the origin: x right, y forward, z up, office floor at z = 0. The blue wall
on the left stays plain for the Dispatch panel and job board that sit over it.
"""

import math
import os
import random
import sys
import time

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import set_kit as kit  # noqa: E402

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = ARGS[0] if len(ARGS) > 0 else os.path.join(ROOT, "art", "menu", "dispatch-office.jpg")
SAMPLES = int(ARGS[1]) if len(ARGS) > 1 else 256
SCALE = int(ARGS[2]) if len(ARGS) > 2 else 100

# Camera: eye height, heading (radians from +y towards +x) and vertical field of view,
# fitted to the old painted background's corner and window lines.
EYE = 1.5
HEADING = math.radians(37.0)
FOV = 26.0
# Lens shift down, to show more of the floor and less ceiling.
SHIFT = -0.03

# Room: blue wall face, window wall face and its thickness, ceiling joist bottoms.
WALL_Y = 8.0
WINDOW_X = 5.5
WALL_T = 0.3
CEILING = 3.25
# Window opening along the wall (y) and its sill and head heights, mullions and transoms.
OPENING = (0.3, 7.55)
SILL, HEAD = 0.85, 2.95
TRANSOMS = (1.5, 2.25)
PANES = 6
# Counter: front face x, back x, ends along y, top height.
COUNTER = (2.75, 3.6, -1.5, 3.9, 0.95)
# The yard sits a little below the office floor.
YARD_Z = -0.5
# Office sun through the window: elevation (degrees), the horizontal direction it stands
# in and its strength. The yard has its own sun and sky light.
SUN_UP, SUN_AT, SUN_POWER = 33.0, (1.0, -0.08), 18.0
YARD_UP, YARD_AT, YARD_POWER, YARD_SKY = 25.0, (-0.95, 0.3), 14.0, 0.7
# Sky behind the yard: strength, horizon and zenith colours, cloud size and cover.
SKY_POWER, SKY_LOW, SKY_HIGH = 1.5, "5AA6FF", "0A46F0"
CLOUD_SCALE, CLOUD_COVER = 2.0, (0.51, 0.6)
# Brightness the glow starts from, above the sunlit yard so the view stays crisp.
GLOW_FROM = 2.5
# Warehouse front corners (nearest, farthest) on the yard floor.
SHED = (Vector((42.0, 22.0)), Vector((68.0, 62.0)))


class Mats:
    def __init__(self):
        self.floor = kit.concrete("office_floor", "9A918A", "6C655F", (0.12, 0.4), 0.8, 0.35)
        self.blue = kit.wall_paint("blue_wall", "23304E", 0.8, 0.12)
        self.plaster = kit.wall_paint("plaster", "C2B6A2", 0.72, 0.1, "6E6455")
        self.sill = kit.paint("sill", "C6BBA8", 0.45, coat=0.15)
        self.skirting = kit.paint("skirting", "8C8882", 0.5)
        self.column = kit.paint("column_steel", "3A4458", 0.42, 0.35)
        self.brace = kit.paint("brace_steel", "252C3B", 0.6, 0.2)
        self.frame = kit.paint("window_frame", "3A414B", 0.4, 0.5)
        self.glass = kit.thin_glass(reflect=0.2)
        self.deck = kit.corrugated("ceiling_deck", "D6CCBC", 0.6, 0.18, "X", 0.1)
        self.navy = kit.paint("cabinet_navy", "1B2542", 0.55, 0.1, 0.05)
        self.plinth = kit.paint("plinth", "15171B", 0.6)
        self.top = kit.concrete("counter_top", "ABA294", "6E675D", (0.18, 0.42), 3.0, 0.3)
        self.pull = kit.paint("pull_steel", "B9BDC2", 0.28, 1.0)
        self.brushed = kit.paint("brushed_steel", "CDD0D4", 0.2, 1.0)
        self.plastic = kit.paint("black_plastic", "1A1B1E", 0.42)
        self.rubber = kit.paint("black_rubber", "151618", 0.75)
        self.screen = kit.paint("radio_screen", "0E1418", 0.1)
        self.led = kit.emissive("charge_led", "35FF6A", 25.0)
        self.siding = kit.corrugated("shed_siding", "DCDCD6", 0.5, 0.2, "X", 0.15)
        self.fascia = kit.paint("shed_fascia", "203259", 0.45, 0.3)
        self.shelter = kit.paint("dock_shelter", "1F3463", 0.6)
        self.roll = kit.corrugated("dock_door", "E4E4E0", 0.45, 0.09, "Z", 0.2)
        self.trailer = kit.paint("trailer_white", "EEF1F6", 0.4, 0.0, 0.2)
        self.asphalt = kit.concrete("yard_asphalt", "8E8C88", "6A6966", (0.5, 0.8), 0.25)
        self.apron = kit.concrete("dock_apron", "A7A399", "86827A", (0.45, 0.75), 0.4)
        self.verge = kit.foliage("verge", "8D9A55", "56643A")


# ---------------------------------------------------------------- office


def office(pal, m):
    kit.box("Floor", (0.0, 2.0, -0.05), (12.0, 12.6, 0.1), m.floor)
    # Saw-cut joints in the slab.
    joint = kit.paint("floor_joint", "2E2C2A", 0.8)
    for y in (5.2,):
        kit.box("Joint", (0.0, y, 0.0006), (12.0, 0.008, 0.001), joint)
    for x in (0.6, 3.8):
        kit.box("Joint", (x, 2.0, 0.0006), (0.008, 12.6, 0.001), joint)

    # Blue wall with a grey kick strip.
    kit.box("BlueWall", (-0.25, WALL_Y + 0.125, 1.8), (11.5, 0.25, 3.6), m.blue)
    kit.box("Skirting", (-0.25, WALL_Y - 0.006, 0.05), (11.5, 0.012, 0.1), m.skirting)

    # Window wall: below the sill, above the head and the piers either side of the opening.
    wx = WINDOW_X + WALL_T * 0.5
    kit.box("WindowWall", (wx, 2.0, (YARD_Z + SILL) * 0.5), (WALL_T, 12.5, SILL - YARD_Z), m.plaster)
    kit.box("WindowWall", (wx, 2.0, (HEAD + 3.6) * 0.5), (WALL_T, 12.5, 3.6 - HEAD), m.plaster)
    kit.box("WindowPier", (wx, (OPENING[1] + WALL_Y + 0.25) * 0.5, (SILL + HEAD) * 0.5),
        (WALL_T, WALL_Y + 0.25 - OPENING[1], HEAD - SILL), m.plaster)
    kit.box("WindowPier", (wx, (OPENING[0] - 4.25) * 0.5, (SILL + HEAD) * 0.5), (WALL_T, OPENING[0] + 4.25, HEAD - SILL),
        m.plaster)
    kit.box("Skirting", (WINDOW_X - 0.006, 2.0, 0.05), (0.012, 12.5, 0.1), m.skirting)
    # Deep sill standing proud of the wall.
    kit.box("Sill", (WINDOW_X + 0.04, (OPENING[0] + OPENING[1]) * 0.5, SILL - 0.02),
        (0.42, OPENING[1] - OPENING[0] + 0.3, 0.05), m.sill, None, 0.008)

    # Steel window frame in the middle of the wall, with one pane of glass.
    fx, depth = WINDOW_X + 0.14, 0.12
    y0, y1 = OPENING
    parts = []
    for z, h in ((SILL + 0.045, 0.09), (HEAD - 0.045, 0.09)) + tuple((t, 0.07) for t in TRANSOMS):
        parts.append(kit.box("Frame", (fx, (y0 + y1) * 0.5, z), (depth, y1 - y0, h), m.frame, None, 0.006))
    for k in range(PANES + 1):
        y = y0 + 0.045 + (y1 - y0 - 0.09) * k / PANES
        parts.append(kit.box("Frame", (fx, y, (SILL + HEAD) * 0.5), (depth, 0.09, HEAD - SILL), m.frame, None, 0.006))
    kit.join("WindowFrame", parts)
    glass = kit.box("Glass", (fx + 0.01, (y0 + y1) * 0.5, (SILL + HEAD) * 0.5), (0.002, y1 - y0, HEAD - SILL), m.glass)
    glass.visible_shadow = False
    glass.visible_diffuse = False

    # Ceiling: deck on joists running away from the camera, a beam along the blue wall.
    kit.box("Deck", (0.0, 2.0, CEILING + 0.3), (12.0, 12.6, 0.1), m.deck)
    for k in range(9):
        x = -4.6 + k * 1.2
        kit.box("Joist", (x, 2.0, CEILING + 0.12), (0.09, 12.6, 0.24), pal.steel)
    kit.box("Beam", (-0.25, WALL_Y - 0.14, CEILING - 0.1), (11.5, 0.28, 0.32), m.column, None, 0.006)

    # Steel column on the blue wall: an H section with a yellow guard and a knee brace.
    cx, cy = 2.3, WALL_Y - 0.14
    col = [kit.box("Column", (cx, cy - 0.12, CEILING * 0.5), (0.26, 0.02, CEILING), m.column),
        kit.box("Column", (cx, cy + 0.12, CEILING * 0.5), (0.26, 0.02, CEILING), m.column),
        kit.box("Column", (cx, cy, CEILING * 0.5), (0.014, 0.24, CEILING), m.column),
        kit.box("Column", (cx + 0.32, cy - 0.12, CEILING - 0.3), (0.18, 0.016, 0.24), m.column)]
    low, high = Vector((cx + 0.1, cy - 0.05, CEILING - 0.62)), Vector((cx + 0.55, cy - 0.05, CEILING - 0.24))
    brace = kit.box("Brace", (0, 0, 0), ((high - low).length, 0.06, 0.07), m.brace)
    brace.location = (low + high) * 0.5
    brace.rotation_euler = (0.0, -math.atan2(high.z - low.z, high.x - low.x), 0.0)
    col.append(brace)
    for z in (CEILING - 0.38, CEILING - 0.22):
        for dx in (0.26, 0.38):
            col.append(kit.cylinder("Bolt", (cx + dx, cy - 0.128, z), (cx + dx, cy - 0.15, z), 0.014, pal.galvanised, None, 8))
    guard_mat = kit.paint("column_guard", "C8920E", 0.45, 0.1, 0.15)
    col.append(kit.box("Guard", (cx, cy - 0.06, 0.48), (0.44, 0.42, 0.9), guard_mat, None, 0.015))
    col.append(kit.box("GuardBase", (cx, cy - 0.06, 0.01), (0.52, 0.5, 0.02), pal.black, None, 0.004))
    for side in (-1, 1):
        col.append(kit.cylinder("Anchor", (cx + side * 0.2, cy - 0.27, 0.02), (cx + side * 0.2, cy - 0.27, 0.035),
            0.018, pal.galvanised, None, 8))

    # Two conduits under the beam that turn down at the corner into a junction box.
    for k, z in enumerate((CEILING - 0.33, CEILING - 0.42)):
        x_end = WINDOW_X - 0.06 - k * 0.07
        kit.polyline_pipe("Conduit", [(-6.0, WALL_Y - 0.04 - k * 0.05, z), (x_end, WALL_Y - 0.04 - k * 0.05, z),
            (x_end, WALL_Y - 0.04 - k * 0.05, 2.15)], 0.016, pal.galvanised)
        for x in (-4.0, -2.6, -1.2, 0.2, 1.6, 3.0, 4.4):
            kit.box("Clip", (x, WALL_Y - 0.03 - k * 0.05, z), (0.025, 0.04, 0.045), pal.galvanised)
    kit.box("JunctionBox", (WINDOW_X - 0.09, WALL_Y - 0.08, 2.05), (0.16, 0.12, 0.22), pal.galvanised, None, 0.006)


def counter(pal, m):
    front, back, y0, y1, top = COUNTER
    parts = [kit.box("Carcass", ((front + 0.05 + back) * 0.5, (y0 + y1) * 0.5, 0.5), (back - front - 0.05, y1 - y0, 0.8),
        m.navy)]
    kit.box("Plinth", ((front + 0.1 + back) * 0.5, (y0 + y1) * 0.5, 0.05), (back - front - 0.1, y1 - y0, 0.1), m.plinth)
    kit.box("CounterTop", ((front + back) * 0.5 - 0.01, (y0 + y1) * 0.5 + 0.015, top - 0.025),
        (back - front + 0.06, y1 - y0 + 0.05, 0.05), m.top, None, 0.008)
    # Fronts: a drawer over a door per bay, with steel pulls on the drawers.
    bay = 0.6
    fronts, pulls = [], []
    y = y1
    while y - bay > y0 - 0.01:
        mid = y - bay * 0.5
        fronts.append(kit.box("Drawer", (front + 0.04, mid, 0.79), (0.02, bay - 0.008, 0.18), m.navy, None, 0.004))
        fronts.append(kit.box("Door", (front + 0.04, mid, 0.405), (0.02, bay - 0.008, 0.57), m.navy, None, 0.004))
        pulls.append(kit.box("Pull", (front + 0.027, mid, 0.8), (0.012, 0.2, 0.05), m.pull, None, 0.004))
        pulls.append(kit.box("PullCup", (front + 0.024, mid, 0.8), (0.012, 0.17, 0.028), pal.black))
        y -= bay
    kit.join("Fronts", fronts)
    kit.join("Pulls", pulls)
    kit.join("Counter", parts)


def jug(m, at):
    """Pump-top vacuum jug with its handle to the camera's right."""
    at = Vector(at)
    right = Vector((math.cos(HEADING), -math.sin(HEADING), 0.0))
    parts = [kit.cylinder("JugBase", at, at + Vector((0, 0, 0.025)), 0.088, m.plastic, None, 32),
        kit.cylinder("JugBody", at + Vector((0, 0, 0.025)), at + Vector((0, 0, 0.27)), 0.085, m.brushed, None, 40,
            radius_b=0.08),
        kit.cylinder("JugShoulder", at + Vector((0, 0, 0.27)), at + Vector((0, 0, 0.3)), 0.08, m.plastic, None, 32,
            radius_b=0.072),
        kit.sphere("JugCap", at + Vector((0, 0, 0.3)), 0.07, m.plastic, None, 3, (1.0, 1.0, 0.55)),
        kit.box("JugPump", at + Vector((0, 0, 0.345)) - right * 0.01, (0.05, 0.05, 0.03), m.plastic, None, 0.01),
        kit.cylinder("JugSpout", at + Vector((0, 0, 0.28)) - right * 0.06, at + Vector((0, 0, 0.27)) - right * 0.115,
            0.016, m.plastic, None, 12, radius_b=0.012)]
    loop = [at + right * 0.07 + Vector((0, 0, 0.28)), at + right * 0.14 + Vector((0, 0, 0.27)),
        at + right * 0.15 + Vector((0, 0, 0.15)), at + right * 0.08 + Vector((0, 0, 0.09))]
    parts += kit.polyline_pipe("JugHandle", loop, 0.014, m.plastic)
    kit.join("Jug", parts)


def radio(pal, m, at):
    """Handheld radio standing in its desk charger, facing the camera."""
    at = Vector(at)
    turn = -HEADING
    right = Vector((math.cos(HEADING), -math.sin(HEADING), 0.0))
    back = Vector((math.sin(HEADING), math.cos(HEADING), 0.0))
    base = [kit.box("Charger", at + Vector((0, 0, 0.025)), (0.13, 0.11, 0.05), m.plastic, None, 0.012, turn),
        kit.box("ChargerLip", at - back * 0.045 + Vector((0, 0, 0.055)), (0.1, 0.02, 0.02), m.plastic, None, 0.006, turn),
        kit.box("ChargerLed", at - back * 0.056 + right * 0.045 + Vector((0, 0, 0.03)), (0.012, 0.004, 0.006), m.led,
            None, 0.0, turn)]
    kit.join("Charger", base)
    body = at + Vector((0, 0, 0.13))
    parts = [kit.box("Radio", body, (0.07, 0.045, 0.16), m.plastic, None, 0.01, turn),
        kit.box("RadioScreen", body - back * 0.0235 + Vector((0, 0, 0.045)), (0.045, 0.002, 0.03), m.screen, None, 0.0,
            turn)]
    for k in range(5):
        parts.append(kit.box("Grille", body - back * 0.0235 + Vector((0, 0, -0.005 - k * 0.012)), (0.045, 0.002, 0.004),
            m.rubber, None, 0.0, turn))
    top = body + Vector((0, 0, 0.08))
    parts.append(kit.cylinder("Antenna", top + right * 0.02, top + right * 0.02 + Vector((0, 0, 0.15)), 0.009, m.rubber,
        None, 10, radius_b=0.006))
    parts.append(kit.cylinder("Knob", top - right * 0.015, top - right * 0.015 + Vector((0, 0, 0.022)), 0.011, m.rubber,
        None, 12))
    parts.append(kit.box("Ptt", body - right * 0.037 + Vector((0, 0, 0.02)), (0.006, 0.025, 0.05), m.rubber, None, 0.002,
        turn))
    kit.join("Radio", parts)


# ---------------------------------------------------------------- yard


def yard(pal, m):
    """The view out of the window. Returns the yard objects, lit on their own."""
    before = set(bpy.data.objects)
    rng = random.Random(11)
    kit.box("Yard", (150.0, 120.0, YARD_Z - 0.05), (300.0, 400.0, 0.1), m.asphalt)
    near, far = SHED
    along = (far - near).normalized()
    out = Vector((-along.y, along.x))
    heading = math.atan2(along.y, along.x)
    length = (far - near).length + 4.0
    mid = (near + far) * 0.5 + along * 2.0

    def flat(v, z):
        return Vector((v.x, v.y, YARD_Z + z))

    # Warehouse: white ribbed walls, a navy fascia and dock doors in blue shelters.
    height, depth = 8.5, 40.0
    body = mid - out * (depth * 0.5)
    kit.box("Shed", flat(body, height * 0.5), (length, depth, height), m.siding, None, 0.0, heading)
    kit.box("ShedFascia", flat(mid + out * 0.05, height - 0.3), (length + 0.4, 0.3, 0.6), m.fascia, None, 0.0, heading)
    kit.box("ShedRoof", flat(body, height + 0.05), (length + 0.4, depth + 0.4, 0.1), m.fascia, None, 0.0, heading)
    kit.box("Apron", flat(mid + out * 6.0, 0.02), (length, 12.0, 0.04), m.apron, None, 0.0, heading)
    doors = []
    k = 0
    while 4.0 + k * 4.6 < length - 3.0:
        centre = near + along * (2.0 + k * 4.6) + out * 0.02
        doors.append(kit.box("Shelter", flat(centre + out * 0.25, 2.8), (3.3, 0.5, 3.4), m.shelter, None, 0.03, heading))
        doors.append(kit.box("DockDoor", flat(centre + out * 0.51, 2.6), (2.6, 0.04, 2.8), m.roll, None, 0.0, heading))
        doors.append(kit.box("Bumper", flat(centre + out * 0.56, 1.1), (2.4, 0.12, 0.12), pal.black, None, 0.0, heading))
        doors.append(kit.box("Lamp", flat(centre + out * 0.15, 5.3), (0.5, 0.3, 0.2), pal.steel, None, 0.02, heading))
        for side in (-1, 1):
            kit.bollard("DockBollard", flat(centre + along * side * 1.75 + out * 0.8, 0.0), pal, None, 1.2, 0.12)
        k += 1
    kit.join("DockDoors", doors)
    # Two trailers parked in front of the dock, noses away from the camera, spread out so
    # neither hides the other from the window. The far one is turned to show its side.
    for s, off, turn in ((0.0, 7.0, 0.0), (24.0, 8.0, 0.25)):
        rear = near + along * s + out * off
        kit.trailer("Trailer", flat(rear, 0.0), heading + turn, pal, m.trailer, door_mat=m.trailer)
    # Bay lines on the asphalt.
    for k in range(9):
        p = near + along * (-1.5 + k * 4.6) + out * 2.0
        q = p + out * 14.0
        a, b = flat(p, 0.002), flat(q, 0.002)
        kit.box("BayLine", (a + b) * 0.5, (0.12, (b - a).length, 0.004), pal.yellow_line, None, 0.0, heading)
    lane_a, lane_b = Vector((18.0, 34.0)), Vector((30.0, 90.0))
    lane = lane_b - lane_a
    kit.box("LaneLine", flat((lane_a + lane_b) * 0.5, 0.002), (0.15, lane.length, 0.004), pal.yellow_line, None, 0.0,
        math.atan2(lane.y, lane.x) - math.pi * 0.5)

    # Light poles, a container stack and the fence with trees beyond.
    for at in (Vector((52.0, 60.0)), Vector((24.0, 68.0))):
        kit.light_pole("LightPole", flat(at, 0.0), pal, None, 10.0, 2, heading)
    for z, colour in ((0.0, "9A6956"), (2.6, "4E6A86")):
        mat = kit.corrugated("container_%d" % int(z), colour, 0.55, 0.12, "Y", 0.3)
        kit.box("Container", flat(Vector((34.0, 82.0)), z + 1.3), (12.2, 2.45, 2.6), mat, None, 0.02, heading + 0.25)
    fence_a, fence_b = Vector((20.0, 118.0)), Vector((100.0, 66.0))
    kit.fence("Fence", flat(fence_a, 0.0), flat(fence_b, 0.0), pal, None, 2.4)
    run = fence_b - fence_a
    kit.box("Verge", flat(fence_a + run * 0.5 + Vector((-run.y, run.x)).normalized() * 152.0, -0.02),
        (run.length * 3.0, 300.0, 0.06), m.verge, None, 0.0, math.atan2(run.y, run.x))
    leaves = kit.leaves("yard_leaves", "5E9233", "2F4A1C", "A6C850", 0.35)
    bark = kit.paint("bark", "4A3A2A", 0.8)
    for _ in range(46):
        t = rng.uniform(-0.25, 1.15)
        back = rng.uniform(4.0, 16.0)
        at = fence_a + run * t + Vector((-run.y, run.x)).normalized() * back
        kit.tree("Tree", flat(at, 0.0), leaves, bark, None, rng.uniform(10.0, 15.0), rng.uniform(8.5, 12.0),
            rng.randrange(999), 160, 10, 1.1)
    return [obj for obj in bpy.data.objects if obj not in before]


# ---------------------------------------------------------------- lights


def sun_rotation(towards):
    """kit.sun's rotation for a sun standing in the horizontal direction `towards`."""
    return math.atan2(-towards[0], towards[1])


def lights(yard_objects, inside):
    # Low warm sun through the window from beyond its far end, lighting the office only.
    sun = kit.sun("Sun", math.radians(SUN_UP), sun_rotation(SUN_AT), SUN_POWER, "FFA850", 1.2)
    kit.light_only(sun, inside)
    kit.sky_world(math.radians(30.0), 0.0, SKY_POWER, "9AA3AE", 0.55, SKY_LOW, SKY_HIGH, clouds=1.0, cloud_shade="C3CAD6",
        cloud_scale=CLOUD_SCALE, cloud_cover=CLOUD_COVER, cloud_fade=(0.03, 0.12), cloud_flat=0.35, cloud_gain=1.3,
        cloud_detail=3.0)
    # The yard has its own low sun from the camera's left, so the dock face and the trailer
    # sides are lit, their ends and the trees half in shade, and a soft blue sky over it.
    yard_sun = kit.sun("YardSun", math.radians(YARD_UP), sun_rotation(YARD_AT), YARD_POWER, "FFF2E2", 1.0)
    kit.light_only(yard_sun, yard_objects)
    sky = kit.sun("YardSky", math.radians(80.0), 0.0, YARD_SKY, "9CBCEC", 160.0)
    kit.light_only(sky, yard_objects, "YardSky_receivers")
    # Soft fill from behind the camera and daylight from the window into the room.
    fill = kit.area_light("Fill", (-1.5, -3.0, 2.4), (3.0, 6.0, 1.2), 5.0, 280.0, "E4E8F0")
    kit.light_only(fill, inside, "Fill_receivers")
    # Sunlight bouncing off the floor patches onto the ceiling and walls.
    bounce = kit.area_light("Bounce", (2.5, 5.5, 0.3), (2.5, 5.5, 3.0), 3.0, 120.0, "FFC890")
    kit.light_only(bounce, inside, "Bounce_receivers")
    glow = kit.area_light("WindowSky", (WINDOW_X + 0.05, (OPENING[0] + OPENING[1]) * 0.5, (SILL + HEAD) * 0.5),
        (0.0, (OPENING[0] + OPENING[1]) * 0.5, 0.9), 2.0, 260.0, "C9DBF2")
    glow.data.shape = "RECTANGLE"
    glow.data.size = OPENING[1] - OPENING[0]
    glow.data.size_y = HEAD - SILL
    glow.visible_camera = False
    glow.visible_glossy = False
    kit.light_only(glow, inside, "WindowSky_receivers")


def main():
    start = time.time()
    kit.reset()
    pal = kit.Palette()
    m = Mats()
    office(pal, m)
    counter(pal, m)
    jug(m, (3.15, 2.3, COUNTER[4]))
    radio(pal, m, (3.5, 2.2, COUNTER[4]))
    inside = list(bpy.data.objects)
    lights(yard(pal, m), inside)
    target = Vector((math.sin(HEADING), math.cos(HEADING), 0.0)) * 10.0 + Vector((0, 0, EYE))
    camera = kit.camera("Camera", (0.0, 0.0, EYE), target, FOV)
    camera.data.shift_y = SHIFT
    kit.render_settings(1600 * SCALE // 100, 900 * SCALE // 100, SAMPLES, threads=16, exposure=0.8, look="AgX - Punchy")
    kit.grade(kit.distance_haze(kit.glow(0.45, GLOW_FROM, 9), "C9D6E6", 60.0, 600.0, 0.35, 0.12))
    os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
    if OUT.endswith(".blend"):
        bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(OUT))
        return
    kit.render(os.path.abspath(OUT))
    print("rendered %s at %d samples in %.0f s" % (OUT, SAMPLES, time.time() - start))


main()
