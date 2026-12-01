"""Set dressing for ForkLeft's Blender stills: materials, simple meshes, warehouse
fittings, a sky and sun rig, and Cycles render settings.

Imported by the menu scene scripts (menu_loading_bay.py and the like). Everything is in
Blender's frame: metres, z up, floor at z = 0. Importing this does not touch the scene;
call reset() first.
"""

import math
import random

import bmesh
import bpy
from mathutils import Matrix, Vector


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    return bpy.context.scene


def srgb(hex_colour, alpha=1.0):
    out = []
    for i in (0, 2, 4):
        c = int(hex_colour[i:i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return out + [alpha]


# ---------------------------------------------------------------- materials


class Nodes:
    """Small wrapper for building a node tree by hand."""

    def __init__(self, tree):
        self.tree = tree
        self.nodes = tree.nodes
        self.links = tree.links

    def add(self, kind, **inputs):
        node = self.nodes.new(kind)
        for key, value in inputs.items():
            if key.startswith("_"):
                setattr(node, key[1:], value)
            else:
                self.set(node.inputs[key], value)
        return node

    def set(self, socket, value):
        if isinstance(value, bpy.types.NodeSocket):
            self.links.new(value, socket)
        else:
            socket.default_value = value

    def math(self, op, a, b=0.0, clamp=False):
        node = self.add("ShaderNodeMath", _operation=op, _use_clamp=clamp)
        self.set(node.inputs[0], a)
        self.set(node.inputs[1], b)
        return node.outputs[0]

    def mix(self, factor, a, b):
        node = self.add("ShaderNodeMix", _data_type="RGBA")
        self.set(node.inputs["Factor"], factor)
        self.set(node.inputs[6], a)
        self.set(node.inputs[7], b)
        return node.outputs[2]


def shader(name):
    """New material with an empty tree; returns (material, Nodes, principled, output)."""
    made = bpy.data.materials.new(name)
    made.use_nodes = True
    tree = Nodes(made.node_tree)
    principled = tree.nodes["Principled BSDF"]
    output = tree.nodes["Material Output"]
    return made, tree, principled, output


def paint(name, colour, roughness=0.5, metallic=0.0, coat=0.0):
    made, tree, bsdf, _ = shader(name)
    tree.set(bsdf.inputs["Base Color"], srgb(colour))
    tree.set(bsdf.inputs["Roughness"], roughness)
    tree.set(bsdf.inputs["Metallic"], metallic)
    tree.set(bsdf.inputs["Coat Weight"], coat)
    made.diffuse_color = srgb(colour)
    return made


def emissive(name, colour, strength):
    made, tree, bsdf, _ = shader(name)
    tree.set(bsdf.inputs["Base Color"], srgb(colour))
    tree.set(bsdf.inputs["Emission Color"], srgb(colour))
    tree.set(bsdf.inputs["Emission Strength"], strength)
    return made


def _noise(tree, scale, detail=4.0, coords=None, roughness=0.55):
    node = tree.add("ShaderNodeTexNoise", Scale=scale, Detail=detail, Roughness=roughness)
    if coords is not None:
        tree.set(node.inputs["Vector"], coords)
    return node.outputs["Fac"]


def _ramp(tree, factor, stops):
    """Colour ramp from (position, hex) stops."""
    node = tree.add("ShaderNodeValToRGB")
    tree.set(node.inputs["Fac"], factor)
    elements = node.color_ramp.elements
    while len(elements) < len(stops):
        elements.new(0.5)
    for element, (at, colour) in zip(elements, stops):
        element.position = at
        element.color = srgb(colour)
    return node.outputs["Color"]


def concrete(name="concrete", base="7E7C78", dark="4F4E4C", roughness=(0.16, 0.48), scale=1.0, sealer=0.0):
    """Polished floor concrete: blotchy tone, glossy patches and fine grit bump. `sealer` is
    the weight of a clear glossy coat that mirrors bright things like an open door."""
    made, tree, bsdf, _ = shader(name)
    tree.set(bsdf.inputs["Coat Weight"], sealer)
    tree.set(bsdf.inputs["Coat Roughness"], 0.07)
    coords = tree.add("ShaderNodeTexCoord").outputs["Object"]
    blotch = _noise(tree, 0.35 * scale, 6.0, coords, 0.6)
    tone = _ramp(tree, blotch, [(0.35, dark), (0.68, base)])
    speck = _noise(tree, 60.0 * scale, 2.0, coords)
    tone = tree.mix(tree.math("MULTIPLY", tree.math("SUBTRACT", speck, 0.45, True), 0.25), tone, srgb("2E2D2B"))
    tree.set(bsdf.inputs["Base Color"], tone)
    gloss = _noise(tree, 0.9 * scale, 3.0, coords)
    rough = tree.add("ShaderNodeMapRange", **{"From Min": 0.35, "From Max": 0.65,
        "To Min": roughness[0], "To Max": roughness[1]})
    tree.set(rough.inputs["Value"], gloss)
    tree.set(bsdf.inputs["Roughness"], rough.outputs["Result"])
    grit = tree.add("ShaderNodeBump", Strength=0.04, Distance=0.002)
    tree.set(grit.inputs["Height"], _noise(tree, 140.0 * scale, 3.0, coords))
    tree.set(bsdf.inputs["Normal"], grit.outputs["Normal"])
    return made


def floor_paint(name, colour, roughness=0.4, wear=0.35):
    """Floor marking paint, scuffed through to the concrete in places."""
    made, tree, bsdf, out = shader(name)
    coords = tree.add("ShaderNodeTexCoord").outputs["Object"]
    scuff = tree.math("GREATER_THAN", _noise(tree, 3.0, 8.0, coords, 0.7), 1.0 - wear * 0.5)
    tone = tree.mix(tree.math("MULTIPLY", scuff, 0.55), srgb(colour), srgb("6E6C68"))
    tree.set(bsdf.inputs["Base Color"], tone)
    tree.set(bsdf.inputs["Roughness"], roughness)
    return made


def corrugated(name, colour, roughness=0.5, pitch=0.12, axis="X", metallic=0.3):
    """Ribbed sheet steel. The ribs run up the wall and repeat every `pitch` along `axis`."""
    made, tree, bsdf, _ = shader(name)
    coords = tree.add("ShaderNodeTexCoord").outputs["Object"]
    wave = tree.add("ShaderNodeTexWave", Scale=1.0 / pitch, Distortion=0.0, Detail=0.0,
        _wave_type="BANDS", _bands_direction=axis, _wave_profile="SIN")
    tree.set(wave.inputs["Vector"], coords)
    bump = tree.add("ShaderNodeBump", Strength=0.35, Distance=0.02)
    tree.set(bump.inputs["Height"], wave.outputs["Fac"])
    grime = _noise(tree, 0.8, 4.0, coords)
    tone = tree.mix(tree.math("MULTIPLY", grime, 0.35), srgb(colour), srgb("1C1E22"))
    tree.set(bsdf.inputs["Base Color"], tone)
    tree.set(bsdf.inputs["Roughness"], roughness)
    tree.set(bsdf.inputs["Metallic"], metallic)
    tree.set(bsdf.inputs["Normal"], bump.outputs["Normal"])
    return made


def stripes(name, colour_a="F2B90F", colour_b="1B1B1B", width=0.12, roughness=0.45, direction=(1.0, 0.0, 1.0)):
    """Hazard stripes in object space, banded along `direction`."""
    made, tree, bsdf, _ = shader(name)
    coords = tree.add("ShaderNodeTexCoord").outputs["Object"]
    along = tree.add("ShaderNodeVectorMath", _operation="DOT_PRODUCT")
    tree.set(along.inputs[0], coords)
    tree.set(along.inputs[1], Vector(direction).normalized())
    band = tree.math("GREATER_THAN", tree.math("FRACT", tree.math("DIVIDE", along.outputs["Value"], width * 2.0)), 0.5)
    tree.set(bsdf.inputs["Base Color"], tree.mix(band, srgb(colour_a), srgb(colour_b)))
    tree.set(bsdf.inputs["Roughness"], roughness)
    return made


def cardboard(name="cardboard", colour="B98A55", tape="C9A26E"):
    """Carton board with a darker tape band across the top flaps (in object space)."""
    made, tree, bsdf, _ = shader(name)
    coords = tree.add("ShaderNodeTexCoord").outputs["Object"]
    sep = tree.add("ShaderNodeSeparateXYZ")
    tree.set(sep.inputs[0], coords)
    tone = tree.mix(tree.math("MULTIPLY", _noise(tree, 6.0, 6.0, coords), 0.25), srgb(colour), srgb("8A6236"))
    band = tree.math("LESS_THAN", tree.math("ABSOLUTE", sep.outputs["X"]), 0.025)
    tree.set(bsdf.inputs["Base Color"], tree.mix(tree.math("MULTIPLY", band, 0.6), tone, srgb(tape)))
    tree.set(bsdf.inputs["Roughness"], 0.78)
    return made


def wood(name="pallet_wood", colour="B08D5E"):
    made, tree, bsdf, _ = shader(name)
    coords = tree.add("ShaderNodeTexCoord").outputs["Object"]
    stretch = tree.add("ShaderNodeMapping", Scale=(1.0, 14.0, 1.0))
    tree.set(stretch.inputs["Vector"], coords)
    grain = _noise(tree, 4.0, 8.0, stretch.outputs["Vector"])
    tree.set(bsdf.inputs["Base Color"], tree.mix(tree.math("MULTIPLY", grain, 0.5), srgb(colour), srgb("6E5434")))
    tree.set(bsdf.inputs["Roughness"], 0.8)
    return made


def foliage(name="foliage", colour="9DB548", dark="4F6E2A"):
    made, tree, bsdf, _ = shader(name)
    coords = tree.add("ShaderNodeTexCoord").outputs["Object"]
    tone = _ramp(tree, _noise(tree, 3.0, 6.0, coords), [(0.35, dark), (0.7, colour)])
    tree.set(bsdf.inputs["Base Color"], tone)
    tree.set(bsdf.inputs["Roughness"], 0.7)
    tree.set(bsdf.inputs["Subsurface Weight"], 0.15)
    bump = tree.add("ShaderNodeBump", Strength=0.6, Distance=0.05)
    tree.set(bump.inputs["Height"], _noise(tree, 9.0, 4.0, coords))
    tree.set(bsdf.inputs["Normal"], bump.outputs["Normal"])
    return made


def wall_paint(name, colour, roughness=0.75, mottle=0.12, dark="111827"):
    """Matte painted wall: faint large blotches towards `dark` and a fine roller texture."""
    made, tree, bsdf, _ = shader(name)
    coords = tree.add("ShaderNodeTexCoord").outputs["Object"]
    blotch = tree.math("MULTIPLY", _noise(tree, 0.45, 5.0, coords, 0.6), mottle)
    tree.set(bsdf.inputs["Base Color"], tree.mix(blotch, srgb(colour), srgb(dark)))
    tree.set(bsdf.inputs["Roughness"], roughness)
    peel = tree.add("ShaderNodeBump", Strength=0.08, Distance=0.002)
    tree.set(peel.inputs["Height"], _noise(tree, 90.0, 3.0, coords))
    tree.set(bsdf.inputs["Normal"], peel.outputs["Normal"])
    made.diffuse_color = srgb(colour)
    return made


def thin_glass(name="window_glass", reflect=0.6, tint="F4F8FA"):
    """Window pane as one face: see-through with a Fresnel reflection on top, so it doesn't
    bend the view like solid glass would. Turn off its shadow so sun passes through."""
    made, tree, bsdf, out = shader(name)
    tree.nodes.remove(bsdf)
    clear = tree.add("ShaderNodeBsdfTransparent", Color=srgb(tint))
    shine = tree.add("ShaderNodeBsdfGlossy", Roughness=0.02, Color=srgb("FFFFFF"))
    fresnel = tree.add("ShaderNodeFresnel", IOR=1.5)
    mix = tree.add("ShaderNodeMixShader")
    # Back faces would see total internal reflection, so only front faces reflect.
    front = tree.math("SUBTRACT", 1.0, tree.add("ShaderNodeNewGeometry").outputs["Backfacing"])
    tree.set(mix.inputs[0], tree.math("MULTIPLY", tree.math("MULTIPLY", fresnel.outputs[0], reflect), front))
    tree.links.new(clear.outputs[0], mix.inputs[1])
    tree.links.new(shine.outputs[0], mix.inputs[2])
    tree.links.new(mix.outputs[0], out.inputs["Surface"])
    return made


def see_through(name, colour, opacity=0.4, roughness=0.5, metallic=0.6):
    """Flat stand-in for mesh like chain-link fencing seen from far off."""
    made, tree, bsdf, out = shader(name)
    tree.set(bsdf.inputs["Base Color"], srgb(colour))
    tree.set(bsdf.inputs["Roughness"], roughness)
    tree.set(bsdf.inputs["Metallic"], metallic)
    tree.set(bsdf.inputs["Alpha"], opacity)
    return made


# ---------------------------------------------------------------- meshes


def link(obj, parent=None, collection=None):
    (collection or bpy.context.scene.collection).objects.link(obj)
    if parent is not None:
        obj.parent = parent
    return obj


def empty(name, location=(0, 0, 0), yaw=0.0, parent=None):
    """Frame to build in: local x right, y forward, z up, turned by `yaw` radians about z."""
    obj = bpy.data.objects.new(name, None)
    obj.location = location
    obj.rotation_euler = (0.0, 0.0, yaw)
    return link(obj, parent)


def mesh_object(name, verts, faces, mat=None, parent=None, smooth=False):
    data = bpy.data.meshes.new(name)
    data.from_pydata([tuple(v) for v in verts], [], faces)
    data.update()
    if mat is not None:
        data.materials.append(mat)
    if smooth:
        data.shade_smooth()
    return link(bpy.data.objects.new(name, data), parent)


def box(name, centre, size, mat=None, parent=None, bevel=0.0, yaw=0.0):
    """Box at `centre` sized `size`, optionally turned by `yaw` about its centre and bevelled."""
    hx, hy, hz = (s * 0.5 for s in size)
    turn = Matrix.Rotation(yaw, 3, "Z")
    c = Vector(centre)
    verts = [c + turn @ Vector((sx * hx, sy * hy, sz * hz)) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
    faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    obj = mesh_object(name, verts, faces, mat, parent)
    if bevel > 0.0:
        add_bevel(obj, bevel)
    return obj


def add_bevel(obj, width, segments=2):
    mod = obj.modifiers.new("bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    # Hardened normals keep the flat faces flat under smooth shading.
    mod.harden_normals = True
    obj.data.shade_smooth()
    return obj


def cylinder(name, a, b, radius, mat=None, parent=None, segs=16, radius_b=None, caps=True, smooth=True):
    """Cylinder or cone from point `a` to point `b`."""
    a, b = Vector(a), Vector(b)
    radius_b = radius if radius_b is None else radius_b
    axis = (b - a).normalized()
    side = axis.orthogonal().normalized()
    other = axis.cross(side)
    verts = []
    for centre, r in ((a, radius), (b, radius_b)):
        for k in range(segs):
            t = math.tau * k / segs
            verts.append(centre + (side * math.cos(t) + other * math.sin(t)) * r)
    faces = [(k, (k + 1) % segs, segs + (k + 1) % segs, segs + k) for k in range(segs)]
    if caps:
        faces += [tuple(reversed(range(segs))), tuple(range(segs, 2 * segs))]
    obj = mesh_object(name, verts, faces, mat, parent)
    if smooth:
        for poly in obj.data.polygons[:segs]:
            poly.use_smooth = True
    return obj


def sphere(name, centre, radius, mat=None, parent=None, subdivisions=3, squash=(1.0, 1.0, 1.0)):
    data = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdivisions, radius=radius)
    for v in bm.verts:
        v.co = Vector((v.co.x * squash[0], v.co.y * squash[1], v.co.z * squash[2])) + Vector(centre)
    bm.to_mesh(data)
    bm.free()
    if mat is not None:
        data.materials.append(mat)
    data.shade_smooth()
    return link(bpy.data.objects.new(name, data), parent)


def polyline_pipe(name, points, radius, mat=None, parent=None, segs=12):
    """Pipe along a polyline as joined straight runs with ball joints at the bends."""
    parts = []
    for p, q in zip(points, points[1:]):
        parts.append(cylinder(name, p, q, radius, mat, parent, segs))
    for p in points[1:-1]:
        parts.append(sphere(name, p, radius, mat, parent, 2))
    return parts


def join(name, objects):
    """Applies their modifiers, joins objects into the first one and returns it (None if
    there are none)."""
    objects = [o for o in objects if o is not None]
    if not objects:
        return None
    for obj in bpy.context.selected_objects:
        obj.select_set(False)
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    if any(obj.modifiers for obj in objects):
        bpy.ops.object.convert(target="MESH")
    if len(objects) > 1:
        bpy.ops.object.join()
    objects[0].select_set(False)
    objects[0].name = name
    return objects[0]


# ---------------------------------------------------------------- warehouse fittings


class Palette:
    """Materials shared by the set pieces, made once per scene."""

    def __init__(self):
        self.rack_blue = paint("rack_blue", "243A66", 0.42, 0.2)
        self.beam_yellow = paint("beam_yellow", "E8A915", 0.38, 0.1)
        self.safety_yellow = paint("safety_yellow", "EDB417", 0.36)
        self.hazard = stripes("hazard", width=0.09)
        self.steel = paint("structural_steel", "3A3E45", 0.45, 0.6)
        self.galvanised = paint("galvanised", "8E9296", 0.38, 0.8)
        self.wood = wood()
        self.cardboard = cardboard()
        self.cardboard_light = cardboard("cardboard_light", "C9A06D", "D9B887")
        self.shrink = paint("shrink_wrap", "D8D4CC", 0.25)
        self.white_line = floor_paint("white_line", "E8E6DF")
        self.yellow_line = floor_paint("yellow_line", "E2A815")
        self.red_pipe = paint("red_pipe", "A3241C", 0.4, 0.2)
        self.black = paint("black_steel", "1A1B1E", 0.5, 0.3)
        self.lamp = emissive("lamp", "FFE2B0", 12.0)
        self.tire = paint("tire", "1C1C1E", 0.8)
        self.white_reflector = paint("white_reflector", "E6E6E2", 0.3)
        self.concrete_base = paint("concrete_base", "8E8A82", 0.8)
        self.chain_link = see_through("chain_link", "9AA0A4", 0.35)


def pallet(name, centre, size=(1.2, 1.0), mat=None, parent=None, yaw=0.0):
    """Block pallet 0.144 m tall, top deck at centre.z + 0.144. `size` is (x, y)."""
    sx, sy = size
    turn = Matrix.Rotation(yaw, 3, "Z")
    c = Vector(centre)
    parts = []

    def piece(offset, dims):
        parts.append(box(name, c + turn @ Vector(offset), dims, mat, parent, yaw=yaw))

    for k in range(7):
        x = -sx * 0.5 + 0.05 + k * (sx - 0.1) / 6
        piece((x, 0.0, 0.133), (0.1, sy, 0.022))
    for y in (-1, 0, 1):
        piece((0.0, y * (sy * 0.5 - 0.05), 0.105), (sx, 0.1, 0.022))
        for x in (-1, 0, 1):
            piece((x * (sx * 0.5 - 0.06), y * (sy * 0.5 - 0.05), 0.06), (0.12, 0.1, 0.07))
    for x in (-1, 0, 1):
        piece((x * (sx * 0.5 - 0.06), 0.0, 0.011), (0.12, sy, 0.022))
    return join(name, parts)


def carton_stack(name, centre, footprint, layers, palette, parent=None, yaw=0.0, seed=0, box_size=(0.4, 0.3, 0.3),
        fill=1.0):
    """Cartons stacked on a footprint (x, y) up to `layers` high, with slight jitter. With
    `fill` under 1 some columns are left out and the rest vary in height. centre.z is the
    base of the stack."""
    rng = random.Random(seed)
    turn = Matrix.Rotation(yaw, 3, "Z")
    c = Vector(centre)
    nx = max(1, round(footprint[0] / box_size[0]))
    ny = max(1, round(footprint[1] / box_size[1]))
    bx, by, bz = footprint[0] / nx, footprint[1] / ny, box_size[2]
    parts = []
    heights = {}
    for i in range(nx):
        for j in range(ny):
            if fill >= 1.0:
                heights[i, j] = layers - (1 if rng.random() < 0.15 else 0)
            else:
                heights[i, j] = rng.randint(max(1, layers - 1), layers) if rng.random() < fill else 0
    for layer in range(layers):
        for i in range(nx):
            for j in range(ny):
                if layer >= heights[i, j]:
                    continue
                offset = Vector(((i + 0.5) * bx - footprint[0] * 0.5 + rng.uniform(-0.01, 0.01),
                    (j + 0.5) * by - footprint[1] * 0.5 + rng.uniform(-0.01, 0.01), (layer + 0.5) * bz))
                mat = palette.cardboard if rng.random() < 0.7 else palette.cardboard_light
                parts.append(box(name, c + turn @ offset, (bx - 0.008, by - 0.008, bz - 0.006), mat, parent,
                    bevel=0.006, yaw=yaw + rng.uniform(-0.02, 0.02)))
    return join(name, parts)


def pallet_load(name, centre, palette, parent=None, yaw=0.0, layers=3, seed=0, size=(1.2, 1.0), fill=1.0,
        box_size=(0.4, 0.3, 0.3)):
    """Pallet with cartons on it; centre.z is the floor or beam it stands on."""
    c = Vector(centre)
    made = [pallet(name + "_pallet", c, size, palette.wood, parent, yaw)]
    if layers > 0:
        made.append(carton_stack(name, c + Vector((0, 0, 0.144)), (size[0] - 0.06, size[1] - 0.06), layers,
            palette, parent, yaw, seed, box_size, fill))
    return made


def rack_row(name, origin, bays, palette, parent=None, bay_width=2.7, depth=1.1, levels=(1.35, 2.65, 3.95),
        height=5.2, yaw=0.0, load=None, braces=6):
    """Pallet rack row. The front face runs along local x from `origin`, the frames go back
    along +y by `depth`. `load(bay, level_z, centre, yaw)` dresses each bay level, including
    the floor (level_z = 0)."""
    turn = Matrix.Rotation(yaw, 3, "Z")
    o = Vector(origin)

    def at(x, y, z):
        return o + turn @ Vector((x, y, z))

    steel, beams = [], []
    for k in range(bays + 1):
        x = k * bay_width
        for y in (0.0, depth):
            steel.append(box(name + "_upright", at(x, y, height * 0.5), (0.09, 0.07, height), palette.rack_blue,
                parent, 0.006, yaw))
            steel.append(box(name + "_foot", at(x, y, 0.005), (0.16, 0.14, 0.01), palette.rack_blue, parent, 0.0, yaw))
        # Zigzag bracing between the front and back uprights.
        step = height / braces
        for b in range(braces):
            y0, y1 = (0.04, depth - 0.04) if b % 2 == 0 else (depth - 0.04, 0.04)
            steel.append(cylinder(name + "_brace", at(x, y0, 0.15 + b * step), at(x, y1, 0.15 + (b + 1) * step - 0.1),
                0.016, palette.rack_blue, parent, 6))
        steel.append(cylinder(name + "_brace", at(x, 0.04, 0.12), at(x, depth - 0.04, 0.12), 0.016,
            palette.rack_blue, parent, 6))
    for k in range(bays):
        x = (k + 0.5) * bay_width
        for z in levels:
            for y in (-0.02, depth + 0.02):
                beams.append(box(name + "_beam", at(x, y, z - 0.06), (bay_width - 0.09, 0.05, 0.12), palette.beam_yellow,
                    parent, 0.008, yaw))
        if load is not None:
            for z in (0.0,) + tuple(levels):
                load(k, z, at(x, depth * 0.5, z), yaw)
    return join(name + "_frames", steel), join(name + "_beams", beams)


def bollard(name, centre, palette, parent=None, height=1.1, radius=0.08):
    c = Vector(centre)
    parts = [cylinder(name, c, c + Vector((0, 0, height - radius)), radius, palette.safety_yellow, parent, 20),
        sphere(name, c + Vector((0, 0, height - radius)), radius, palette.safety_yellow, parent, 2),
        cylinder(name, c, c + Vector((0, 0, 0.012)), radius * 1.7, palette.steel, parent, 20)]
    for z in (0.28, height - 0.35):
        parts.append(cylinder(name, c + Vector((0, 0, z)), c + Vector((0, 0, z + 0.05)), radius * 1.01,
            palette.black, parent, 20, caps=False))
    return join(name, parts)


def guard_post(name, centre, palette, parent=None, size=(0.16, 0.16), height=1.0, yaw=0.0):
    """Striped rack end guard."""
    c = Vector(centre)
    return box(name, c + Vector((0, 0, height * 0.5)), (size[0], size[1], height), palette.hazard, parent, 0.01, yaw)


def truss(name, start, end, depth, palette, parent=None, panels=10, chord=(0.12, 0.16)):
    """Flat steel roof truss from `start` to `end` (top chord), hanging `depth` below it."""
    a, b = Vector(start), Vector(end)
    down = Vector((0, 0, -depth))
    along = b - a
    yaw = math.atan2(along.y, along.x)
    parts = []
    for top in (True, False):
        p, q = (a, b) if top else (a + down, b + down)
        parts.append(box(name, (p + q) * 0.5, (along.length, chord[0], chord[1]), palette.steel, parent, 0.0, yaw))
    for k in range(panels + 1):
        p = a + along * (k / panels)
        parts.append(cylinder(name, p, p + down, 0.03, palette.steel, parent, 6))
        if k < panels:
            q = a + along * ((k + 1) / panels)
            parts.append(cylinder(name, p + down if k % 2 == 0 else p, q if k % 2 == 0 else q + down, 0.028,
                palette.steel, parent, 6))
    return join(name, parts)


def pendant_lamp(name, top, drop, palette, parent=None, power=180.0, colour="FFD9A0", radius=0.32):
    """Cord, dome shade with a glowing lens, and a spot light pointing down."""
    t = Vector(top)
    hang = t - Vector((0, 0, drop))
    parts = [cylinder(name, t, hang, 0.008, palette.black, parent, 6)]
    shade = cylinder(name, hang, hang - Vector((0, 0, 0.24)), 0.06, palette.black, parent, 24, radius_b=radius,
        caps=False)
    parts.append(shade)
    parts.append(cylinder(name, hang - Vector((0, 0, 0.23)), hang - Vector((0, 0, 0.235)), radius * 0.9,
        palette.lamp, parent, 24))
    made = join(name, parts)
    made.data.shade_smooth()
    light = bpy.data.lights.new(name + "_light", "SPOT")
    light.energy = power
    light.color = srgb(colour)[:3]
    light.spot_size = math.radians(120)
    light.spot_blend = 0.6
    light.shadow_soft_size = radius * 0.8
    lamp = link(bpy.data.objects.new(name + "_light", light), parent)
    lamp.location = hang - Vector((0, 0, 0.26))
    return made, lamp


def leaves(name="leaves", colour="5E8A2E", dark="35521F", glow="9DBF45", translucency=0.35):
    """Leaf-card material: each card is a twig of round leaves cut out by alpha, with light
    showing through when the sun is behind it."""
    made, tree, bsdf, out = shader(name)
    uv = tree.add("ShaderNodeUVMap").outputs["UV"]
    cells = tree.add("ShaderNodeTexVoronoi", Scale=3.2, Randomness=0.8)
    tree.set(cells.inputs["Vector"], uv)
    centre = tree.add("ShaderNodeVectorMath", _operation="DISTANCE")
    tree.set(centre.inputs[0], uv)
    tree.set(centre.inputs[1], Vector((0.5, 0.5, 0.0)))
    leaf = tree.math("LESS_THAN", cells.outputs["Distance"], 0.38)
    alpha = tree.math("MULTIPLY", leaf, tree.math("LESS_THAN", centre.outputs["Value"], 0.5))
    tone = _ramp(tree, cells.outputs["Color"], [(0.2, dark), (0.8, colour)])
    tree.set(bsdf.inputs["Base Color"], tone)
    tree.set(bsdf.inputs["Roughness"], 0.55)
    see_through = tree.add("ShaderNodeBsdfTranslucent", Color=srgb(glow))
    body = tree.add("ShaderNodeMixShader")
    tree.set(body.inputs[0], translucency)
    tree.links.new(bsdf.outputs[0], body.inputs[1])
    tree.links.new(see_through.outputs[0], body.inputs[2])
    hole = tree.add("ShaderNodeBsdfTransparent")
    cut = tree.add("ShaderNodeMixShader")
    tree.set(cut.inputs[0], alpha)
    tree.links.new(hole.outputs[0], cut.inputs[1])
    tree.links.new(body.outputs[0], cut.inputs[2])
    tree.links.new(cut.outputs[0], out.inputs["Surface"])
    return made


def tree(name, base, leaf_mat, trunk_mat, parent=None, height=5.0, spread=2.2, seed=0, clusters=140,
        cards=10, card=0.42):
    """Deciduous tree: tapering trunk, two levels of branches and leaf clusters made of
    `cards` alpha leaf cards each, filling an egg-shaped crown `spread` wide over the top
    60 % of `height`."""
    rng = random.Random(seed)
    b = Vector(base)
    crown_mid = b + Vector((0, 0, height * 0.64))
    half = Vector((spread * 0.5, spread * 0.5, height * 0.32))
    wood = [cylinder(name + "_trunk", b, b + Vector((0, 0, height * 0.62)), 0.16, trunk_mat, parent, 10,
        radius_b=0.07)]
    tips = []
    for k in range(7):
        a = k * math.tau / 7 + rng.uniform(-0.3, 0.3)
        start = b + Vector((0, 0, height * rng.uniform(0.32, 0.55)))
        reach = rng.uniform(0.55, 0.85)
        tip = crown_mid + Vector((math.cos(a) * half.x * reach, math.sin(a) * half.y * reach,
            rng.uniform(-0.2, 0.7) * half.z))
        wood.append(cylinder(name + "_limb", start, tip, 0.07, trunk_mat, parent, 6, radius_b=0.025))
        for j in range(3):
            fork = start.lerp(tip, rng.uniform(0.45, 0.85))
            twig = fork + Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(0.1, 0.8))) * spread * 0.22
            wood.append(cylinder(name + "_twig", fork, twig, 0.03, trunk_mat, parent, 5, radius_b=0.01))
            tips.append(twig)
        tips.append(tip)
    verts, faces, uvs = [], [], []
    for k in range(clusters):
        if k < len(tips):
            centre = tips[k]
        else:
            while True:
                p = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)))
                if 0.45 <= p.length <= 1.0:
                    break
            centre = crown_mid + Vector((p.x * half.x, p.y * half.y, p.z * half.z)) * 0.92
        for c in range(cards):
            at = centre + Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))) * spread * 0.07
            turn = Matrix.Rotation(rng.uniform(0, math.tau), 3, "Z") @ Matrix.Rotation(rng.uniform(-1.2, 1.2), 3, "X")
            size = card * rng.uniform(0.75, 1.2)
            first = len(verts)
            for u, v in ((0, 0), (1, 0), (1, 1), (0, 1)):
                verts.append(at + turn @ Vector(((u - 0.5) * size, 0.0, (v - 0.5) * size)))
                uvs.append((u, v))
            faces.append((first, first + 1, first + 2, first + 3))
    crown = mesh_object(name + "_leaves", verts, faces, leaf_mat, parent)
    layer = crown.data.uv_layers.new(name="UVMap")
    for loop in crown.data.loops:
        layer.data[loop.index].uv = uvs[loop.vertex_index]
    return [join(name + "_wood", wood), crown]


def trailer(name, rear, heading, palette, body_mat, parent=None, length=14.6, width=2.6, height=4.0, door_mat=None):
    """Box van semi-trailer standing on its landing legs. `rear` is the floor point under the
    middle of its doors, `heading` the yaw its nose points along (radians from +x). With
    `door_mat` the rear is two doors in that material inside a steel frame, otherwise a
    plain steel panel."""
    turn = Matrix.Rotation(heading, 3, "Z")
    r = Vector(rear)

    def at(along, side, up):
        return r + turn @ Vector((along, side, up))

    deck = 1.2
    body = [box(name, at(length * 0.5, 0, (deck + height) * 0.5), (length, width, height - deck), body_mat, parent,
        0.03, heading)]
    # Side rails, a red and white reflective stripe and the door frame.
    for side in (-1, 1):
        y = side * (width * 0.5 + 0.006)
        body.append(box(name, at(length * 0.5, y, deck + 0.08), (length, 0.02, 0.16), palette.galvanised, parent, 0.0,
            heading))
        for k in range(int(length / 0.6)):
            mat = palette.red_pipe if k % 2 == 0 else palette.white_reflector
            body.append(box(name, at(0.3 + k * 0.6, y * 1.002, deck + 0.24), (0.3, 0.02, 0.05), mat, parent, 0.0,
                heading))
        body.append(box(name, at(length * 0.5, y, height - 0.05), (length, 0.02, 0.1), palette.galvanised, parent, 0.0,
            heading))
    if door_mat is None:
        body.append(box(name, at(-0.02, 0, (deck + height) * 0.5), (0.06, width, height - deck), palette.galvanised,
            parent, 0.0, heading))
    else:
        body.append(box(name, at(-0.02, 0, (deck + height) * 0.5), (0.04, width - 0.16, height - deck - 0.2), door_mat,
            parent, 0.0, heading))
        for side in (-1, 0, 1):
            post = 0.03 if side == 0 else 0.08
            body.append(box(name, at(-0.03, side * (width * 0.5 - post * 0.5), (deck + height) * 0.5),
                (0.06, post, height - deck), palette.galvanised, parent, 0.0, heading))
        for up in (deck + 0.05, height - 0.05):
            body.append(box(name, at(-0.03, 0, up), (0.06, width, 0.1), palette.galvanised, parent, 0.0, heading))
    # Chassis, axles near the rear, landing legs near the nose, underride bar at the back.
    under = [box(name, at(length * 0.5, s * 0.5, deck - 0.15), (length - 0.4, 0.16, 0.3), palette.black, parent, 0.0,
        heading) for s in (-1, 1)]
    for along in (1.5, 2.8):
        for side in (-1, 1):
            hub = at(along, side * (width * 0.5 - 0.3), 0.5)
            out = turn @ Vector((0, side * 0.55, 0))
            under.append(cylinder(name, hub - out * 0.5, hub + out * 0.5, 0.5, palette.tire, parent, 20))
            under.append(cylinder(name, hub + out * 0.5, hub + out * 0.52, 0.28, palette.galvanised, parent, 16))
        under.append(box(name, at(along, 0, 0.88), (0.5, width - 0.4, 0.2), palette.black, parent, 0.0, heading))
    for side in (-1, 1):
        under.append(box(name, at(length - 3.5, side * 0.85, 0.55), (0.12, 0.12, 1.1), palette.black, parent, 0.0,
            heading))
        under.append(box(name, at(length - 3.5, side * 0.85, 0.03), (0.3, 0.3, 0.06), palette.black, parent, 0.0,
            heading))
    under.append(box(name, at(0.2, 0, 0.6), (0.1, width - 0.2, 0.12), palette.black, parent, 0.0, heading))
    return [join(name + "_body", body), join(name + "_under", under)]


def light_pole(name, base, palette, parent=None, height=10.0, heads=2, yaw=0.0):
    """Yard light pole with flat LED heads on short arms."""
    b = Vector(base)
    top = b + Vector((0, 0, height))
    parts = [cylinder(name, b, top, 0.11, palette.galvanised, parent, 12, radius_b=0.07),
        cylinder(name, b, b + Vector((0, 0, 0.5)), 0.25, palette.concrete_base, parent, 12)]
    for k in range(heads):
        a = yaw + math.pi * k
        out = Vector((math.cos(a), math.sin(a), 0.0))
        parts.append(cylinder(name, top - Vector((0, 0, 0.2)), top - Vector((0, 0, 0.2)) + out * 0.9, 0.04,
            palette.galvanised, parent, 8))
        parts.append(box(name, top - Vector((0, 0, 0.25)) + out * 1.1, (0.7, 0.35, 0.12), palette.steel, parent, 0.01,
            a))
    return join(name, parts)


def fence(name, start, end, palette, parent=None, height=2.4, spacing=3.0):
    """Chain-link fence: posts, top rail and a see-through mesh panel."""
    a, b = Vector(start), Vector(end)
    along = b - a
    yaw = math.atan2(along.y, along.x)
    count = max(1, round(along.length / spacing))
    parts = []
    for k in range(count + 1):
        p = a + along * (k / count)
        parts.append(cylinder(name, p, p + Vector((0, 0, height + 0.05)), 0.04, palette.galvanised, parent, 8))
    parts.append(cylinder(name, a + Vector((0, 0, height)), b + Vector((0, 0, height)), 0.025, palette.galvanised,
        parent, 8))
    posts = join(name, parts)
    mesh = box(name + "_mesh", (a + b) * 0.5 + Vector((0, 0, height * 0.5)), (along.length, 0.01, height),
        palette.chain_link, parent, 0.0, yaw)
    return [posts, mesh]


# ---------------------------------------------------------------- world, lights and render


def sky_world(sun_elevation, sun_rotation, strength=1.0, fill="6E625A", fill_strength=0.6, horizon=None,
        zenith="C9D3DA", clouds=0.0, cloud_colour="FFFFFF", cloud_shade="AEB6C4", cloud_scale=0.35,
        cloud_cover=(0.45, 0.6), cloud_fade=(0.005, 0.06), cloud_flat=1.0, cloud_gain=1.0, cloud_detail=4.0,
        horizon_height=0.35, sun_glow=0.0, sun_glow_dir=(0.0, 1.0, 0.1), sun_glow_colour="FFC27A", sun_glow_size=6.0):
    """Sky for what the camera sees straight on, with a flat fill for every other ray so open
    set walls let in soft light rather than blue sky. The camera sky is a Nishita sky, or a
    hazy gradient from `horizon` up to `zenith` when `horizon` is given. `clouds` (0 to 1)
    lays soft cumulus on a flat layer overhead, thinning towards the horizon. `cloud_cover`
    is the noise range that turns from clear to cloud and `cloud_fade` the height range
    (direction z, 0 to 1) over which clouds fade in above the horizon. `cloud_flat` under 1
    squashes clouds less towards the horizon, so low ones stay puffy. `cloud_gain` brightens
    the clouds over the sky and a lower `cloud_detail` gives rounder edges. `horizon_height`
    is the direction z where the gradient reaches `zenith`. `sun_glow` adds a warm halo
    `sun_glow_size` degrees across and a small bright core around `sun_glow_dir` (a world
    vector) to the camera sky, over the clouds; it lights nothing."""
    world = bpy.data.worlds.new("world")
    bpy.context.scene.world = world
    world.use_nodes = True
    tree = Nodes(world.node_tree)
    background = tree.nodes["Background"]
    sky = tree.add("ShaderNodeTexSky", _sky_type="NISHITA", _sun_elevation=sun_elevation,
        _sun_rotation=sun_rotation, _sun_disc=False, _air_density=1.4, _dust_density=4.0)
    camera_ray = tree.add("ShaderNodeLightPath").outputs["Is Camera Ray"]
    sky_lit = tree.add("ShaderNodeBackground", Strength=strength)
    tree.set(sky_lit.inputs["Color"], sky.outputs["Color"])
    if horizon is not None:
        up = tree.add("ShaderNodeSeparateXYZ")
        tree.set(up.inputs[0], tree.add("ShaderNodeTexCoord").outputs["Generated"])
        height = tree.add("ShaderNodeMapRange", **{"From Min": 0.0, "From Max": horizon_height})
        tree.set(height.inputs["Value"], up.outputs["Z"])
        tree.set(sky_lit.inputs["Color"], tree.mix(height.outputs["Result"], srgb(horizon), srgb(zenith)))
    if clouds > 0.0:
        _clouds(tree, sky_lit.inputs["Color"], clouds, cloud_colour, cloud_shade, cloud_scale, cloud_cover, cloud_fade,
            cloud_flat, cloud_gain, cloud_detail)
    if sun_glow > 0.0:
        _sun_glow(tree, sky_lit.inputs["Color"], sun_glow, sun_glow_dir, sun_glow_colour, sun_glow_size)
    fill_bg = tree.add("ShaderNodeBackground", Color=srgb(fill), Strength=fill_strength)
    mix = tree.add("ShaderNodeMixShader")
    tree.set(mix.inputs[0], camera_ray)
    tree.set(mix.inputs[1], fill_bg.outputs[0])
    tree.set(mix.inputs[2], sky_lit.outputs[0])
    tree.links.new(mix.outputs[0], tree.nodes["World Output"].inputs["Surface"])
    tree.nodes.remove(background)
    return world


def _clouds(tree, colour_socket, amount, colour, shade, scale, cover_range=(0.45, 0.6), fade=(0.005, 0.06), flat=1.0,
        gain=1.0, detail=4.0):
    """Puts clouds over whatever feeds `colour_socket`. Each view direction is projected onto
    a flat layer above the camera (x / z, y / z), so clouds shrink and bunch up towards the
    horizon like real ones."""
    sky = colour_socket.links[0].from_socket if colour_socket.is_linked else colour_socket.default_value[:]
    up = tree.add("ShaderNodeSeparateXYZ")
    tree.set(up.inputs[0], tree.add("ShaderNodeTexCoord").outputs["Generated"])
    lift = tree.math("MAXIMUM", up.outputs["Z"], 0.03)
    if flat != 1.0:
        lift = tree.math("POWER", lift, flat)
    layer = tree.add("ShaderNodeCombineXYZ")
    tree.set(layer.inputs["X"], tree.math("DIVIDE", up.outputs["X"], lift))
    tree.set(layer.inputs["Y"], tree.math("DIVIDE", up.outputs["Y"], lift))
    puff = _noise(tree, scale, detail, layer.outputs["Vector"], 0.5)
    cover = tree.add("ShaderNodeMapRange", **{"From Min": cover_range[0], "From Max": cover_range[1],
        "_interpolation_type": "SMOOTHSTEP"})
    tree.set(cover.inputs["Value"], puff)
    near = tree.add("ShaderNodeMapRange", **{"From Min": fade[0], "From Max": fade[1], "_interpolation_type": "SMOOTHSTEP"})
    tree.set(near.inputs["Value"], up.outputs["Z"])
    mask = tree.math("MULTIPLY", tree.math("MULTIPLY", cover.outputs["Result"], near.outputs["Result"]), amount)
    # Darker undersides where the puff is thin.
    body = tree.add("ShaderNodeMapRange", **{"From Min": cover_range[0], "From Max": cover_range[1] + 0.06})
    tree.set(body.inputs["Value"], puff)
    tone = tree.mix(body.outputs["Result"], srgb(shade), srgb(colour))
    if gain != 1.0:
        scaled = tree.add("ShaderNodeVectorMath", _operation="SCALE", Scale=gain)
        tree.set(scaled.inputs[0], tone)
        tone = scaled.outputs["Vector"]
    tree.set(colour_socket, tree.mix(mask, sky, tone))


def _sun_glow(tree, colour_socket, strength, direction, colour, size):
    """Adds a halo and a small core around `direction` to whatever feeds `colour_socket`."""
    sky = colour_socket.links[0].from_socket if colour_socket.is_linked else colour_socket.default_value[:]
    toward = tree.add("ShaderNodeVectorMath", _operation="DOT_PRODUCT")
    tree.set(toward.inputs[0], tree.add("ShaderNodeTexCoord").outputs["Generated"])
    tree.set(toward.inputs[1], Vector(direction).normalized())
    near = tree.math("MAXIMUM", toward.outputs["Value"], 0.0)
    total = None
    # Halo, then a core a tenth of its size; the power falls to 1/e at the given angle.
    for share, angle in ((1.0, size * 0.5), (6.0, size * 0.05)):
        falloff = tree.math("POWER", near, 1.0 / (1.0 - math.cos(math.radians(angle))))
        part = tree.math("MULTIPLY", falloff, strength * share)
        total = part if total is None else tree.math("ADD", total, part)
    lift = tree.add("ShaderNodeVectorMath", _operation="SCALE")
    tree.set(lift.inputs[0], srgb(colour)[:3])
    tree.set(lift.inputs["Scale"], total)
    add = tree.add("ShaderNodeVectorMath", _operation="ADD")
    tree.set(add.inputs[0], sky if isinstance(sky, bpy.types.NodeSocket) else sky[:3])
    tree.set(add.inputs[1], lift.outputs["Vector"])
    tree.set(colour_socket, add.outputs["Vector"])


def sun(name, elevation, rotation, strength=4.0, colour="FFC98A", angle=1.5):
    """Sun lamp shining from azimuth `rotation` (radians from +y towards -x, like the Nishita
    sky's sun_rotation) at `elevation` above the horizon."""
    light = bpy.data.lights.new(name, "SUN")
    light.energy = strength
    light.color = srgb(colour)[:3]
    light.angle = math.radians(angle)
    obj = link(bpy.data.objects.new(name, light))
    # A sun lamp shines down its -z; tip it from straight down to `elevation`, then turn it.
    obj.rotation_euler = (math.pi * 0.5 - elevation, 0.0, rotation + math.pi)
    return obj


def light_only(light_obj, objects, name=None):
    """Light linking: `light_obj` lights only `objects`."""
    group = bpy.data.collections.new(name or light_obj.name + "_receivers")
    for obj in objects:
        group.objects.link(obj)
    light_obj.light_linking.receiver_collection = group
    return group


def area_light(name, location, target, size, power, colour="FFE3C0", parent=None, spread=180.0):
    light = bpy.data.lights.new(name, "AREA")
    light.energy = power
    light.size = size
    light.spread = math.radians(spread)
    light.color = srgb(colour)[:3]
    obj = link(bpy.data.objects.new(name, light), parent)
    obj.location = location
    look_at(obj, target)
    return obj


def look_at(obj, target):
    # Target in the same frame as obj.location (its parent's, or the world).
    direction = Vector(target) - obj.location
    obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


def camera(name, location, target, vertical_fov_deg):
    data = bpy.data.cameras.new(name)
    data.sensor_fit = "VERTICAL"
    data.angle_y = math.radians(vertical_fov_deg)
    data.clip_start = 0.05
    data.clip_end = 400.0
    obj = link(bpy.data.objects.new(name, data))
    obj.location = location
    look_at(obj, target)
    bpy.context.scene.camera = obj
    return obj


def haze(name, centre, size, density=0.01, colour="FFE8CC", anisotropy=0.5, parent=None):
    """Box of thin volume so sun light shows as shafts."""
    made, tree, bsdf, out = shader(name)
    tree.nodes.remove(bsdf)
    volume = tree.add("ShaderNodeVolumePrincipled", Density=density, Anisotropy=anisotropy, Color=srgb(colour))
    tree.links.new(volume.outputs[0], out.inputs["Volume"])
    return box(name, centre, size, made, parent)


def light_shaft(name, corner, edge_u, edge_v, travel, length, colour="FFC890", strength=0.1, parent=None,
        streaks=0.5, soft=0.2):
    """Glowing volume swept from a rectangular opening (`corner` plus two edge vectors) along
    the light's `travel` direction, fading over `length` and softly towards its sides. It
    only emits, so it renders without the noise of a scattering volume and reads as sun
    shafts in dusty air. `soft` is the share of the opening that fades at each side."""
    travel = Vector(travel).normalized()
    o, u, v = Vector(corner), Vector(edge_u), Vector(edge_v)
    near = [o, o + u, o + u + v, o + v]
    far = [c + travel * length for c in near]
    faces = [(0, 1, 2, 3), (7, 6, 5, 4)] + [(k, 4 + k, 4 + (k + 1) % 4, (k + 1) % 4) for k in range(4)]
    obj = mesh_object(name, near + far, faces, None, parent)
    if Vector(u.cross(v)).dot(travel) > 0.0:
        obj.data.flip_normals()
    made, tree, bsdf, out = shader(name)
    tree.nodes.remove(bsdf)
    coords = tree.add("ShaderNodeTexCoord").outputs["Object"]
    offset = tree.add("ShaderNodeVectorMath", _operation="SUBTRACT")
    tree.set(offset.inputs[0], coords)
    tree.set(offset.inputs[1], o)
    # Rows of the inverse of [u v travel] give each point's spot in the opening and its run.
    rows = Matrix((u, v, travel)).transposed().inverted()
    spot = []
    for row in rows:
        dot = tree.add("ShaderNodeVectorMath", _operation="DOT_PRODUCT")
        tree.set(dot.inputs[0], offset.outputs["Vector"])
        tree.set(dot.inputs[1], Vector(row))
        spot.append(dot.outputs["Value"])
    a, b, run = spot
    edge = None
    for along in (a, b):
        side = tree.math("MINIMUM", along, tree.math("SUBTRACT", 1.0, along))
        ramp = tree.add("ShaderNodeMapRange", **{"From Min": 0.0, "From Max": soft, "_interpolation_type": "SMOOTHSTEP"})
        tree.set(ramp.inputs["Value"], side)
        edge = ramp.outputs["Result"] if edge is None else tree.math("MULTIPLY", edge, ramp.outputs["Result"])
    fade = tree.math("POWER", tree.math("SUBTRACT", 1.0, tree.math("DIVIDE", run, length), True), 1.6)
    # Soft streaks running along the light.
    stretch = tree.add("ShaderNodeVectorMath", _operation="CROSS_PRODUCT")
    tree.set(stretch.inputs[0], coords)
    tree.set(stretch.inputs[1], travel)
    streak = _noise(tree, 1.2, 2.0, stretch.outputs["Vector"])
    streak = tree.math("MAXIMUM", tree.math("ADD", tree.math("MULTIPLY", tree.math("SUBTRACT", streak, 0.5),
        streaks * 2.0), 1.0), 0.0)
    glow = tree.math("MULTIPLY", tree.math("MULTIPLY", fade, edge), tree.math("MULTIPLY", streak, strength))
    volume = tree.add("ShaderNodeVolumePrincipled", Density=0.0, **{"Emission Color": srgb(colour)})
    tree.set(volume.inputs["Emission Strength"], glow)
    tree.links.new(volume.outputs[0], out.inputs["Volume"])
    obj.data.materials.append(made)
    obj.visible_shadow = False
    obj.visible_diffuse = False
    obj.visible_glossy = False
    return obj


def render_settings(width, height, samples, threads=0, exposure=0.0, look="AgX - Medium High Contrast"):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_adaptive_sampling = True
    scene.cycles.adaptive_threshold = 0.02
    # Builds without OpenImageDenoise have no denoiser to pick.
    try:
        scene.cycles.denoiser = "OPENIMAGEDENOISE"
        scene.cycles.denoising_input_passes = "RGB_ALBEDO_NORMAL"
        scene.cycles.use_denoising = True
    except TypeError:
        scene.cycles.use_denoising = False
        print("set_kit: no OpenImageDenoise in this Blender, rendering without a denoiser")
    scene.cycles.max_bounces = 8
    scene.cycles.diffuse_bounces = 4
    scene.cycles.glossy_bounces = 3
    scene.cycles.transmission_bounces = 4
    scene.cycles.volume_bounces = 1
    scene.cycles.transparent_max_bounces = 16
    scene.cycles.sample_clamp_indirect = 8.0
    scene.cycles.blur_glossy = 1.0
    scene.cycles.volume_step_rate = 4.0
    scene.cycles.filter_width = 1.8
    if threads > 0:
        scene.render.threads_mode = "FIXED"
        scene.render.threads = threads
    scene.render.resolution_x = width
    scene.render.resolution_y = height
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = look
    scene.view_settings.exposure = exposure
    return scene


def glow(strength=0.35, threshold=0.9, size=7):
    """Soft fog glow on the bright parts, through the compositor."""
    scene = bpy.context.scene
    scene.use_nodes = True
    tree = scene.node_tree
    layers = tree.nodes.get("Render Layers") or tree.nodes.new("CompositorNodeRLayers")
    composite = tree.nodes.get("Composite") or tree.nodes.new("CompositorNodeComposite")
    node = tree.nodes.new("CompositorNodeGlare")
    node.glare_type = "FOG_GLOW"
    node.quality = "HIGH"
    node.threshold = threshold
    node.size = size
    node.mix = strength - 1.0
    tree.links.new(layers.outputs["Image"], node.inputs["Image"])
    tree.links.new(node.outputs["Image"], composite.inputs["Image"])
    return node


def grade(source, shadows=(0.98, 0.99, 1.03), highlights=(1.05, 1.0, 0.94), vignette=0.25):
    """Cool shadows, warm highlights and a soft dark vignette after `source` (a compositor
    node), feeding the composite. `shadows` and `highlights` are lift and gain, 1 = unchanged."""
    tree = bpy.context.scene.node_tree
    composite = tree.nodes.get("Composite")
    balance = tree.nodes.new("CompositorNodeColorBalance")
    balance.correction_method = "LIFT_GAMMA_GAIN"
    balance.lift = shadows
    balance.gain = highlights
    tree.links.new(source.outputs["Image"], balance.inputs["Image"])
    mask = tree.nodes.new("CompositorNodeEllipseMask")
    mask.width = 1.15
    mask.height = 1.25
    blur = tree.nodes.new("CompositorNodeBlur")
    blur.filter_type = "GAUSS"
    blur.use_relative = True
    blur.factor_x = 25.0
    blur.factor_y = 25.0
    tree.links.new(mask.outputs["Mask"], blur.inputs["Image"])
    shade = tree.nodes.new("CompositorNodeMapRange")
    shade.inputs["To Min"].default_value = 1.0 - vignette
    tree.links.new(blur.outputs["Image"], shade.inputs["Value"])
    darken = tree.nodes.new("CompositorNodeMixRGB")
    darken.blend_type = "MULTIPLY"
    tree.links.new(balance.outputs["Image"], darken.inputs[1])
    tree.links.new(shade.outputs["Value"], darken.inputs[2])
    tree.links.new(darken.outputs["Image"], composite.inputs["Image"])


def distance_haze(source, colour="C9D4E0", start=30.0, depth=600.0, strength=0.6, cap=1.0):
    """Blends far things towards `colour` by the mist pass, after `source` (a compositor
    node). The mist is capped at `cap`, so the sky (mist 1) gets no more haze than the far
    ground. Returns the blend node."""
    scene = bpy.context.scene
    scene.view_layers[0].use_pass_mist = True
    scene.world.mist_settings.start = start
    scene.world.mist_settings.depth = depth
    scene.world.mist_settings.falloff = "LINEAR"
    tree = scene.node_tree
    layers = tree.nodes.get("Render Layers")
    amount = tree.nodes.new("CompositorNodeMath")
    amount.operation = "MULTIPLY"
    amount.inputs[1].default_value = strength
    capped = tree.nodes.new("CompositorNodeMath")
    capped.operation = "MINIMUM"
    capped.inputs[1].default_value = cap
    tree.links.new(layers.outputs["Mist"], capped.inputs[0])
    tree.links.new(capped.outputs[0], amount.inputs[0])
    blend = tree.nodes.new("CompositorNodeMixRGB")
    blend.inputs[2].default_value = srgb(colour)
    tree.links.new(amount.outputs[0], blend.inputs[0])
    tree.links.new(source.outputs["Image"], blend.inputs[1])
    return blend


def render(path, quality=92):
    scene = bpy.context.scene
    scene.render.filepath = path
    fmt = "JPEG" if path.lower().endswith((".jpg", ".jpeg")) else "PNG"
    scene.render.image_settings.file_format = fmt
    scene.render.image_settings.color_mode = "RGB"
    if fmt == "JPEG":
        scene.render.image_settings.quality = quality
    bpy.ops.render.render(write_still=True)
