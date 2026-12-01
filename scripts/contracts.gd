extends RefCounted

const Truck := preload("res://scripts/truck.gd")
const TransferApron := preload("res://art/kit/transfer_apron.gd")
const SHOP_X := 58.0
const SHOP_LANES := [-2.40, 2.40]
const SHOP_SPACING := 0.20
const SHOP_OFFSET := 0.19
const EXPANSION_DAY := 6
const REACH_DAY := 9
const PNEUMATIC_DAY := 10
const TIMBER_NIMBLE_DAY := 12
const TIMBER_HEAVY_DAY := 13
const TIMBER_X := 86.0
const STAND_UP_DAY := 14
const DOCK_CHECK_IN := Rect2(-8.10, 7.05, 2.1, 1.9)
const DOCK_DESK := Vector3(-7.02, 0, 10.62)
const DOCK_TURN_CREDIT := 30
const TRAILER_BAY_HALF := Vector2(1.08, 0.92)
const HIGH_BAY_X := [-1.08, 1.08]
const HIGH_BAY_Z := -13.90
const HIGH_BAY_RACK_Z := -14.10
const HIGH_BAY_STOP_Z := -13.44
const HIGH_BAY_BAY_WIDTH := 1.62
const HIGH_BAY_BAY_DEPTH := 1.18

const RECEIVING := {
	"id": "morning_receiving", "name": "Morning Receiving", "customer": "Cedar Wholesale",
	"freight": "Cartons", "brief": "Clear the receiving lanes at the north doors, then bring the side aisle overflow to outbound staging.",
	"site": "Receiving warehouse", "deadline": 600.0, "rate": 80, "bonus_rate": 8,
	"bonus_cap": 40, "loss": 90, "mass": 450.0, "start": Vector3(0, 0.407, -6.2),
	"pickups": [Vector3(0, 0, -12.65), Vector3(-1.48, 0, -12.65), Vector3(1.48, 0, -12.65),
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
const HEAVY_OUTBOUND := {
	"id": "heavy_outbound", "name": "Heavy Outbound", "customer": "Juniper Freight",
	"freight": "Steel stillages", "brief": "Stage three steel stillages by the shed. Keep them low through the shuttle crossing.",
	"site": "Freight yard", "yard": true, "steel": true, "deadline": 720.0, "rate": 235, "bonus_rate": 15,
	"bonus_cap": 75, "loss": 285, "mass": 900.0, "start": Vector3(27, 0.407, 3.2),
	"pickups": [Vector3(27, 0, -5.3), Vector3(30, 0, -8.2), Vector3(33.4, 0, -6.5)],
	"drops": [Vector3(27, 0, 6.9), Vector3(30.2, 0, 7.6), Vector3(33.5, 0, 6.9)],
	"numbers": ["71", "72", "73"],
}
const TRANSFER_STANDS := {
	"id": "transfer_stands", "name": "Raised Transfer", "customer": "Juniper Freight",
	"freight": "Machine parts", "brief": "Lift both stillages off the transfer stands. Back clear and lower them before crossing.",
	"site": "Freight yard", "yard": true, "steel": true, "deadline": 660.0, "rate": 310, "bonus_rate": 15,
	"bonus_cap": 75, "loss": 335, "mass": 1025.0, "start": Vector3(27, 0.407, 3.2),
	"pickups": [Vector3(27, 0.65, -5.30), Vector3(33.4, 0.65, -6.25)],
	"drops": [Vector3(28.5, 0, 6.95), Vector3(32.3, 0, 7.30)],
	"numbers": ["74", "75"],
}
const GLASS_STOCK := {
	"id": "glass_stock", "name": "Glass Stock", "customer": "Cedar Wholesale",
	"freight": "Fragile glass", "brief": "Move the boxed glass to the raised stands. Hard knocks can break it.",
	"site": "Receiving warehouse", "deadline": 660.0, "rate": 185, "bonus_rate": 10,
	"bonus_cap": 50, "loss": 200, "mass": 420.0, "cargo_colour": Color("8ea7a8"), "damage_speed": 1.7,
	"pickups": [Vector3(0, 0, -3.2), Vector3(6.6, 0, -6.0)],
	"drops": [Vector3(-6.55, 0.90, 6.8), Vector3(6.55, 0.90, 5.2)],
	"numbers": ["64", "65"],
}
const HIGH_BAY := {
	"id": "high_bay_clearance", "name": "High-bay Clearance", "customer": "Cedar Wholesale",
	"freight": "Reserve stock", "brief": "Extend into each shelf from the floor stop. Lift clear, retract and lower. Extend past the baselegs to set down in outbound.",
	"site": "Cedar high bay", "high_bay": true, "deadline": 780.0, "rate": 280, "bonus_rate": 13,
	"bonus_cap": 65, "loss": 260, "mass": 525.0, "cargo_colour": Color("b29d75"),
	"start": Vector3(HIGH_BAY_X[0], 0.437, -7.85),
	"pickups": [Vector3(HIGH_BAY_X[0], 3.15, HIGH_BAY_Z), Vector3(HIGH_BAY_X[1], 3.95, HIGH_BAY_Z)],
	"drops": [Vector3(-1.42, 0, 6.85), Vector3(1.26, 0, 6.85)],
	"numbers": ["81", "82"],
}
const HEAVY_INDOOR := {
	"id": "heavy_restock", "name": "Heavy Restock", "customer": "Cedar Wholesale",
	"freight": "Castings", "brief": "Move three castings to outbound. Clear the west stand and set the last stillage on the east stand.",
	"site": "Receiving warehouse", "steel": true, "truck_required": Truck.COUNTERBALANCE,
	"deadline": 720.0, "rate": 270, "bonus_rate": 15, "bonus_cap": 75, "loss": 310, "mass": 1025.0,
	"cargo_colour": Color("827569"),
	"start": Vector3(0, 0.407, 0.95),
	"pickups": [Vector3(0, 0, -4.1), Vector3(-6.40, 1.05, -5.80), Vector3(6.60, 0, -3.60)],
	"drops": [Vector3(0.20, 0, 8.55), Vector3(-6.55, 0, 6.65), Vector3(6.60, 0.75, 5.65)],
	"numbers": ["91", "92", "93"],
}
const ROUGH_TRANSFER := {
	"id": "wet_apron_transfer", "name": "Wet Apron Transfer", "customer": "Juniper Freight",
	"freight": "Machine housings", "brief": "Cross the shuttle road and climb the wet ramp with the load facing uphill. Stage each stillage on the level apron.",
	"site": "Freight yard", "yard": true, "rough_yard": true, "steel": true, "truck_required": Truck.PNEUMATIC,
	"deadline": 840.0, "rate": 355, "bonus_rate": 16, "bonus_cap": 80, "loss": 425, "mass": 1350.0,
	"cargo_colour": Color("657780"),
	"start": Vector3(30, Truck.PNEUMATIC_RIDE_HEIGHT, -3.60),
	"pickups": [Vector3(30, 0, -6.60), Vector3(26.3, 0, -7.80), Vector3(33.7, 0, -7.25)],
	"drops": [Vector3(30, TransferApron.DECK_HEIGHT, 9.20), Vector3(26.8, TransferApron.DECK_HEIGHT, 9.20),
		Vector3(33.2, TransferApron.DECK_HEIGHT, 9.20)],
	"numbers": ["96", "97", "98"],
}
const TIMBER_SORT := {
	"id": "timber_sort", "name": "Mud Lane Sort", "customer": "Willow Timber",
	"site": "Timber yard", "timber_yard": true, "timber": true, "truck_required": Truck.ROUGH_NIMBLE,
	"freight": "Board bundles", "brief": "Take the board bundles down the narrow east lane. The wheel ruts hold water. Set down at the south sorting pads.",
	"deadline": 840.0, "rate": 370, "bonus_rate": 17, "bonus_cap": 85, "loss": 420, "mass": 1150.0,
	"start": Vector3(TIMBER_X + 4.2, Truck.PROFILES[Truck.ROUGH_NIMBLE].ride_height, -4.65),
	"pickups": [Vector3(TIMBER_X + 4.2, 0, -7.45), Vector3(TIMBER_X + 7.15, 0, -7.45),
		Vector3(TIMBER_X + 1.15, 0, -7.45)],
	"drops": [Vector3(TIMBER_X + 4.2, 0, 6.20), Vector3(TIMBER_X + 7.15, 0, 6.20),
		Vector3(TIMBER_X + 1.15, 0, 6.20)],
	"numbers": ["E1", "E2", "E3"],
}
const TIMBER_HAUL := {
	"id": "timber_haul", "name": "Heavy Timber Haul", "customer": "Willow Timber",
	"site": "Timber yard", "timber_yard": true, "steel": true, "truck_required": Truck.ROUGH_HEAVY,
	"freight": "Mill components", "brief": "Haul the mill's heavy drive units over the west gravel road. Keep them low over the crown and stage them by the mill store.",
	"deadline": 960.0, "rate": 465, "bonus_rate": 20, "bonus_cap": 100, "loss": 560, "mass": 2200.0,
	"cargo_colour": Color("777b6e"),
	"start": Vector3(TIMBER_X - 4.5, Truck.PROFILES[Truck.ROUGH_HEAVY].ride_height, -4.90),
	"pickups": [Vector3(TIMBER_X - 4.5, 0, -7.55), Vector3(TIMBER_X - 7.45, 0, -7.55),
		Vector3(TIMBER_X - 1.45, 0, -7.55)],
	"drops": [Vector3(TIMBER_X - 4.5, 0, 5.85), Vector3(TIMBER_X - 7.45, 0, 5.85),
		Vector3(TIMBER_X - 1.45, 0, 5.85)],
	"numbers": ["W1", "W2", "W3"],
}
const TRAILER_LOADING := {
	"id": "trailer_loading", "name": "Trailer Loading", "customer": "Juniper Freight",
	"site": "Cedar dock D2", "dock_check_in": true, "freight": "Packaged freight",
	"brief": "Load D2 from the nose back. Back into Check-in after each pallet and stamp the manifest.",
	"deadline": 480.0, "rate": 210, "bonus_rate": 12, "bonus_cap": 60, "loss": 210, "mass": 510.0,
	"cargo_colour": Color("ba9976"), "start": Vector3(-4, 0.407, 5.15), "heading": PI,
	"pickups": [Vector3(-4, 0, 7.9), Vector3(-7.50, 0, 4.30), Vector3(-1.25, 0, 7.9)],
	"drops": [Vector3(-4, 0, 17.55), Vector3(-4, 0, 15.43), Vector3(-4, 0, 13.30)],
	"numbers": ["T1", "T2", "T3"],
}
const BOOK := {
	"morning_receiving": RECEIVING, "dock_staging": DOCK, "shelf_rotation": SHELF,
	"yard_outbound": YARD, "floor_returns": RETURNS, "gate_collection": COLLECTION,
	"shelf_top_up": TOP_UP, "line_changeover": MACHINE_SHOP, "cedar_route": CEDAR_ROUTE,
	"heavy_outbound": HEAVY_OUTBOUND, "transfer_stands": TRANSFER_STANDS, "glass_stock": GLASS_STOCK,
	"high_bay_clearance": HIGH_BAY, "heavy_restock": HEAVY_INDOOR, "wet_apron_transfer": ROUGH_TRANSFER,
	"timber_sort": TIMBER_SORT, "timber_haul": TIMBER_HAUL, "trailer_loading": TRAILER_LOADING,
}
const WEEK := [
	["morning_receiving", "dock_staging", "floor_returns"],
	["floor_returns", "yard_outbound", "shelf_rotation"],
	["dock_staging", "gate_collection", "shelf_top_up"],
	["floor_returns", "shelf_rotation", "yard_outbound"],
	["morning_receiving", "gate_collection", "shelf_top_up"],
]
const EXPANDED_ROTATION := [
	HEAVY_OUTBOUND.id, GLASS_STOCK.id, TRANSFER_STANDS.id, "", HEAVY_OUTBOUND.id,
	"", GLASS_STOCK.id, "", TRANSFER_STANDS.id, "",
]


static func offers_for(day: int) -> Array:
	var offers: Array = WEEK[(day - 1) % WEEK.size()].duplicate()
	var expanded := ""
	if day >= EXPANSION_DAY:
		expanded = EXPANDED_ROTATION[(day - EXPANSION_DAY) % EXPANDED_ROTATION.size()]
		if not expanded.is_empty():
			offers[1] = expanded
	if day >= REACH_DAY and (day - REACH_DAY) % WEEK.size() == 0:
		offers[1 if expanded.is_empty() else 2] = HIGH_BAY.id
	if day >= EXPANSION_DAY and (day - EXPANSION_DAY) % WEEK.size() == 0:
		offers[2] = HEAVY_INDOOR.id
	if day >= PNEUMATIC_DAY and (day - PNEUMATIC_DAY) % WEEK.size() == 0:
		offers[1] = ROUGH_TRANSFER.id
	if day >= TIMBER_NIMBLE_DAY and (day - TIMBER_NIMBLE_DAY) % WEEK.size() == 0:
		offers[2] = TIMBER_SORT.id
	if day >= TIMBER_HEAVY_DAY and (day - TIMBER_HEAVY_DAY) % WEEK.size() == 0:
		offers[2] = TIMBER_HAUL.id
	if day >= STAND_UP_DAY and (day - STAND_UP_DAY) % WEEK.size() == 0:
		offers[0] = TRAILER_LOADING.id
	if day >= 3:
		offers.append(MACHINE_SHOP.id)
	return offers


static func equipment_requirement(contract: Dictionary, profile: int) -> String:
	var truck := Truck.PROFILES[profile]
	var required: int = contract.get("truck_required", profile)
	if profile != required:
		match required:
			Truck.COUNTERBALANCE:
				return "An LPG Counterbalance"
			Truck.PNEUMATIC:
				return "A pneumatic diesel truck"
			_:
				return Truck.PROFILES[required].name
	if contract.get("high_bay", false) and profile != Truck.REACH:
		return "A reach truck"
	if contract.get("yard", false) and profile == Truck.REACH:
		return "An outdoor truck"
	if contract.get("dock_check_in", false) and profile not in [Truck.STARTER, Truck.COMPACT, Truck.STAND_UP]:
		return "A low-mast electric truck"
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
