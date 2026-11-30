extends RefCounted

const Kit := preload("res://art/kit/service_kit.gd")


static func build(parent: Node3D, enamel: Color) -> Node3D:
	var model := Node3D.new()
	model.name = "MiniElectric"
	parent.add_child(model)
	var art := Kit.Builder.new()
	art.box(Vector3(0, -0.03, -0.40), Vector3(0.60, 0.30, 0.47), enamel, 0.041)
	art.box(Vector3(0, -0.155, 0.08), Vector3(0.65, 0.058, 0.58), Kit.MAST, 0.017)
	art.box(Vector3(0, -0.07, 0.07), Vector3(0.70, 0.20, 0.61), enamel, Kit.HEAVY)
	# Side cheeks leave a tunnel for the centred rear steering wheel.
	art.box(Vector3(0, 0.06, 0.49), Vector3(0.76, 0.23, 0.34), enamel, 0.067)
	for side: float in [-1.0, 1.0]:
		art.box(Vector3(side * 0.293, -0.078, 0.515), Vector3(0.17, 0.14, 0.285), enamel, 0.048)
		art.box(Vector3(side * 0.355, -0.067, -0.14), Vector3(0.12, 0.06, 0.25), Kit.MAST, Kit.LIGHT)
		for segment: int in range(-1, 2):
			var arc := Basis(Vector3.RIGHT, segment * PI / 6.0)
			var at := Vector3(side * 0.38, -0.058, -0.49) + arc.y * 0.25
			art.box(at, Vector3(0.165, 0.041, 0.136), enamel, 0.015, arc)
		for step: int in 3:
			art.box(Vector3(side * 0.36, -0.033, -0.21 + step * 0.064),
				Vector3(0.089, 0.009, 0.018), Kit.STEEL, 0.004)
		art.box(Vector3(side * 0.32, 0.271, 0.24), Vector3(0.022, 0.139, 0.27), Kit.MAST, 0.022)
		art.box(Vector3(side * 0.334, 0.271, 0.295), Vector3(0.012, 0.058, 0.054), Kit.STEEL, 0.008)
		art.box(Vector3(side * 0.24, 0.115, 0.66), Vector3(0.094, 0.038, 0.012), Kit.TIP)
		for vent: int in 5:
			art.box(Vector3(side * 0.375, 0.04 + vent * 0.024, 0.525),
				Vector3(0.013, 0.009, 0.10), Kit.MAST, 0.004)
		_post(art, Vector3(side * 0.36, 0.078, -0.51), Vector3(side * 0.36, 1.44, -0.463), Kit.MAST)
		_post(art, Vector3(side * 0.36, 0.08, 0.585), Vector3(side * 0.36, 1.44, 0.466), Kit.MAST)
		for y: float in [0.08, 1.37]:
			var z := -0.505 if y < 1.0 else -0.466
			art.box(Vector3(side * 0.36, y, z), Vector3(0.092, 0.084, 0.103), enamel, 0.016)
	art.box(Vector3(0, 0.169, 0.657), Vector3(0.25, 0.042, 0.028), Kit.MAST, 0.008)
	# Lift-off battery lid under the seat and a recessed footwell.
	art.box(Vector3(0, 0.193, 0.275), Vector3(0.66, 0.39, 0.57), Kit.INK_DEEP, 0.044)
	art.box(Vector3(0, 0.382, 0.27), Vector3(0.67, 0.049, 0.57), Kit.MAST, 0.018)
	art.box(Vector3(0, 0.225, -0.25), Vector3(0.59, 0.048, 0.50), Kit.MAST, 0.015)
	art.box(Vector3(0, 0.421, 0.17), Vector3(0.44, 0.10, 0.43), Kit.SEAT, 0.032)
	art.box(Vector3(0, 0.626, 0.385), Vector3(0.42, 0.36, 0.085), Kit.SEAT,
		0.034, Basis(Vector3.RIGHT, -0.12))
	art.box(Vector3(0, 0.633, 0.332), Vector3(0.29, 0.26, 0.039), Kit.SEAT.lightened(0.045),
		0.018, Basis(Vector3.RIGHT, -0.12))
	art.box(Vector3(0, 0.37, -0.525), Vector3(0.63, 0.24, 0.18), Kit.MAST, 0.024)
	var column := Basis(Vector3.RIGHT, 0.90)
	art.cylinder(Vector3(0, 0.52, -0.51), 0.027, 0.21, Kit.MAST, 0.0, column, 8)
	var wheel := TorusMesh.new()
	wheel.inner_radius = 0.12
	wheel.outer_radius = 0.151
	wheel.rings = 20
	wheel.ring_segments = 6
	art.add(wheel, Transform3D(column, Vector3(0, 0.59, -0.49)), Kit.SEAT)
	for x: float in [0.245, 0.304]:
		art.cylinder(Vector3(x, 0.54, -0.555), 0.010, 0.14, Kit.STEEL, 0.0, Basis.IDENTITY, 8)
		art.cylinder(Vector3(x, 0.621, -0.555), 0.017, 0.034, Kit.SEAT, 0.0, Basis.IDENTITY, 8)
	for z: float in [-0.49, 0.46]:
		art.box(Vector3(0, 1.44, z), Vector3(0.8, 0.085, 0.13), enamel, 0.038)
	for x: float in [-0.36, 0.36]:
		art.box(Vector3(x, 1.44, -0.015), Vector3(0.076, 0.082, 0.96), enamel, 0.033)
	for z: float in [-0.25, 0.0, 0.25]:
		art.box(Vector3(0, 1.443, z), Vector3(0.70, 0.049, 0.075), Kit.MAST, 0.016)
	art.box(Vector3(0, 1.405, -0.552), Vector3(0.131, 0.073, 0.046), Kit.MAST, 0.016)
	art.box(Vector3(0, 1.404, -0.576), Vector3(0.102, 0.046, 0.012), Kit.IVORY, 0.007)
	art.cylinder(Vector3(0.25, 1.498, 0.455), 0.038, 0.058, Kit.TIP)
	art.build(model, "Body")
	return model


static func _post(art: Kit.Builder, base: Vector3, tip: Vector3, colour: Color) -> void:
	var along := tip - base
	var turn := Basis(Quaternion(Vector3.UP, along.normalized()))
	art.box((base + tip) * 0.5, Vector3(0.063, along.length(), 0.082), colour, 0.021, turn)
