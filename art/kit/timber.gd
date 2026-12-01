extends RefCounted

const Kit := preload("res://art/kit/service_kit.gd")
const TIMBER := Color("ba9260")
const END_GRAIN := Color("d4b17a")


static func bundle(art: Kit.Builder, at: Vector3, footprint: Vector2, height: float) -> void:
	var board_width := footprint.x / 4.0
	var layer := height / 5.0
	for row: int in 5:
		for board: int in 4:
			var centre := at + Vector3((board - 1.5) * board_width, (row + 0.5) * layer, 0)
			var colour := TIMBER.lightened(float((board * 3 + row) % 5) * 0.036)
			art.box(centre, Vector3(board_width - 0.008, layer - 0.005, footprint.y - 0.016), colour, 0.004)
			for sign_z: float in [-1.0, 1.0]:
				art.box(centre + Vector3.BACK * sign_z * (footprint.y * 0.5 - 0.005),
					Vector3(board_width - 0.012, layer - 0.010, 0.012), END_GRAIN.darkened(float(row % 3) * 0.056))
	for x: float in [-0.33, 0.33]:
		art.box(at + Vector3(x * footprint.x, height, 0), Vector3(0.044, 0.012, footprint.y + 0.01), Kit.MAST)
		for z: float in [-0.5, 0.5]:
			art.box(at + Vector3(x * footprint.x, height * 0.5, z * footprint.y),
				Vector3(0.044, height, 0.018), Kit.MAST)

