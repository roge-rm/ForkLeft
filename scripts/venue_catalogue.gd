extends RefCounted

const Contracts := preload("res://scripts/contracts.gd")

const PINE := "pine"
const RIVERBEND := "riverbend"
const NORTHLINE := "northline"
const FOUNDRY := "foundry"
const GRANITE := "granite"
const MERIDIAN := "meridian"
const REDSTONE := "redstone"
const PORT_MASON := "port_mason"
const WIDTH := 22.0
const DEPTH := 32.0
const PINE_CROSSING := Rect2(-6.8, 0.3, 13.6, 1.4)
const AIRLOCK_DOORS := [Vector2(-2.30, -2.80), Vector2(1.10, 1.80)]
const AIRLOCK_WIDTH := 4.20
const FOUNDRY_CHECK_IN := Rect2(7.40, 5.5, 2.8, 2.3)
const FOUNDRY_DESK := Vector3(9.0, 0, 9.15)
# Trailer centre, clear width and clear height. Both open onto the cross-dock.
const TRAILERS := [Vector3(-5.5, 3.0, 2.62), Vector3(4.35, 2.20, 2.22)]
const TRAILER_MOUTH := -7.0
const TRAILER_NOSE := -15.1
const SHELF_X := [-6.90, -2.30, 2.30, 6.90]
const SHELF_Z := -11.45
const SHELF_LEVELS := [3.20, 3.65, 4.10]

const GRANITE_CRANE := Rect2(-4.8, -3.3, 9.6, 6.6)
const MERIDIAN_LINE := Rect2(-10.6, -1.3, 16.1, 2.6)
const MERIDIAN_SHELF_X := [-10.15, -6.75, -3.35]
const MERIDIAN_SHELF_Z := 19.17
const MERIDIAN_PLATES := [Vector3(-6.6, 0, -6.0), Vector3(8.6, 0, 2.7)]
const REDSTONE_INSPECTION := Rect2(-9.0, -5.2, 13.0, 5.8)
const PORT_RAIL_SHED := Rect2(23.1, -8.0, 5.3, 18.0)
const FIRST_WAVE := [PINE, RIVERBEND, NORTHLINE, FOUNDRY]
const PORT_STACK_HALF := Vector2(3.40, 1.59)
const PORT_TRANSFER_HALF := Vector2(3.52, 1.76)

const SITES := {
	PINE: {"x": 116.0, "customer": "Pine Market Produce", "label": "Produce depot", "accent": Color("527c5e")},
	RIVERBEND: {"x": 150.0, "customer": "Riverbend Building Supply", "label": "Drive-through lumber shed", "accent": Color("895942")},
	NORTHLINE: {"x": 184.0, "customer": "Northline Cold Storage", "label": "Cold store", "accent": Color("32778a")},
	FOUNDRY: {"x": 218.0, "customer": "Foundry Cross-dock", "label": "Trailer exchange", "accent": Color("3d5878")},
	GRANITE: {"x": 269.0, "customer": "Granite Precast", "label": "Casting and crane yard",
		"accent": Color("a27737"), "extent": Vector2(38, 58)},
	MERIDIAN: {"x": 320.0, "customer": "Meridian Beverage Plant", "label": "Bottling and returns",
		"accent": Color("307b6b"), "extent": Vector2(27, 40)},
	REDSTONE: {"x": 378.0, "customer": "Redstone Steel Service Centre", "label": "Steel and machinery staging",
		"accent": Color("99493e"), "extent": Vector2(48, 62)},
	PORT_MASON: {"x": 445.0, "customer": "Port Mason Intermodal", "label": "Rail shed and empty container yard",
		"accent": Color("3b656e"), "extent": Vector2(60, 76)},
}


static func world(site: String, at: Vector3) -> Vector3:
	return at + Vector3.RIGHT * SITES[site].x


static func extent(site: String) -> Vector2:
	return SITES[site].get("extent", Vector2(WIDTH, DEPTH))


static func contains_freight(site: String, at: Vector3) -> bool:
	var half := extent(site) * 0.5
	return at.y >= -0.5 and absf(at.x - SITES[site].x) <= half.x and absf(at.z) <= half.y


static func returns_shelf(x: float) -> Rect2:
	return Rect2(x - 1.40, MERIDIAN_SHELF_Z - 0.50, 2.80, 0.80)


# The map and collision geometry use the same wall and post footprints.
static func obstacles(site: String) -> Array[Rect2]:
	var blocks: Array[Rect2] = []
	match site:
		PINE:
			for x: float in [-9.8, -3.05, 3.05, 9.8]:
				blocks.append(Rect2(x - 0.14, -14.8, 0.28, 3.2))
		RIVERBEND:
			for x: float in [-4.30, 4.30]:
				for z: float in [-12.0, 0.0, 11.8]:
					blocks.append(Rect2(x - 0.18, z - 0.18, 0.36, 0.36))
			blocks.append(Rect2(7.2, -3.8, 2.7, 6.0))
		NORTHLINE:
			for door: Vector2 in AIRLOCK_DOORS:
				var left := door.x - AIRLOCK_WIDTH * 0.5
				var right := door.x + AIRLOCK_WIDTH * 0.5
				blocks.append(Rect2(-10.85, door.y - 0.10, left + 10.85, 0.20))
				blocks.append(Rect2(right, door.y - 0.10, 10.85 - right, 0.20))
			for wall: float in [-5.55, 4.45]:
				blocks.append(Rect2(wall, AIRLOCK_DOORS[0].y, 0.20, AIRLOCK_DOORS[1].y - AIRLOCK_DOORS[0].y))
			for x: float in SHELF_X:
				blocks.append(Rect2(x - 1.21, SHELF_Z - 1.0, 2.42, 1.80))
		FOUNDRY:
			for trailer: Vector3 in TRAILERS:
				for side: float in [-1.0, 1.0]:
					var x := trailer.x + side * (trailer.y * 0.5 + 0.07)
					blocks.append(Rect2(x - 0.07, TRAILER_NOSE, 0.14, TRAILER_MOUTH - TRAILER_NOSE))
				blocks.append(Rect2(trailer.x - trailer.y * 0.5, TRAILER_NOSE, trailer.y, 0.14))
			var edge := -WIDTH * 0.5
			for trailer: Vector3 in TRAILERS:
				var opening := trailer.x - trailer.y * 0.5
				blocks.append(Rect2(edge, TRAILER_MOUTH - 0.11, opening - edge, 0.22))
				edge = trailer.x + trailer.y * 0.5
			blocks.append(Rect2(edge, TRAILER_MOUTH - 0.11, WIDTH * 0.5 - edge, 0.22))
		GRANITE:
			blocks.append(GRANITE_CRANE)
		MERIDIAN:
			blocks.append(MERIDIAN_LINE)
			for x: float in MERIDIAN_SHELF_X:
				blocks.append(returns_shelf(x))
		REDSTONE:
			blocks.append(REDSTONE_INSPECTION)
		PORT_MASON:
			blocks.append(PORT_RAIL_SHED)
	return blocks


static func check_in(contract: Dictionary) -> Rect2:
	if contract.get("venue") != FOUNDRY:
		return Contracts.DOCK_CHECK_IN
	return Rect2(FOUNDRY_CHECK_IN.position + Vector2(SITES[FOUNDRY].x, 0), FOUNDRY_CHECK_IN.size)


static func check_in_desk(contract: Dictionary) -> Vector3:
	return world(FOUNDRY, FOUNDRY_DESK) if contract.get("venue") == FOUNDRY else Contracts.DOCK_DESK


static func check_in_name(contract: Dictionary) -> String:
	return "Foundry Check-in" if contract.get("venue") == FOUNDRY else "D2 Check-in"
