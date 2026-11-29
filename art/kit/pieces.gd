extends RefCounted
## Floor Plan Wayfinding kit pieces: racks, pallets, cartons, walls, dock doors and yard props.
## Every piece is visual only. Callers add any collision they need separately.

const Kit := preload("res://art/kit/service_kit.gd")


## Timber pallet resting on y = 0 at `centre`. Stringers run along local Z, so the
## fork slots open towards ±Z after `basis` is applied.
static func pallet(b: Kit.Builder, centre: Vector3, size: Vector3, slot_top: float,
		basis := Basis.IDENTITY, edge := Kit.LIGHT, middle_width := 0.12, side_width := 0.10) -> void:
	var deck := 0.045
	b.box(centre + basis * Vector3(0, slot_top * 0.5, 0), Vector3(middle_width, slot_top, size.z),
		Kit.PINE_DARK, edge, basis)
	for side: float in [-1.0, 1.0]:
		var x := side * (size.x - side_width) * 0.5
		b.box(centre + basis * Vector3(x, slot_top * 0.5, 0), Vector3(side_width, slot_top, size.z),
			Kit.PINE_DARK, edge, basis)
	# Deck boards run across the stringers with narrow gaps.
	var boards := 5
	var pitch := size.z / boards
	for i: int in boards:
		var z := -size.z * 0.5 + pitch * (i + 0.5)
		b.box(centre + basis * Vector3(0, slot_top + deck * 0.5, z), Vector3(size.x, deck, pitch - 0.02),
			Kit.PINE, edge * 0.5, basis)


## 2 x 2 kraft cartons per layer on top of `base`, filling `footprint` (x, z).
static func cartons(b: Kit.Builder, base: Vector3, footprint: Vector2, height: float, layers := 1,
		basis := Basis.IDENTITY, edge := Kit.MEDIUM) -> void:
	var gap := 0.012
	var cell := Vector3(footprint.x * 0.5 - gap, height / layers - gap, footprint.y * 0.5 - gap)
	for layer: int in layers:
		var y := (height / layers) * (layer + 0.5)
		for ix: float in [-0.25, 0.25]:
			for iz: float in [-0.25, 0.25]:
				var at := base + basis * Vector3(ix * footprint.x, y, iz * footprint.y)
				b.box(at, cell, Kit.CARTON, edge, basis)
				# Ivory tape across the top and down the near side.
				b.box(at + basis * Vector3(0, cell.y * 0.5 + 0.002, 0), Vector3(0.06, 0.004, cell.z + 0.004),
					Kit.TAPE, 0.0, basis)


## Pallet with a carton load, used to stock racks and staging areas. Sharp edges keep it light.
static func stocked_pallet(b: Kit.Builder, centre: Vector3, basis := Basis.IDENTITY, layers := 2) -> void:
	var size := Vector3(0.84, 0.0, 1.0)
	pallet(b, centre, size, 0.11, basis, 0.0, 0.09, 0.08)
	cartons(b, centre + basis * Vector3(0, 0.155, 0), Vector2(0.80, 0.94), 0.26 * layers, layers, basis, 0.0)


## Back-to-back ink-blue pallet racking that fills a box of `size` centred on `centre`.
## The long side runs along Z. `aisle` is -1 or 1 for the side facing the main aisle.
## `levels` lists beam heights; stock sits on the floor and on each beam below the top.
## Bay numbers are stencilled on the aisle beams and repeated on the aisle floor.
static func rack_block(parent: Node3D, label: String, centre: Vector3, size: Vector3, aisle: float,
		bays: int, levels: Array[float], letter := "", first_bay := 1) -> Node3D:
	var b := Kit.Builder.new()
	var floor_y := centre.y - size.y * 0.5
	var half := size * 0.5
	var post := 0.09
	var rows_x: Array[float] = [-half.x + post * 0.5, -0.10, 0.10, half.x - post * 0.5]
	var length := size.z - post
	for i: int in bays + 1:
		var z := -length * 0.5 + length * i / bays
		var end_frame := i == 0 or i == bays
		for x: float in rows_x:
			b.box(Vector3(x, half.y, z), Vector3(post, size.y, post), Kit.INK, Kit.LIGHT)
			b.box(Vector3(x, 0.01, z), Vector3(post + 0.05, 0.02, post + 0.05), Kit.INK_DEEP, Kit.LIGHT)
		# Yellow column guards on the aisle side of every upright.
		var guard_x := aisle * (half.x - post * 0.5)
		b.box(Vector3(guard_x + aisle * 0.02, 0.2, z), Vector3(0.07, 0.4, post + 0.07), Kit.ENAMEL, Kit.LIGHT)
		if end_frame:
			# Cross bracing on the end frames of both rows.
			for row: int in 2:
				var x0: float = rows_x[row * 2]
				var x1: float = rows_x[row * 2 + 1]
				var panels := 3
				for p: int in panels:
					var y0 := 0.15 + (size.y - 0.3) * p / panels
					var y1 := 0.15 + (size.y - 0.3) * (p + 1) / panels
					var from := Vector3(x0 if p % 2 == 0 else x1, y0, z)
					var to := Vector3(x1 if p % 2 == 0 else x0, y1, z)
					var along := to - from
					var tilt := Basis(Vector3.FORWARD, atan2(along.x, along.y))
					b.box((from + to) * 0.5, Vector3(0.04, along.length(), 0.035), Kit.INK_LIGHT, Kit.LIGHT, tilt)
	# Beams and stock.
	var bay_length := length / bays
	var beam := 0.13
	for level: float in levels:
		for x: float in rows_x:
			for bay: int in bays:
				var z := -length * 0.5 + bay_length * (bay + 0.5)
				b.box(Vector3(x, level - beam * 0.5 + 0.045, z), Vector3(0.06, beam, bay_length - post), Kit.INK,
					Kit.LIGHT)
	var stock_levels: Array[float] = [0.0]
	for level: float in levels:
		if level < levels.back():
			stock_levels.append(level + 0.045)
	for level: float in stock_levels:
		for row: float in [-1.0, 1.0]:
			for bay: int in bays:
				for slot: float in [-0.25, 0.25]:
					var z := -length * 0.5 + bay_length * (bay + 0.5 + slot)
					if bay_length < 1.6 and slot > 0.0:
						continue
					var at := Vector3(row * half.x * 0.5, level, z if bay_length >= 1.6 else z + bay_length * 0.25)
					var layers := 2 if level == 0.0 or size.y > 2.0 else 1
					stocked_pallet(b, at, Basis(Vector3.UP, PI * 0.5), layers)
	var holder := b.build(parent, label)
	holder.position = Vector3(centre.x, floor_y, centre.z)
	var face_x := aisle * (half.x + 0.004)
	for bay: int in bays:
		var number := "%s%02d" % [letter, first_bay + bay] if letter != "" else "%02d" % (first_bay + bay)
		var bay_z := -length * 0.5 + bay_length * (bay + 0.5)
		# Ivory stencil on the aisle face of each beam.
		for level: float in levels:
			var tag := Kit.label(number, 0.1, Kit.IVORY, false, true)
			tag.position = Vector3(face_x, level - beam * 0.5 + 0.045, bay_z)
			tag.rotation.y = aisle * PI * 0.5
			holder.add_child(tag)
		# The same number on the aisle floor, read when driving towards -Z.
		if letter != "":
			var floor_tag := Kit.label(number, 0.34, Kit.IVORY, true, true)
			floor_tag.position = Vector3(aisle * (half.x + 0.5), 0.012, bay_z)
			holder.add_child(floor_tag)
	if letter != "":
		aisle_panel(holder, letter, Vector3(aisle * (half.x - 0.34), minf(size.y - 0.42, 1.78), half.z + 0.02), 0.62)
	return holder


## Ink-blue panel with an ivory border and a huge stencilled aisle letter, facing +Z.
static func aisle_panel(parent: Node3D, text: String, at: Vector3, panel := 0.6, yaw := 0.0) -> Node3D:
	var b := Kit.Builder.new()
	var size := Vector3(panel, panel * 1.15, 0.035)
	b.box(Vector3.ZERO, size, Kit.INK, Kit.LIGHT)
	var inner := size * 0.5 - Vector3(0.035, 0.035, 0)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * inner.x, 0, 0.019), Vector3(0.016, inner.y * 2.0, 0.004), Kit.IVORY)
		b.box(Vector3(0, side * inner.y, 0.019), Vector3(inner.x * 2.0 + 0.016, 0.016, 0.004), Kit.IVORY)
	var holder := b.build(parent, "Panel" + text, false)
	holder.position = at
	holder.rotation.y = yaw
	var glyph := Kit.label(text, panel * 0.95, Kit.IVORY, false, true)
	glyph.position = Vector3(0, -panel * 0.03, 0.022)
	holder.add_child(glyph)
	return holder


## Warehouse wall dressing for a wall box: warm grey face, ink-blue cap band and kick strip.
static func wall(b: Kit.Builder, centre: Vector3, size: Vector3) -> void:
	b.box(centre, size, Kit.WALL, 0.0)
	var grow := Vector3(0.02, 0, 0.02)
	b.box(Vector3(centre.x, centre.y + size.y * 0.5 - 0.18, centre.z), Vector3(size.x, 0.36, size.z) + grow,
		Kit.INK, 0.0)
	b.box(Vector3(centre.x, centre.y - size.y * 0.5 + 0.12, centre.z), Vector3(size.x, 0.24, size.z) + grow,
		Kit.INK, 0.0)
	b.box(Vector3(centre.x, centre.y - size.y * 0.5 + 1.2, centre.z), Vector3(size.x, 0.05, size.z) + grow,
		Kit.IVORY_DARK, 0.0)


## Ink-blue steel column standing against a wall face, with a yellow foot guard.
static func column(b: Kit.Builder, base: Vector3, height: float) -> void:
	b.box(base + Vector3(0, height * 0.5, 0), Vector3(0.18, height, 0.18), Kit.INK, Kit.LIGHT)
	b.box(base + Vector3(0, 0.25, 0), Vector3(0.24, 0.5, 0.24), Kit.ENAMEL, Kit.LIGHT)


## Dock door on a wall face. `base` is the floor point on the wall face, `inward`
## the floor direction into the building. Stays within 6 cm of the wall face.
static func dock_door(parent: Node3D, label: String, base: Vector3, inward: Vector3, number := "") -> Node3D:
	var b := Kit.Builder.new()
	var width := 2.6
	var height := 2.3
	# Frame and roller door in local space: X along the wall, +Z into the building.
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * (width * 0.5 + 0.08), height * 0.5, 0.03), Vector3(0.16, height, 0.06), Kit.INK, Kit.LIGHT)
		# Rubber dock bumpers either side of the opening, with yellow caps.
		b.box(Vector3(side * (width * 0.5 - 0.2), 0.35, 0.025), Vector3(0.2, 0.3, 0.05), Kit.TIRE, Kit.LIGHT)
		b.box(Vector3(side * (width * 0.5 - 0.2), 0.52, 0.025), Vector3(0.2, 0.04, 0.05), Kit.ENAMEL, 0.0)
	b.box(Vector3(0, height + 0.15, 0.03), Vector3(width + 0.32, 0.3, 0.06), Kit.INK, Kit.LIGHT)
	b.box(Vector3(0, height * 0.5 + 0.2, 0.01), Vector3(width, height - 0.4, 0.02), Kit.IVORY_DARK, 0.0)
	for slat: int in range(1, 9):
		b.box(Vector3(0, 0.4 + slat * (height - 0.4) / 9.0, 0.022), Vector3(width - 0.04, 0.014, 0.006), Kit.WALL)
	# Dock leveller plate with a yellow and ink hazard edge.
	b.box(Vector3(0, 0.006, 0.6), Vector3(width - 0.3, 0.012, 1.1), Kit.STEEL, 0.0)
	for stripe: int in 7:
		var x := -width * 0.5 + 0.35 + stripe * (width - 0.7) / 6.0
		b.box(Vector3(x, 0.014, 1.12), Vector3(0.18, 0.004, 0.1), Kit.ENAMEL, 0.0)
	var holder := b.build(parent, label, false)
	holder.position = base
	holder.rotation.y = atan2(inward.x, inward.z)
	if number != "":
		var tag := Kit.label(number, 0.3, Kit.IVORY, false, true)
		tag.position = Vector3(0, height + 0.15, 0.065)
		holder.add_child(tag)
	return holder


## Raised pickup stand: ink-blue frame under an ivory deck, filling `size` centred on `centre`.
static func pickup_stand(parent: Node3D, centre: Vector3, size: Vector3) -> Node3D:
	var b := Kit.Builder.new()
	var half := size * 0.5
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			b.box(Vector3(x * (half.x - 0.04), 0, z * (half.z - 0.04)), Vector3(0.08, size.y - 0.05, 0.08),
				Kit.INK, Kit.LIGHT)
	b.box(Vector3(0, half.y - 0.025, 0), Vector3(size.x, 0.05, size.z), Kit.IVORY, Kit.LIGHT)
	for z: float in [-1.0, 1.0]:
		b.box(Vector3(0, half.y - 0.1, z * (half.z - 0.04)), Vector3(size.x - 0.08, 0.08, 0.06), Kit.INK_LIGHT, Kit.LIGHT)
		b.box(Vector3(0, -half.y + 0.12, z * (half.z - 0.04)), Vector3(size.x - 0.08, 0.06, 0.06), Kit.INK_LIGHT, Kit.LIGHT)
	var holder := b.build(parent, "PickupStandArt")
	holder.position = centre
	return holder


# Yard pieces for outdoor courses.

## Yellow enamel bollard with an ink band, base on y = 0.
static func bollard(b: Kit.Builder, base: Vector3) -> void:
	b.cylinder(base + Vector3(0, 0.5, 0), 0.09, 1.0, Kit.ENAMEL)
	b.cylinder(base + Vector3(0, 0.78, 0), 0.093, 0.12, Kit.INK)
	b.cylinder(base + Vector3(0, 1.01, 0), 0.07, 0.03, Kit.MAST)


## Concrete jersey barrier 2 m long along local X.
static func barrier(b: Kit.Builder, base: Vector3, yaw := 0.0) -> void:
	var turn := Basis(Vector3.UP, yaw)
	b.box(base + Vector3(0, 0.15, 0), Vector3(2.0, 0.3, 0.6), Kit.IVORY_DARK, Kit.MEDIUM, turn)
	b.box(base + Vector3(0, 0.55, 0), Vector3(2.0, 0.5, 0.26), Kit.IVORY_DARK, Kit.MEDIUM, turn)
	b.box(base + Vector3(0, 0.62, 0), Vector3(1.4, 0.1, 0.27), Kit.ENAMEL, 0.0, turn)


## Mesh fence panel 2.5 m long along local X.
static func fence(b: Kit.Builder, base: Vector3, yaw := 0.0) -> void:
	var turn := Basis(Vector3.UP, yaw)
	for x: float in [-1.25, 1.25]:
		b.box(base + turn * Vector3(x, 0.9, 0), Vector3(0.06, 1.8, 0.06), Kit.INK, 0.0, turn)
	for y: float in [0.1, 0.9, 1.7]:
		b.box(base + turn * Vector3(0, y, 0), Vector3(2.5, 0.035, 0.035), Kit.INK, 0.0, turn)
	for x: int in range(-11, 12):
		b.box(base + turn * Vector3(x * 0.11, 0.9, 0), Vector3(0.008, 1.6, 0.008), Kit.INK_LIGHT, 0.0, turn)


## Shipping container 6 m long along local Z, base on y = 0.
static func container(b: Kit.Builder, base: Vector3, colour: Color = Kit.INK, yaw := 0.0) -> void:
	var turn := Basis(Vector3.UP, yaw)
	b.box(base + Vector3(0, 1.3, 0), Vector3(2.44, 2.6, 6.06), colour, Kit.MEDIUM, turn)
	for z: int in range(-13, 14):
		for side: float in [-1.0, 1.0]:
			b.box(base + turn * Vector3(side * 1.225, 1.3, z * 0.22), Vector3(0.012, 2.4, 0.06),
				colour.darkened(0.12), 0.0, turn)
	for side: float in [-1.0, 1.0]:
		b.box(base + turn * Vector3(0, 1.3, side * 3.035), Vector3(2.3, 2.45, 0.012), colour.lightened(0.08), 0.0, turn)
