"""Main menu background: the Compact parked in a loading bay at sunset.

Run headless from the repo root:
    ${BLENDER:-blender} -b --factory-startup -P art/blender/menu_loading_bay.py -- [out.jpg] [samples] [scale%]

BLENDER can point at a Blender build with OpenImageDenoise; without it the render runs
undenoised, so give it more samples.

Writes art/menu/loading-bay.jpg (1600 x 900) by default. The truck is the game's own
art/models/compact.glb, posed as the game has it at rest. The set is built in a room
frame: x right and y away from the camera, z up, floor at z = 0. The right 40 % stays
plain dark wall for the menu buttons.
"""

import math
import os
import random
import sys
import time

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import set_kit as kit  # noqa: E402

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = ARGS[0] if len(ARGS) > 0 else os.path.join(ROOT, "art", "menu", "loading-bay.jpg")
SAMPLES = int(ARGS[1]) if len(ARGS) > 1 else 256
SCALE = int(ARGS[2]) if len(ARGS) > 2 else 100
MODEL = os.path.join(ROOT, "art", "models", "compact.glb")

# Godot truck metres: ground at y = -0.437 (see compact.py).
GROUND = 0.437
# Rest pose frames of each part, as compact.py stages them for its AO bake.
MAST = Vector((0.0, -0.40, -1.00))
CARRIAGE = MAST + Vector((0.0, 0.05, 0.0))
CARRIER = Vector((0.0, 0.13, 0.005))
TINE_SPACING, TINE_LENGTH = 0.31, 1.04
FRONT_HUB = Vector((-0.53, -0.437 + 0.33, -0.61))
REAR_HUB = Vector((-0.53, -0.437 + 0.21, 0.61))
# Lift chains: x and z in the mast frame (compact_truck.gd CHAIN), sheave top and anchor
# heights from mast.gd at the lowest fork height.
CHAIN = (0.20, 0.005, 1.60, 1.25)

# The room frame in Godot truck coordinates: its origin on the floor under ROOM_FROM, its +y
# looking towards ROOM_AT. The truck sits at about room (-1.1, 6.1) facing the camera's left.
ROOM_FROM = Vector((-4.406, 0.827, -4.416))
ROOM_AT = Vector((-2.136, 0.564, -1.134))

# Camera in room coordinates (from, at), vertical fov and lens shift: low and close in front
# of the truck's left side, so it fills the left third with the fork tips at the bottom left.
CAM_FROM = Vector((-0.7, 0.2, 1.0))
CAM_AT = Vector((0.9, 10.0, 0.75))
CAM_FOV = 37.0
CAM_SHIFT = (-0.05, 0.0)
# Dock door in the back wall (room x of its sides, height and the wall's y), right of the
# truck's rear as the camera sees it.
DOOR = (0.6, 3.6, 3.6, 18.0)
# Sun slits in the back wall left of the door (room x) and their bottom and top.
SLITS = (-1.4, -2.1, -2.8)
SLIT_Z = (0.4, 3.0)
# The sun's glow in the sky through the door: room bearing and elevation (degrees),
# strength and halo size (degrees).
SUN_GLOW = (11.5, 5.2, 1.2, 10.0)
# Sun: elevation and room bearing (degrees), strength and the share of it in glossy
# reflections. It stands a little right of its glow in the door, so its streak runs past
# the truck and leaves the floor under the menu dark.
SUN = (5.0, 14.5, 50.0, 0.3)
# Rack light in room coordinates (from, at) and its power.
RACK_LIGHT = ((1.0, 3.0, 4.6), (-4.5, 11.0, 0.8), 300.0)

TO_BLENDER = Matrix.Rotation(math.radians(90.0), 4, "X")


def godot(v):
    """Godot truck point to Blender world, floor at z = 0."""
    return (TO_BLENDER @ Vector(v)) + Vector((0, 0, GROUND))


def hub_matrix(hub, right=False):
    turn = Matrix(((0, -1, 0, 0), (1, 0, 0, 0), (0, 0, 1, 0), (0, 0, 0, 1)))
    if right:
        turn = turn @ Matrix.Rotation(math.pi, 4, "X")
    return Matrix.Translation(hub) @ turn


# ---------------------------------------------------------------- truck


def truck():
    bpy.ops.import_scene.gltf(filepath=MODEL)
    parts = {obj.name: obj for obj in bpy.context.selected_objects}
    holder = kit.empty("Truck", (0, 0, GROUND))
    rest = {"Body": [Matrix()], "Guard": [Matrix()], "MastOuter": [Matrix.Translation(MAST)],
        "MastInner": [Matrix.Translation(MAST)], "LoadGuard": [Matrix.Translation(CARRIAGE)],
        "Carrier": [Matrix.Translation(CARRIAGE + CARRIER)],
        "Fork": [Matrix.Translation(CARRIAGE + Vector((x, 0.0, -TINE_LENGTH * 0.5))) for x in (-TINE_SPACING, TINE_SPACING)],
        "TireFront": [hub_matrix(Vector((s * -FRONT_HUB.x, FRONT_HUB.y, FRONT_HUB.z)), s > 0) for s in (-1, 1)],
        "TireRear": [hub_matrix(Vector((s * -REAR_HUB.x, REAR_HUB.y, REAR_HUB.z)), s > 0) for s in (-1, 1)]}
    for label, frames in rest.items():
        source = parts[label]
        for k, frame in enumerate(frames):
            obj = source if k == 0 else source.copy()
            if k > 0:
                bpy.context.scene.collection.objects.link(obj)
            obj.parent = holder
            obj.matrix_parent_inverse = Matrix()
            obj.matrix_basis = TO_BLENDER @ frame @ TO_BLENDER.inverted()
    retune_truck_materials({slot.material for obj in parts.values() for slot in obj.material_slots})
    chains(holder)
    return holder


def retune_truck_materials(materials):
    """The glb carries baked AO in its vertex colours for the game; Cycles shades its own,
    so drop the colour attribute from the base colour and keep the paint as is."""
    for mat in materials:
        if mat is None or not mat.use_nodes:
            continue
        nodes = mat.node_tree.nodes
        bsdf = nodes.get("Principled BSDF")
        if bsdf is None:
            continue
        socket = bsdf.inputs["Base Color"]
        for link in list(socket.links):
            source = link.from_node
            if source.type == "MIX" or source.type == "MIX_RGB" or source.type == "VERTEX_COLOR" \
                    or source.type == "ATTRIBUTE":
                colour = None
                for inp in source.inputs:
                    if inp.type == "RGBA" and not inp.is_linked:
                        colour = inp.default_value[:]
                mat.node_tree.links.remove(link)
                if colour is not None:
                    socket.default_value = colour


def chains(holder):
    """Lift chains as mast.gd draws them: alternating wide and narrow links."""
    dark = kit.paint("chain_plate", "5A5E66", 0.45, 0.6)
    steel = kit.paint("chain_pin", "8A8F94", 0.35, 0.8)
    x, z, top, length = CHAIN
    count = 26
    for side in (-1.0, 1.0):
        links = []
        for i in range(count):
            y = top - (i + 0.5) / count * length
            wide = i % 2 == 0
            size = (0.036 if wide else 0.026, 0.9 / count * length, 0.012 if wide else 0.02)
            centre = godot(MAST + Vector((side * x, y, z))) - Vector((0, 0, GROUND))
            links.append(kit.box("chain", centre, (size[0], size[2], size[1]), dark if wide else steel, holder))
        kit.join("Chain", links)


# ---------------------------------------------------------------- set


def room_frame():
    """Empty at the camera's floor spot, turned so its +y looks where the camera looks."""
    cam = godot(ROOM_FROM)
    at = godot(ROOM_AT)
    yaw = math.atan2(-(at.x - cam.x), at.y - cam.y)
    return kit.empty("Room", (cam.x, cam.y, 0.0), yaw), yaw


def build_set(room, pal):
    rng = random.Random(7)
    # Satin floor: a soft sealer coat over fairly rough concrete, so reflections blur.
    floor_mat = kit.concrete("floor_concrete", "86888A", "55585C", (0.45, 0.65), 1.0, 0.35)
    floor_mat.node_tree.nodes["Principled BSDF"].inputs["Coat Roughness"].default_value = 0.16
    kit.box("Floor", (0, 30, -0.05), (80, 80, 0.1), floor_mat, room)

    # Back wall with the dock door opening.
    back_y = DOOR[3]
    door = DOOR[:3]
    wall_grey = kit.corrugated("wall_grey", "6A6C70", 0.55, 0.14, "X", 0.4)
    # Left of the door the wall has tall slits; the sun through them streaks the floor.
    edges = [-15.5] + [x for slit in sorted(SLITS) for x in (slit - 0.11, slit + 0.11)] + [door[0]]
    for x0, x1 in zip(edges[0::2], edges[1::2]):
        kit.box("BackWall", ((x0 + x1) * 0.5, back_y + 0.1, 3.5), (x1 - x0, 0.2, 7.0), wall_grey, room)
    for slit in SLITS:
        kit.box("BackWall", (slit, back_y + 0.1, SLIT_Z[0] * 0.5), (0.22, 0.2, SLIT_Z[0]), wall_grey, room)
        kit.box("BackWall", (slit, back_y + 0.1, (SLIT_Z[1] + 7.0) * 0.5), (0.22, 0.2, 7.0 - SLIT_Z[1]), wall_grey, room)
    kit.box("BackWallTop", ((door[0] + door[1]) * 0.5, back_y + 0.1, (door[2] + 7.0) * 0.5),
        (door[1] - door[0], 0.2, 7.0 - door[2]), wall_grey, room)
    # Side wall behind the racks, so the open sky doesn't light their backs.
    kit.box("LeftWall", (-8.5, 8.0, 3.5), (0.2, 22.0, 7.0), wall_grey, room)
    kit.box("BackWallRight", (door[1] + 3.0, back_y + 0.1, 3.5), (6.0, 0.2, 7.0), wall_grey, room)
    # Door jambs with the shutter's guide rails, the header with hazard stripes, the shutter's
    # bottom rail just showing under it and the drum it rolls up on, in its brackets.
    for x in door[:2]:
        kit.box("Jamb", (x + (0.08 if x == door[0] else -0.08), back_y - 0.05, door[2] * 0.5), (0.16, 0.3, door[2]),
            pal.steel, room, 0.01)
    kit.box("Header", ((door[0] + door[1]) * 0.5, back_y - 0.12, door[2] + 0.16), (door[1] - door[0] + 0.2, 0.2, 0.32),
        pal.hazard, room, 0.01)
    mid, width = (door[0] + door[1]) * 0.5, door[1] - door[0]
    for x in door[:2]:
        kit.box("GuideRail", (x + (0.21 if x == door[0] else -0.21), back_y + 0.02, (door[2] + 0.5) * 0.5),
            (0.1, 0.12, door[2] + 0.5), pal.galvanised, room, 0.008)
    roller = kit.corrugated("roller_door", "C9C6BE", 0.45, 0.09, "Z", 0.3)
    kit.box("ShutterSlats", (mid, back_y + 0.02, door[2] - 0.13), (width - 0.4, 0.04, 0.26), roller, room)
    kit.box("ShutterRail", (mid, back_y + 0.02, door[2] - 0.29), (width - 0.4, 0.07, 0.07), pal.steel, room, 0.01)
    drum_z, drum_y = door[2] + 0.72, back_y - 0.5
    coil = kit.corrugated("shutter_coil", "B8B6B0", 0.4, 0.03, "Z", 0.3)
    drum = [kit.cylinder("ShutterDrum", (door[0] - 0.05, drum_y, drum_z), (door[1] + 0.05, drum_y, drum_z), 0.36, coil,
        room, 48)]
    for x in (door[0] - 0.12, door[1] + 0.12):
        kit.box("DrumBracket", (x, back_y - 0.3, drum_z), (0.08, 0.6, 0.9), pal.steel, room, 0.01)
        drum.append(kit.cylinder("DrumEnd", (x - 0.03, drum_y, drum_z), (x + 0.03, drum_y, drum_z), 0.44,
            pal.safety_yellow, room, 40))
        kit.cylinder("DrumHub", (x - 0.1, drum_y, drum_z), (x + 0.1, drum_y, drum_z), 0.1, pal.black, room, 16)
    # A low light from in front picks out the drum's curve against the dark wall.
    drum_light = kit.area_light("DrumLight", (mid - 0.6, back_y - 3.0, door[2] - 0.6), (mid, drum_y, drum_z), 1.0, 45.0,
        "FFE2BC", room)
    kit.light_only(drum_light, drum)
    for x, y in ((door[0] - 0.3, back_y - 0.5), (door[0] - 0.9, back_y - 0.5), (door[1] - 0.2, back_y - 1.4)):
        kit.bollard("DoorBollard", (x, y, 0.0), pal, room, 1.05, 0.085)
    # Stock waiting by the back wall, clear of the slits.
    for k, (x, y, layers) in enumerate(((-4.2, 17.25, 2), (-5.5, 17.2, 3))):
        kit.pallet_load("WallLoad", (x, y, 0.0), pal, room, 0.0, layers, 40 + k, fill=0.7, box_size=(0.5, 0.42, 0.36))

    # Right wall, closer, kept plain dark blue for the menu buttons, with a concrete kerb.
    wall_y = 11.5
    blue = kit.corrugated("wall_blue", "1E2B48", 0.6, 0.45, "X", 0.2)
    kit.box("BlueWall", (door[1] + 8.0, wall_y + 0.1, 3.6), (16.0, 0.2, 7.2), blue, room)
    kit.box("ReturnWall", (door[1] + 0.1, (wall_y + back_y) * 0.5, 3.6), (0.2, back_y - wall_y, 7.2), blue, room)
    kerb = kit.concrete("kerb_concrete", "6D6B67", "55534F", (0.5, 0.7), 2.0)
    kit.box("Kerb", (door[1] + 8.0, wall_y - 0.08, 0.45), (16.0, 0.16, 0.9), kerb, room, 0.01)
    kit.box("Column", (door[1] + 0.05, wall_y - 0.15, 3.5), (0.32, 0.32, 7.0), pal.rack_blue, room, 0.01)

    # Racks along the left, receding towards the back wall.
    def dress(bay, z, centre, yaw):
        # Two pallets a bay with a few stepped carton stacks and gaps, like a working rack.
        if rng.random() < 0.1 and z > 0:
            return
        for side in (-0.65, 0.65):
            if rng.random() < 0.2:
                continue
            offset = Matrix.Rotation(yaw, 3, "Z") @ Vector((side, 0.0, 0.0))
            layers = rng.choice((1, 2, 2)) if z < 3.5 else 1
            kit.pallet_load("Load", centre + offset + Vector((0, 0, 0.002)), pal, room, yaw, layers, rng.randrange(999),
                (1.2, 1.0), 0.65, (0.5, 0.42, 0.36))

    rack_yaw = math.radians(83.0)
    kit.rack_row("RackA", (-3.7, 7.7, 0.0), 3, pal, room, 2.7, 1.1, (1.3, 2.45, 3.55), 4.3, rack_yaw, dress)
    kit.rack_row("RackB", (-5.65, 7.5, 0.0), 3, pal, room, 2.7, 1.1, (1.3, 2.45, 3.55), 4.3, rack_yaw, dress)
    kit.guard_post("RackGuard", (-3.62, 7.5, 0.0), pal, room, (0.2, 0.2), 1.0)

    # Roof: trusses across from the rack tops, a deck above them, a red sprinkler main and
    # pendant lamps hanging from the bottom chords.
    roof = kit.corrugated("roof_deck", "6A6E76", 0.6, 0.2, "Y", 0.3)
    kit.box("RoofDeck", (0, 7.1, 4.8), (40, 22.2, 0.1), roof, room)
    for y in (7.5, 10.0, 12.5, 15.0, 16.7):
        kit.truss("Truss", (-2.3, y, 4.7), (14, y, 4.7), 0.5, pal, room, 18)
    for x in (-1.0, 1.5, 4.0):
        kit.box("Purlin", (x, 7.1, 4.7), (0.1, 22, 0.16), pal.steel, room)
    kit.polyline_pipe("Pipe", [(-3.4, 7.0, 4.05), (-1.0, 14.0, 4.05), (-0.3, 17.9, 4.05)], 0.06, pal.red_pipe, room)
    for x, y in ((-1.3, 10.0), (1.2, 12.5), (-0.4, 15.0), (-1.6, 16.7)):
        kit.pendant_lamp("Pendant", (x, y, 4.2), 0.4, pal, room, 450.0)

    # Floor markings around the truck's bay, hatching in front of it and a crossing strip at the door.
    lift = [0.0]

    def line(name, a, b, width, mat):
        # Each line sits a hair above the last so crossings don't flicker.
        lift[0] += 0.0004
        a, b = Vector(a), Vector(b)
        d = b - a
        kit.box(name, ((a + b) * 0.5).to_3d() + Vector((0, 0, 0.001 + lift[0])), (d.length, width, 0.004), mat, room,
            yaw=math.atan2(d.y, d.x))

    line("BayLine", (-0.7, 3.9), (0.9, 8.4), 0.11, pal.white_line)
    line("BayLine", (0.9, 8.4), (1.9, 8.3), 0.11, pal.white_line)
    line("FrontLine", (-6.5, 4.6), (-0.7, 3.9), 0.11, pal.white_line)
    for k in range(15):
        x = -6.0 + k * 0.36
        line("Hatch", (x, 4.48 - k * 0.044), (x + 0.75, 3.48 - k * 0.044), 0.1, pal.white_line)
    for k in range(10):
        x = -0.2 + k * 0.42
        line("Crossing", (x, 11.0), (x + 0.24, 11.0), 0.12, pal.white_line)
    line("CrossingEdge", (-0.4, 11.2), (4.0, 11.2), 0.07, pal.white_line)
    line("AisleLine", (-3.3, 5.0), (-2.2, 15.0), 0.09, pal.yellow_line)


def build_yard(room, pal):
    """What the open door shows: a sunlit yard, a canopy, pallets, a tree and a building.
    Returns the yard objects, which the yard sun lights on their own."""
    before = set(bpy.data.objects)
    rng = random.Random(3)
    yard = kit.concrete("yard_concrete", "A39C90", "857E72", (0.55, 0.8), 0.6)
    kit.box("Yard", (0, 50, -0.04), (120, 60, 0.08), yard, room)
    # The canopy hangs over the door; the rest stands along the camera's line through it.
    mid = (DOOR[0] + DOOR[1]) * 0.5
    canopy = kit.paint("canopy", "B9B5AC", 0.6, 0.4)
    # It casts no shadow, so the yard sun lights the apron right outside the door.
    parts = [kit.box("Canopy", (mid, 19.5, 3.75), (5.0, 3.0, 0.1), canopy, room),
        kit.box("CanopyEdge", (mid, 21.0, 3.68), (5.0, 0.08, 0.24), pal.steel, room)]
    for k in range(6):
        parts.append(kit.box("CanopyRafter", (mid - 2.4 + k * 0.95, 19.5, 3.64), (0.08, 3.0, 0.14), pal.steel, room))
    for part in parts:
        part.visible_shadow = False
    # Canopy post; its shadow streaks the sunlight on the floor inside.
    kit.box("CanopyPost", (DOOR[0] + 0.55, 20.9, 1.85), (0.12, 0.12, 3.7), pal.steel, room, 0.01)
    # A shed across the yard, turned so its front recedes to the right, in its own frame.
    frame = kit.empty("Shed", (8.5, 61.0, 0.0), math.radians(20.0), room)
    shed = kit.corrugated("shed_white", "DCD8CE", 0.5, 0.25, "X", 0.2)
    building = kit.box("Building", (0.0, 0.0, 2.1), (18.0, 8.0, 4.2), shed, frame)
    # The building stands behind the yard from the sun, so it casts no shadow over it.
    building.visible_shadow = False
    kit.box("BuildingRoof", (0.0, -0.2, 4.3), (18.6, 8.8, 0.16), canopy, frame).visible_shadow = False
    kit.box("BuildingFascia", (0.0, -4.6, 4.25), (18.6, 0.12, 0.3), pal.galvanised, frame).visible_shadow = False
    roll = kit.corrugated("shed_door", "9EA2A6", 0.45, 0.1, "Z", 0.3)
    for x in (-3.0, 1.2):
        kit.box("BuildingDoor", (x, -4.05, 1.6), (2.6, 0.1, 3.2), roll, frame)
        kit.box("BuildingDoorFrame", (x, -4.1, 3.35), (3.0, 0.1, 0.25), pal.steel, frame)
    glass = kit.paint("window_glass", "4A5560", 0.15, 0.3)
    for k in range(9):
        kit.box("BuildingWindow", (-8.0 + k * 2.0, -4.05, 3.75), (0.9, 0.1, 0.3), glass, frame)
    leaves = kit.leaves("yard_leaves", "5E9233", "2F4A1C", "A6C850", 0.35)
    bark = kit.paint("bark", "4A3A2A", 0.8)
    kit.tree("Tree", (3.4, 42.0, 0.0), leaves, bark, room, 6.0, 4.6, 5, 300, 12, 0.6)
    kit.tree("TreeFar", (1.6, 68.0, 0.0), leaves, bark, room, 9.0, 6.5, 9, 220)
    for k, (x, y) in enumerate(((4.4, 27.5), (5.7, 27.8), (2.6, 31.5), (8.6, 52.0))):
        kit.pallet_load("YardLoad", (x, y, 0.0), pal, room, rng.uniform(-0.1, 0.1), rng.choice((2, 3)), k)
    return [obj for obj in bpy.data.objects if obj not in before]


def lights(room, yaw, yard_objects, truck_objects):
    # Low warm sun behind the door, a little right of the camera's line.
    elevation = math.radians(SUN[0])
    azimuth = math.radians(SUN[1])
    room_dir = Vector((math.sin(azimuth), math.cos(azimuth)))
    world_dir = Matrix.Rotation(yaw, 2) @ room_dir
    rotation = math.atan2(-world_dir.x, world_dir.y)
    # Its full strength lights diffuse only; a weaker copy gives the glossy sheen, so the
    # satin floor shows a soft warm glow down the streak rather than a blown-out glare.
    main = kit.sun("Sun", elevation, rotation, SUN[2], "FFA458", 1.5)
    main.visible_glossy = False
    # The yard trees neither cast shadow from it, as theirs would reach in through the
    # door, nor take its light, which would turn them into flat glowing blobs.
    trees = bpy.data.collections.new("SunBlockers")
    for obj in yard_objects:
        if obj.name.startswith("Tree"):
            trees.objects.link(obj)
    main.light_linking.blocker_collection = trees
    main.light_linking.receiver_collection = trees
    for item in trees.collection_objects:
        item.light_linking.link_state = "EXCLUDE"
    kit.sun("SunSheen", elevation, rotation, SUN[2] * SUN[3], "FFA458", 1.5).visible_diffuse = False
    # Blue sky with soft clouds over a warm horizon, and the sun's glow low in the door.
    glow_at = Matrix.Rotation(yaw, 3, "Z") @ Vector((math.sin(math.radians(SUN_GLOW[0])),
        math.cos(math.radians(SUN_GLOW[0])), math.tan(math.radians(SUN_GLOW[1]))))
    kit.sky_world(elevation, rotation + math.pi, 1.6, "4C586E", 1.1, "F2D2AE", "2C68E0", clouds=0.8,
        cloud_colour="FFF0DC", cloud_shade="C8B8B4", cloud_scale=7.0, cloud_cover=(0.48, 0.62), cloud_fade=(0.02, 0.07),
        cloud_flat=0.35, cloud_gain=1.2, cloud_detail=3.0, horizon_height=0.12, sun_glow=SUN_GLOW[2],
        sun_glow_dir=glow_at, sun_glow_colour="FFB060", sun_glow_size=SUN_GLOW[3])
    travel = -Vector((math.sin(azimuth) * math.cos(elevation), math.cos(azimuth) * math.cos(elevation),
        math.sin(elevation)))
    door = DOOR[:3] + (DOOR[3] - 0.05,)
    kit.light_shaft("SunShaft", (door[0], door[3], 0.0), (door[1] - door[0], 0.0, 0.0), (0.0, 0.0, door[2]),
        travel, 7.0, "FFC27A", 0.012, room, 0.8, 0.25)
    for slit in SLITS:
        kit.light_shaft("SlitShaft", (slit - 0.11, door[3], SLIT_Z[0]), (0.22, 0.0, 0.0), (0.0, 0.0, SLIT_Z[1] - SLIT_Z[0]),
            travel, 14.0, "FFC27A", 0.05, room, 0.3, 0.3)
    # The yard faces away from the sun, so a second warm sun from the camera's side lights
    # its far side for the view through the door, linked to the yard alone.
    yard_sun = kit.sun("YardSun", math.radians(25.0), rotation + math.pi * 0.8, 6.0, "FFC88A", 2.0)
    # Only the yard shades it, so the warehouse wall and roof leave the apron lit.
    yard_sun.light_linking.blocker_collection = kit.light_only(yard_sun, yard_objects)
    sky = kit.sun("YardSky", math.radians(80.0), 0.0, 1.0, "9CBCEC", 160.0)
    sky.light_linking.blocker_collection = kit.light_only(sky, yard_objects, "YardSky_receivers")
    # Soft fill from behind the camera, a warm key on the truck from the front left and a
    # cool wash over the right so the shade there stays blue.
    fill = kit.area_light("Fill", (-2.0, -3.0, 3.0), (-1.1, 6.0, 1.0), 6.0, 600.0, "FFE6CC", room)
    # The racks stay out of the fill so their shelves keep their shade.
    racks = bpy.data.collections.new("Fill_receivers")
    for obj in bpy.data.objects:
        if obj.name.startswith(("Rack", "Load")):
            racks.objects.link(obj)
    fill.light_linking.receiver_collection = racks
    for item in racks.collection_objects:
        item.light_linking.link_state = "EXCLUDE"
    key = kit.area_light("TruckKey", (-5.5, 4.2, 2.8), (-1.1, 6.1, 0.8), 2.5, 460.0, "FFC890", room)
    kit.light_only(key, truck_objects)
    kit.area_light("CoolWash", (4.5, 3.0, 4.5), (4.5, 7.0, 0.0), 6.0, 400.0, "8FA3CC", room)
    # Racks lit from high over the far side of the aisle, linked to them alone: far enough
    # off to light the near and far bays alike, steep enough that each level shades the one
    # under it.
    rack_light = kit.area_light("RackLight", RACK_LIGHT[0], RACK_LIGHT[1], 1.5, RACK_LIGHT[2], "FFD8A8", room, 60.0)
    kit.light_only(rack_light, list(racks.objects))


def main():
    start = time.time()
    kit.reset()
    pal = kit.Palette()
    holder = truck()
    room, yaw = room_frame()
    build_set(room, pal)
    lights(room, yaw, build_yard(room, pal), list(holder.children_recursive))
    camera = kit.camera("Camera", room.matrix_basis @ CAM_FROM, room.matrix_basis @ CAM_AT, CAM_FOV)
    camera.data.shift_x, camera.data.shift_y = CAM_SHIFT
    kit.render_settings(1600 * SCALE // 100, 900 * SCALE // 100, SAMPLES, threads=16, exposure=0.8, look="AgX - Punchy")
    kit.grade(kit.glow(0.45, 1.6, 9))
    os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
    if OUT.endswith(".blend"):
        bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(OUT))
        return
    kit.render(os.path.abspath(OUT))
    print("rendered %s at %d samples in %.0f s" % (OUT, SAMPLES, time.time() - start))


main()
