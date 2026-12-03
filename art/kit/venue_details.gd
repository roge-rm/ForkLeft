extends RefCounted

const Kit := preload("res://art/kit/service_kit.gd")
const Pieces := preload("res://art/kit/pieces.gd")
const Timber := preload("res://art/kit/timber.gd")
const Venues := preload("res://scripts/venue_catalogue.gd")

const GALVANISED := Color("a8b0b3")
const RUBBER := Color("4f5451")
const COLD_PANEL := Color("d3dedb")
const COLD_SEAM := Color("9ab2b6")
const FILTER := Color("62787a")
const FACE := Basis(Vector3.RIGHT, PI * 0.5)
const CROSSWISE := Basis(Vector3.FORWARD, PI * 0.5)


static func build(site: Node3D, venue: String, paint: Kit.Builder, accent: Color) -> void:
	var art := Kit.Builder.new()
	match venue:
		Venues.PINE:
			_produce(art, paint, accent)
		Venues.RIVERBEND:
			_lumber(art, paint, accent)
		Venues.NORTHLINE:
			_freezer(art, accent)
		Venues.FOUNDRY:
			_foundry(site, art, paint)
		Venues.GRANITE:
			_gantry(art, paint, accent)
		Venues.MERIDIAN:
			_bottling(art, paint, accent)
		Venues.REDSTONE:
			_steel(art, paint, accent)
		_:
			return
	art.build(site, "VenueDetails")


static func _produce(art: Kit.Builder, paint: Kit.Builder, accent: Color) -> void:
	var cooler_panel := Color("a4b7a8")
	var van_panel := Color("bcb196")
	art.box(Vector3(0, 1.99, -15.78), Vector3(21.77, 2.71, 0.08), cooler_panel)
	art.box(Vector3(0, 3.38, -15.731), Vector3(21.73, 0.078, 0.05), accent)
	art.box(Vector3(0, 2.12, 15.765), Vector3(21.77, 2.95, 0.078), van_panel)
	art.box(Vector3(0, 3.56, 15.714), Vector3(21.73, 0.075, 0.039), Color("91836d"))
	for bay: int in 3:
		var x := (bay - 1) * 6.15
		# The cooler and van ends face each other across the crossing.
		var cooler := Vector3(x, 1.43, -14.83)
		art.box(Vector3(x, 1.96, -15.72), Vector3(5.31, 2.62, 0.043), COLD_PANEL)
		art.box(Vector3(x, 1.90, 15.722), Vector3(4.38, 2.86, 0.066), van_panel.lightened(0.16))
		art.box(Vector3(x, 4.42, -15.69), Vector3(5.16, 0.29, 0.24), COLD_PANEL, Kit.LIGHT)
		for louvre: int in 5:
			art.box(Vector3(x, 4.316 + louvre * 0.052, -15.556), Vector3(4.88, 0.029, 0.035), FILTER)
		for side: float in [-1.0, 1.0]:
			art.box(cooler + Vector3(side * 2.30, 0, 0.02), Vector3(0.14, 2.74, 0.12), GALVANISED)
			var jamb := Vector3(x + side * 1.87, 1.43, 15.60)
			art.box(jamb, Vector3(0.16, 2.86, 0.14), RUBBER)
			art.box(jamb + Vector3(0, -1.20, -0.13), Vector3(0.24, 0.21, 0.19), Kit.MAST, Kit.LIGHT)
		var control := cooler + Vector3(2.51, 0.02, 0.05)
		art.box(control, Vector3(0.16, 0.27, 0.09), Kit.MAST, Kit.LIGHT)
		art.box(control + Vector3(0, 0.05, 0.051), Vector3(0.10, 0.075, 0.013), COLD_SEAM)
		art.box(control + Vector3(0, -0.063, 0.051), Vector3(0.058, 0.036, 0.014), accent.lightened(0.26))
		art.box(Vector3(x, 2.89, 15.55), Vector3(3.94, 0.16, 0.13), RUBBER)
		art.box(Vector3(x, 3.64, 15.61), Vector3(1.8, 0.12, 0.15), GALVANISED)
		art.box(Vector3(x, 3.57, 15.58), Vector3(1.60, 0.037, 0.09), Kit.IVORY)
		paint.box(Vector3(x, 0.009, 15.19), Vector3(3.58, 0.004, 0.29), Kit.STEEL)
		var scuff := Color("958f79")
		for offset: float in [-1.24, 1.24]:
			paint.stripe(Vector3(x + offset, 0.008, 14.91), Vector3(x + offset, 0.008, 12.63), 0.072, scuff, 0.003)


static func _lumber(art: Kit.Builder, paint: Kit.Builder, accent: Color) -> void:
	var slope := deg_to_rad(11.0)
	for side: float in [-1.0, 1.0]:
		art.box(Vector3(side * 2.72, 5.13, 0), Vector3(5.55, 0.16, 26.82),
			Color("84847a"), 0.0, Basis(Vector3.BACK, -side * slope))
		art.box(Vector3(side * 5.45, 4.54, 0), Vector3(0.16, 0.18, 26.88), accent.darkened(0.18))
		# Reserve stock is visible through the fence at the covered pickup lane.
		for row: int in 3:
			var at := Vector3(side * 13.55, -0.22, 3.1 + row * 3.22)
			art.box(at + Vector3.UP * 0.19, Vector3(3.46, 0.38, 2.76), Kit.CONCRETE.darkened(0.19))
			for layer: int in range(2 + row % 2):
				var layer_y := 0.40 + layer * 0.36
				Timber.bundle(art, at + Vector3.UP * layer_y, Vector2(3.36, 1.30), 0.31)
				if row != 1:
					Timber.bundle(art, at + Vector3(0.05, layer_y, 1.34), Vector2(3.15, 1.23), 0.31)
		for z: float in [-12.0, 0.0, 11.8]:
			art.box(Vector3(side * 4.33, 3.10, z), Vector3(0.36, 0.075, 0.38), Kit.STEEL)
		paint.stripe(Vector3(side * 3.82, 0.009, -11.83), Vector3(side * 3.82, 0.009, 11.75), 0.057, Color("d8c191"), 0.003)
	art.box(Vector3(0, 5.68, 0), Vector3(0.24, 0.10, 26.90), accent.darkened(0.14))
	for z: float in [-27.0, -13.8, 3.6, 15.8, 27.0, 35.3]:
		_tree_group(art, Vector3(-26, -0.30, z), 6.7 + 1.2 * sin(z))
		_tree_group(art, Vector3(32, -0.30, z + 2.5), 7.0 + 1.6 * cos(z))
	for x: float in [-17.0, -10.2, 10.4, 18.8]:
		_tree_group(art, Vector3(x, -0.30, 40.1), 6.7 + 0.9 * sin(x))
		_tree_group(art, Vector3(x + 1.9, -0.30, -39.0), 6.9 + 1.1 * cos(x))
	for z: float in [-9.4, -3.1, 3.1, 9.4]:
		art.box(Vector3(0, 4.42, z), Vector3(2.30, 0.10, 0.22), Kit.MAST)
		art.box(Vector3(0, 4.36, z), Vector3(2.16, 0.03, 0.15), Kit.IVORY)
	for z: float in [-2.78, 1.28]:
		paint.box(Vector3(6.95, 0.009, z), Vector3(0.60, 0.004, 0.23), Color("a38c67"))


static func _tree_group(art: Kit.Builder, at: Vector3, height: float) -> void:
	var leaf := SphereMesh.new()
	leaf.radius = 1.0
	leaf.height = 2.0
	leaf.radial_segments = 7
	leaf.rings = 4
	for index: int in 3:
		var h := height * (0.78 + index * 0.11)
		var root := at + Vector3((index - 1) * 2.2, 0, sin(index * 3.8) * 1.4)
		art.cylinder(root + Vector3.UP * h * 0.26, 0.115, h * 0.52, Color("655e51"),
			0.0, Basis.IDENTITY, 6)
		var crown := Basis.from_scale(Vector3(h * 0.26, h * 0.35, h * 0.26))
		art.add(leaf, Transform3D(crown, root + Vector3.UP * h * 0.65), Color("647059").lightened(index * 0.03))


static func _freezer(art: Kit.Builder, accent: Color) -> void:
	# Joints and pipework sit behind the racks, clear of their frames and load faces.
	for panel: int in 14:
		var x := -10.12 + panel * 1.55
		art.box(Vector3(x, 3.15, -15.779), Vector3(1.52, 4.30, 0.075), COLD_PANEL)
		art.box(Vector3(x + 0.767, 3.12, -15.728), Vector3(0.028, 4.24, 0.030), COLD_SEAM)
	for y: float in [1.10, 2.21, 4.95]:
		art.box(Vector3(0, y, -15.65), Vector3(21.62, 0.076, 0.15), COLD_SEAM, Kit.LIGHT)
	for y: float in [5.25, 5.57]:
		art.cylinder(Vector3(0, y, -15.35), 0.082, 21.2, GALVANISED, 0.0, CROSSWISE)
		for x: float in [-8.6, -4.8, -0.8, 3.4, 7.1]:
			art.cylinder(Vector3(x, y, -15.35), 0.106, 0.086, accent, 0.0, CROSSWISE)
			art.box(Vector3(x, y, -15.57), Vector3(0.073, 0.106, 0.32), FILTER)
	for x: float in [-9.40, 0.26, 9.4]:
		art.cylinder(Vector3(x, 3.47, -15.44), 0.059, 3.76, GALVANISED)
		art.box(Vector3(x, 1.54, -15.48), Vector3(0.42, 0.37, 0.25), accent, Kit.LIGHT)
		art.box(Vector3(x, 1.57, -15.344), Vector3(0.26, 0.17, 0.025), FILTER)
	for x: float in [-8.6, 8.6]:
		for z: float in [-14.25, -12.6]:
			for offset: float in [-0.64, 0.64]:
				var fan := Vector3(x + offset, 5.48, z + 0.391)
				art.cylinder(fan, 0.073, 0.008, GALVANISED, 0.0, FACE)
				for rib: float in [-0.099, -0.033, 0.033, 0.099]:
					art.box(fan + Vector3(0, rib, 0.006), Vector3(0.28, 0.018, 0.009), COLD_SEAM)


static func _foundry(site: Node3D, art: Kit.Builder, paint: Kit.Builder) -> void:
	for index: int in Venues.TRAILERS.size():
		var spec: Vector3 = Venues.TRAILERS[index]
		var mouth := Venues.TRAILER_MOUTH
		for side: float in [-1.0, 1.0]:
			var edge := spec.x + side * (spec.y * 0.5 + 0.13)
			art.box(Vector3(edge, spec.z * 0.5, mouth + 0.24), Vector3(0.23, spec.z, 0.19), RUBBER, Kit.LIGHT)
			art.box(Vector3(edge + side * 0.31, 2.42, mouth + 0.20), Vector3(0.17, 0.29, 0.10), Kit.MAST)
			art.box(Vector3(edge + side * 0.31, 2.47, mouth + 0.26), Vector3(0.07, 0.07, 0.02),
				Color("7ea079") if index == 0 else Color("bb7a5d"))
			var sidewall := spec.x + side * (spec.y * 0.5 - 0.013)
			for z: float in [-14.2, -12.4, -10.6, -8.8]:
				art.box(Vector3(sidewall, spec.z * 0.5, z), Vector3(0.024, spec.z - 0.12, 0.070), GALVANISED)
			art.box(Vector3(sidewall, 0.64, -11.08), Vector3(0.020, 0.155, 7.88), Kit.STEEL)
			for z: float in [-13.8, -12.6, -11.4, -10.2, -9.0, -7.8]:
				art.box(Vector3(sidewall - side * 0.018, 0.64, z), Vector3(0.008, 0.045, 0.24), Kit.MAST)
			var tread := spec.x + side * minf(0.52, spec.y * 0.28)
			paint.stripe(Vector3(tread, 0.006, -6.54), Vector3(tread, 0.006, -3.4), 0.091, Color("86827a"), 0.003)
		art.box(Vector3(spec.x, spec.z + 0.06, mouth + 0.24), Vector3(spec.y + 0.48, 0.13, 0.19), RUBBER)
	var desk := Venues.FOUNDRY_DESK
	art.box(desk + Vector3(-0.29, 1.16, -0.02), Vector3(0.43, 0.065, 0.28), Kit.MAST, Kit.LIGHT)
	art.box(desk + Vector3(-0.31, 1.27, 0.06), Vector3(0.25, 0.17, 0.12), Kit.STEEL, Kit.LIGHT)
	art.box(desk + Vector3(-0.31, 1.26, -0.009), Vector3(0.18, 0.10, 0.025), Color("8da6a6"))
	art.box(desk + Vector3(0.72, 1.19, 0.27), Vector3(0.14, 0.13, 0.14), Kit.MAST)
	art.cylinder(desk + Vector3(0.72, 1.45, 0.27), 0.023, 0.48, Kit.STEEL)
	art.box(desk + Vector3(0.72, 1.68, 0.26), Vector3(0.24, 0.09, 0.20), Kit.MAST, Kit.LIGHT)
	art.box(desk + Vector3(0.72, 1.62, 0.26), Vector3(0.18, 0.022, 0.15), Kit.IVORY)
	var lamp := OmniLight3D.new()
	lamp.position = desk + Vector3(0.52, 1.65, 0.19)
	lamp.light_color = Color("ffdbad")
	lamp.light_energy = 0.63
	lamp.omni_range = 3.0
	site.add_child(lamp)


static func _gantry(art: Kit.Builder, paint: Kit.Builder, accent: Color) -> void:
	for x: float in [-4.10, 4.10]:
		art.box(Vector3(x, 6.68, 0), Vector3(0.16, 0.08, 5.80), GALVANISED)
		for z: float in [-2.58, 2.58]:
			for dx: float in [-0.24, 0.24]:
				for dz: float in [-0.24, 0.24]:
					art.cylinder(Vector3(x + dx, 0.805, z + dz), 0.04, 0.045, GALVANISED, 0.0, Basis.IDENTITY, 6)
			for y: float in [0.94, 1.08, 1.22]:
				art.box(Vector3(x, y, z + signf(z) * 0.254), Vector3(0.393, 0.082, 0.012), Kit.MAST)
	var cable := Vector3(1.1, 4.4, -0.25)
	art.cylinder(cable + Vector3(0, 0.14, 0), 0.145, 0.23, Kit.MAST, 0.0, CROSSWISE)
	art.box(cable + Vector3(0, -0.18, 0), Vector3(0.115, 0.28, 0.12), Kit.TIP, Kit.LIGHT)
	art.box(cable + Vector3(0.09, -0.30, 0), Vector3(0.24, 0.092, 0.12), Kit.TIP, Kit.LIGHT)
	art.box(cable + Vector3(0.21, -0.23, 0), Vector3(0.08, 0.19, 0.12), Kit.TIP, Kit.LIGHT)
	for step: int in 15:
		art.box(Vector3(-3.77, 0.99 + step * 0.352, -2.58), Vector3(0.14, 0.039, 0.32), Kit.STEEL)
	for offset: float in [-0.16, 0.16]:
		art.box(Vector3(-3.77, 3.51, -2.58 + offset), Vector3(0.088, 5.26, 0.052), accent.darkened(0.24))
	for x: float in [-15.8, -11.5, -7.2]:
		var form := Vector3(x, 0.42, -25.5)
		for side: float in [-1.0, 1.0]:
			art.box(form + Vector3(side * 1.61, 0.15, 0), Vector3(0.12, 0.30, 1.22), RUBBER)
			art.box(form + Vector3(0, 0.11, side * 0.557), Vector3(3.17, 0.22, 0.103), Kit.STEEL)
			for offset: float in [-1.36, -0.76, -0.18, 0.48, 1.15]:
				art.box(form + Vector3(offset, 0.041, side * 0.603), Vector3(0.11, 0.128, 0.04), Kit.MAST)
		if x != -11.5:
			art.box(form + Vector3.UP * 0.067, Vector3(2.87, 0.134, 0.84), Color("9b9585"), Kit.HEAVY)
	for x: float in [-14.0, -8.0, -2.0]:
		paint.stripe(Vector3(x, 0.010, -23.85), Vector3(x + 2.5, 0.010, -23.85), 0.065, Kit.IVORY_DARK)
	art.cylinder(Vector3(-8.2, 7.47, -30.54), 0.23, 10.7, GALVANISED, 0.0, CROSSWISE)
	for x: float in [-13.8, -8.2, -2.6]:
		art.box(Vector3(x, 7.47, -31.08), Vector3(0.50, 0.50, 1.03), GALVANISED, Kit.LIGHT)


static func _bottling(art: Kit.Builder, paint: Kit.Builder, accent: Color) -> void:
	var amber := Color("af8a54")
	var guard := Color("637a77")
	_bottling_wall(art, accent, guard)
	for x: float in [-9.1, -6.4, -3.7, -1.0, 1.7, 4.4]:
		var at := Vector3(x, 1.70, 0.67)
		art.box(at + Vector3(0, -0.31, 0.20), Vector3(2.07, 0.23, 0.52), guard, Kit.LIGHT)
		for pack: int in 7:
			var bottle := at + Vector3(-0.87 + pack * 0.285, 0, 0.14)
			var tint := amber if x < -1.0 else Color("718b66")
			art.cylinder(bottle, 0.068, 0.23, tint, 0.0, Basis.IDENTITY, 10)
			art.cylinder(bottle + Vector3.UP * 0.126, 0.036, 0.075, tint)
			art.cylinder(bottle + Vector3.UP * 0.169, 0.044, 0.019, GALVANISED)
		for y: float in [1.57, 1.76]:
			art.box(Vector3(x, y, 1.07), Vector3(2.05, 0.031, 0.042), GALVANISED)
		var panel := Vector3(x + 0.52, 0.96, 1.373)
		art.box(panel, Vector3(0.31, 0.21, 0.029), Kit.MAST, Kit.LIGHT)
		art.box(panel + Vector3(0, 0.035, 0.018), Vector3(0.193, 0.060, 0.012), Color("92a69a"))
		for key: int in 3:
			art.box(panel + Vector3(-0.073 + key * 0.068, -0.056, 0.022), Vector3(0.035, 0.039, 0.015), Kit.IVORY_DARK)
	for z: float in [-0.51, 0.54]:
		art.cylinder(Vector3(-2.55, 2.57, z), 0.080, 15.6, GALVANISED, 0.0, CROSSWISE)
		for x: float in [-9.0, -6.3, -3.6, -0.9, 1.8, 4.5]:
			art.cylinder(Vector3(x, 2.57, z), 0.109, 0.073, accent, 0.0, CROSSWISE)
			art.box(Vector3(x, 2.54, z * 1.28), Vector3(0.078, 0.107, 0.36), Kit.STEEL)
	for x: float in Venues.MERIDIAN_SHELF_X:
		var at := Vector3(x, 0, Venues.MERIDIAN_SHELF_Z)
		art.box(at + Vector3.UP * 1.25, Vector3(2.8, 2.50, 0.59), guard, Kit.LIGHT)
		for y: float in [0.76, 1.56, 2.37]:
			art.box(at + Vector3(0, y, -0.30), Vector3(2.65, 0.18, 0.065), accent)
			for offset: float in [-0.89, 0.0, 0.89]:
				var case_at := at + Vector3(offset, y + 0.234, -0.29)
				art.box(case_at, Vector3(0.73, 0.26, 0.37), Kit.IVORY_DARK, Kit.LIGHT)
				art.box(case_at + Vector3(0, 0.02, -0.194), Vector3(0.28, 0.069, 0.020), accent)
	for x: float in [6.5, 11.9]:
		paint.stripe(Vector3(x, 0.014, 15.0), Vector3(x, 0.014, 18.5), 0.078, Kit.IVORY_DARK)


static func _bottling_wall(art: Kit.Builder, accent: Color, guard: Color) -> void:
	var lower := Color("a5b1a2")
	var upper := Color("d5d8ca")
	for side: float in [-1.0, 1.0]:
		art.box(Vector3(side * 13.168, 0.35, 0), Vector3(0.065, 0.70, 39.38), guard)
		art.box(Vector3(side * 13.174, 1.39, 0), Vector3(0.052, 1.38, 39.38), lower)
		art.box(Vector3(side * 13.137, 2.11, 0), Vector3(0.045, 0.080, 39.38), accent)
		art.box(Vector3(side * 13.170, 3.21, 0), Vector3(0.052, 2.16, 39.38), upper)
		for z: float in [-15.5, -9.5, -3.0, 3.0, 9.5, 15.5]:
			art.box(Vector3(side * 13.127, 1.40, z), Vector3(0.039, 1.24, 0.040), guard)
		art.cylinder(Vector3(side * 13.03, 3.97, 0), 0.063, 38.5, GALVANISED, 0.0, FACE)
		for z: float in [-14.6, -8.8, -3.0, 3.0, 8.8, 14.6]:
			art.box(Vector3(side * 13.08, 3.97, z), Vector3(0.21, 0.12, 0.15), guard)
			var vent := Vector3(side * 13.08, 3.18, z)
			art.box(vent, Vector3(0.16, 0.59, 1.68), guard, Kit.LIGHT)
			for row: int in 5:
				art.box(vent + Vector3(-side * 0.092, (row - 2) * 0.096, 0),
					Vector3(0.038, 0.031, 1.48), GALVANISED)
	for z: float in [-5.9, 0.0, 5.9]:
		var service := Vector3(-13.05, 1.78, z)
		art.box(service, Vector3(0.21, 0.56, 0.75), guard, Kit.LIGHT)
		art.box(service + Vector3(0.123, 0.04, 0.12), Vector3(0.025, 0.17, 0.34), Kit.MAST)
		art.box(service + Vector3(0.128, -0.095, -0.21), Vector3(0.025, 0.066, 0.11), Kit.ENAMEL)
		art.cylinder(service + Vector3(0.025, 1.27, 0), 0.036, 1.95, GALVANISED)


static func _steel(art: Kit.Builder, paint: Kit.Builder, accent: Color) -> void:
	_steel_horizon(art)
	var roof := Color("665950")
	var ridge := Vector3(-2.5, 5.53, -2.3)
	for side: float in [-1.0, 1.0]:
		var slope := -side * deg_to_rad(13.0)
		art.box(Vector3(ridge.x, 5.13, ridge.z + 1.67 * side), Vector3(13.96, 0.14, 3.43), roof,
			0.0, Basis(Vector3.RIGHT, -slope))
		art.box(Vector3(ridge.x, 4.76, ridge.z + 3.31 * side), Vector3(14.02, 0.14, 0.16), Kit.MAST)
		art.box(Vector3(ridge.x, 5.14, ridge.z + 2.15 * side), Vector3(13.03, 0.50, 0.10),
			accent.darkened(0.19))
		for x: float in [-7.2, -4.85, -2.5, -0.15, 2.20]:
			art.box(Vector3(x, 5.17, ridge.z + 2.22 * side), Vector3(1.86, 0.23, 0.050), FILTER)
	art.box(ridge, Vector3(14.04, 0.14, 0.24), accent.darkened(0.26))
	for x: float in [-8.64, -4.71, -0.29, 3.64]:
		art.box(Vector3(x, 1.80, 0.68), Vector3(0.089, 3.38, 0.095), Kit.STEEL)
	for x: float in [-21.0, 8.0, 21.0]:
		for z: float in [-20.0, -5.9, 7.8, 20.4]:
			paint.box(Vector3(x + 0.24, 0.007, z), Vector3(0.082, 0.004, 1.90), Color("9d8b6c"))


static func _steel_horizon(art: Kit.Builder) -> void:
	for at: Vector3 in [Vector3(-31, -0.21, -44), Vector3(37, -0.21, -41),
			Vector3(34, -0.21, -12), Vector3(39, -0.21, 8), Vector3(-33, -0.21, 23)]:
		var cladding := Color("94968a") if at.x < 0.0 else Color("838d8b")
		var height := 4.1 if at.z > -18.0 else 5.75
		art.box(at + Vector3.UP * height * 0.5, Vector3(11.2, height, 11.7), cladding, Kit.LIGHT)
		art.box(at + Vector3.UP * (height + 0.11), Vector3(11.55, 0.22, 12.0), Kit.MAST)
		art.box(at + Vector3(1.71, height + 0.43, -1.17), Vector3(3.6, 0.65, 4.8), cladding.darkened(0.18))
		for x: float in [-3.32, 0.0, 3.32]:
			art.box(at + Vector3(x, height - 0.74, 5.86), Vector3(2.64, 0.42, 0.053), FILTER)
		_tree_group(art, at + Vector3(signf(at.x) * 7.4, 0, 6.45), height + 0.80)


static func coil_cradle(art: Kit.Builder, base: Vector3, stocked: bool) -> void:
	var steel := Color("757d80")
	# The plinth carries the cradles. All visible bracing stays inside its footprint.
	for side: float in [-1.0, 1.0]:
		var pad := base + Vector3(0, 0.30, side * 0.58)
		art.box(pad, Vector3(2.94, 0.09, 0.19), Kit.MAST, Kit.LIGHT)
		for x: float in [-0.72, 0.72]:
			art.box(pad + Vector3(x, 0.18, -side * 0.19), Vector3(1.23, 0.235, 0.31), steel,
				Kit.LIGHT, Basis(Vector3.RIGHT, side * 0.56))
			art.box(pad + Vector3(x, 0.07, side * 0.20), Vector3(1.22, 0.19, 0.11), Kit.MAST)
	if not stocked:
		return
	var coil := _coil_mesh()
	for x: float in [-0.72, 0.72]:
		var at := base + Vector3(x, 0.86, 0)
		art.add(coil, Transform3D(CROSSWISE, at), steel)
		for turn: float in [0.31, 0.37, 0.43, 0.49, 0.55]:
			for side: float in [-1.0, 1.0]:
				art.ring(at + Vector3(side * 0.503, 0, 0), turn, 0.012, GALVANISED, CROSSWISE)
		for strap: float in [-0.28, 0.28]:
			art.ring(at + Vector3(strap, 0, 0), 0.603, 0.013, Kit.MAST, CROSSWISE)


static func _coil_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index: int in 24:
		var a := Vector3(cos(TAU * index / 24.0), 0, sin(TAU * index / 24.0))
		var b := Vector3(cos(TAU * (index + 1) / 24.0), 0, sin(TAU * (index + 1) / 24.0))
		var top := Vector3.UP * 0.50
		var bottom := -top
		for radius: float in [0.26, 0.60]:
			var normal := -(a + b).normalized() if radius < 0.4 else (a + b).normalized()
			Kit._quad(tool, [a * radius + top, b * radius + top, b * radius + bottom, a * radius + bottom], normal)
		for y: Vector3 in [top, bottom]:
			Kit._quad(tool, [a * 0.26 + y, b * 0.26 + y, b * 0.60 + y, a * 0.60 + y], y.normalized())
	tool.index()
	return tool.commit()
