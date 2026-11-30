extends RefCounted

const Truck := preload("res://scripts/truck.gd")
const SHOP_X := 58.0
const SHOP_LANES := [-2.40, 2.40]
const SHOP_SPACING := 0.20
const SHOP_OFFSET := 0.19

const RECEIVING := {
	"id": "morning_receiving", "name": "Morning Receiving", "customer": "Cedar Wholesale",
	"freight": "Cartons", "brief": "Clear the inbound staging lane, then pick up the overflow from the side aisles.",
	"site": "Receiving warehouse", "deadline": 600.0, "rate": 80, "bonus_rate": 8,
	"bonus_cap": 40, "loss": 90, "mass": 450.0, "ramp": true,
	"pickups": [Vector3(0, 0, 0.45), Vector3(-1.34, 0, 0.45), Vector3(1.34, 0, 0.45),
		Vector3(-6.65, 0, -3.10), Vector3(6.65, 0, -4.70)],
	"drops": [Vector3(-6.60, 0, 3.65), Vector3(-6.60, 0, 7.05), Vector3(-2.65, 0, 8.65),
		Vector3(6.55, 0, 7.45), Vector3(6.75, 0, 3.55)],
	"numbers": ["14", "15", "16", "17", "18"],
}
const DOCK := {
	"id": "dock_staging", "name": "Dock Staging", "customer": "Juniper Freight",
	"freight": "Dry goods", "brief": "Stage outbound stock at the doors. The east lane is partly blocked.",
	"site": "Receiving warehouse", "deadline": 540.0, "rate": 100, "bonus_rate": 10,
	"bonus_cap": 40, "loss": 105, "mass": 525.0, "closure": Vector3(6.6, 0, 0.75),
	"cargo_colour": Color("b99067"),
	"pickups": [Vector3(6.65, 0, -6.2), Vector3(6.65, 0, -2.2), Vector3(-6.55, 0, -4.0)],
	"drops": [Vector3(6.7, 0, 8.2), Vector3(-0.55, 0, 8.5), Vector3(-6.45, 0, 8.5)],
	"numbers": ["21", "22", "23"],
}
const SHELF := {
	"id": "shelf_rotation", "name": "Shelf Rotation", "customer": "Cedar Wholesale",
	"freight": "Shelf stock", "brief": "Bring down two raised pallets and clear the returns lane.",
	"site": "Receiving warehouse", "deadline": 660.0, "rate": 135, "bonus_rate": 10,
	"bonus_cap": 50, "loss": 130, "mass": 385.0, "cargo_colour": Color("a0a795"),
	"pickups": [Vector3(0, 0.90, 0.45), Vector3(-6.65, 0.90, -4.4), Vector3(6.65, 0, -5.0)],
	"drops": [Vector3(-6.6, 0, 4.3), Vector3(-5.65, 0, 8.15), Vector3(6.65, 0, 7.2)],
	"numbers": ["41", "42", "43"],
}
const YARD := {
	"id": "yard_outbound", "name": "Yard Outbound", "customer": "Juniper Freight",
	"freight": "Outbound freight", "brief": "Stage freight by the shed. Watch the marked shuttle crossing.",
	"site": "Freight yard", "yard": true, "deadline": 600.0, "rate": 110, "bonus_rate": 10,
	"bonus_cap": 50, "loss": 110, "mass": 550.0, "cargo_colour": Color("ac815b"), "start": Vector3(27, 0.407, 3.2),
	"pickups": [Vector3(27, 0, -5.3), Vector3(30, 0, -6.3), Vector3(33.4, 0, -5.3)],
	"drops": [Vector3(27, 0, 6.9), Vector3(30, 0, 6.1), Vector3(33.5, 0, 7.25)],
	"numbers": ["31", "32", "33"],
}
const RETURNS := {
	"id": "floor_returns", "name": "Floor Returns", "customer": "Cedar Wholesale",
	"freight": "Returns", "brief": "Clear three floor pallets from the west aisle.",
	"site": "Receiving warehouse", "deadline": 480.0, "rate": 75, "bonus_rate": 7,
	"bonus_cap": 28, "loss": 65, "mass": 360.0, "cargo_colour": Color("b1a18a"),
	"pickups": [Vector3(-6.6, 0, -6.6), Vector3(-6.6, 0, -3.3), Vector3(0, 0, 0.45)],
	"drops": [Vector3(-6.6, 0, 3.6), Vector3(-6.6, 0, 7.05), Vector3(0.55, 0, 8.1)],
	"numbers": ["11", "12", "13"],
}
const COLLECTION := {
	"id": "gate_collection", "name": "Gate Collection", "customer": "Juniper Freight",
	"freight": "Bulk cartons", "brief": "Bring the late freight back across the yard for collection.",
	"site": "Freight yard", "yard": true, "deadline": 540.0, "rate": 125, "bonus_rate": 10,
	"bonus_cap": 40, "loss": 130, "mass": 600.0, "cargo_colour": Color("a98970"), "start": Vector3(30, 0.407, 8.5),
	"pickups": [Vector3(27, 0, 4.45), Vector3(30, 0, 4.0), Vector3(33.4, 0, 4.45)],
	"drops": [Vector3(26.6, 0, -7.5), Vector3(30, 0, -7), Vector3(33.4, 0, -7.5)],
	"numbers": ["34", "35", "36"],
}
const TOP_UP := {
	"id": "shelf_top_up", "name": "Shelf Top-up", "customer": "Cedar Wholesale",
	"freight": "Packaged stock", "brief": "Set two floor pallets onto the raised stands.",
	"site": "Receiving warehouse", "deadline": 540.0, "rate": 155, "bonus_rate": 12,
	"bonus_cap": 48, "loss": 140, "mass": 420.0, "cargo_colour": Color("a0a795"),
	"pickups": [Vector3(0, 0, 0.45), Vector3(6.6, 0, -4.3)],
	"drops": [Vector3(-6.55, 0.90, 6.8), Vector3(6.55, 0.90, 5.2)],
	"numbers": ["44", "45"],
}
const CEDAR_ROUTE := {
	"id": "cedar_route", "name": "Cedar Receiving Route", "customer": "Cedar Wholesale",
	"freight": "Packaged stock", "brief": "You have the regular inbound run. Clear the three overflow pallets for the packing crew.",
	"site": "Receiving warehouse", "deadline": 480.0, "rate": 110, "bonus_rate": 8,
	"bonus_cap": 40, "loss": 75, "mass": 400.0, "cargo_colour": Color("b1a18a"),
	"pickups": [Vector3(-6.60, 0, -5.20), Vector3(0, 0, -3.20), Vector3(6.65, 0, -5.20)],
	"drops": [Vector3(-6.60, 0, 3.65), Vector3(0, 0, 7.20), Vector3(6.65, 0, 7.45)],
	"numbers": ["61", "62", "63"],
}
const MACHINE_SHOP := {
	"id": "line_changeover", "name": "Line Changeover", "customer": "Alder Machine Works",
	"freight": "Steel stillages", "brief": "Clear both press stands for the next batch. The fork pockets sit off centre.",
	"site": "Machine shop", "shop": true, "deadline": 540.0, "rate": 255, "bonus_rate": 12,
	"bonus_cap": 60, "loss": 240, "mass": 580.0,
	"start": Vector3(SHOP_X + SHOP_LANES[0], 0.407, 2.8),
	"fork_fit": Vector2(SHOP_OFFSET, SHOP_SPACING),
	"pickups": [Vector3(SHOP_X + SHOP_LANES[0] + SHOP_OFFSET, 0.48, -4.4),
		Vector3(SHOP_X + SHOP_LANES[1] - SHOP_OFFSET, 0.48, -4.4)],
	"drops": [Vector3(SHOP_X + SHOP_LANES[0], 0, 5.75), Vector3(SHOP_X + SHOP_LANES[1], 0, 5.75)],
	"numbers": ["51", "52"],
}
const BOOK := {
	"morning_receiving": RECEIVING, "dock_staging": DOCK, "shelf_rotation": SHELF,
	"yard_outbound": YARD, "floor_returns": RETURNS, "gate_collection": COLLECTION,
	"shelf_top_up": TOP_UP, "line_changeover": MACHINE_SHOP, "cedar_route": CEDAR_ROUTE,
}
const WEEK := [
	["morning_receiving", "dock_staging", "floor_returns"],
	["floor_returns", "yard_outbound", "shelf_rotation"],
	["dock_staging", "gate_collection", "shelf_top_up"],
	["floor_returns", "shelf_rotation", "yard_outbound"],
	["morning_receiving", "gate_collection", "shelf_top_up"],
]


static func offers_for(day: int) -> Array:
	var offers: Array = WEEK[(day - 1) % WEEK.size()].duplicate()
	if day >= 3:
		offers.append(MACHINE_SHOP.id)
	return offers


static func equipment_requirement(contract: Dictionary, profile: int) -> String:
	var truck := Truck.PROFILES[profile]
	if contract.mass > truck.capacity:
		return "%d kg capacity" % contract.mass
	for at: Vector3 in contract.pickups + contract.drops:
		if at.y > truck.lift:
			return "%.2f m lift reach" % at.y
	if contract.has("fork_fit"):
		var fit: Vector2 = contract.fork_fit
		var spacing: Vector2 = truck.get("fork_spacing", Vector2(0.31, 0.31))
		if truck.get("fork_shift", 0.0) < fit.x or fit.y < spacing.x or fit.y > spacing.y:
			return "Side shift and adjustable fork spacing"
	return ""
