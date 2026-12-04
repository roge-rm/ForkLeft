extends RefCounted
## Planting round the outdoor yards: Riverbend, Granite, Redstone, Juniper, Port Mason and Cedar's
## loading court. Visual only (see woodland.gd). Each site gets a near and a far batch, and the budgets
## in build/coverage.md: the near triangle cap is twice the site's near card budget.

const Woodland := preload("res://art/kit/woodland.gd")
const Venues := preload("res://scripts/venue_catalogue.gd")
## Site names from job_board.gd, which can't be preloaded from the art kit.
const JUNIPER := "juniper"
const CEDAR := "cedar"


static func build(site: Node3D, venue: String) -> void:
	match venue:
		Venues.RIVERBEND:
			_riverbend(site)
		Venues.GRANITE:
			_granite(site)
		Venues.REDSTONE:
			_redstone(site)
		Venues.PORT_MASON:
			_port_mason(site)
		JUNIPER:
			_juniper(site)
		CEDAR:
			_cedar(site)


## A building supply yard on the edge of mixed woods: tall aspens and street trees with spruce
## and fir among them, in clumps, a green tint, and poplars marking the south approach.
static func _riverbend(site: Node3D) -> void:
	const GROUND := -0.29
	var near := Woodland.new(7301, Color(0.96, 1.03, 0.94))
	var far := Woodland.new(7302, Color(0.95, 1.02, 0.95))
	near.max_plants = 65
	near.max_triangles = 16000
	far.max_plants = 30
	far.max_triangles = 8000
	for wood: Woodland in [near, far]:
		# Slab and fences, warehouses, reserve stacks and both approach roads.
		wood.exclude(Rect2(-11.3, -16.5, 22.6, 33), 0.3)
		for side: float in [-1.0, 1.0]:
			wood.exclude(Rect2(side * 22 - 7.0, -24.9, 14.0, 19.0), 0.5)
			wood.exclude(Rect2(side * 13.55 - 2.0, 1.0, 4.0, 14.5), 0.3)
			wood.exclude(Rect2(-5.5, 12.5 if side > 0.0 else -35.5, 11.0, 23.0), 0.3)
	var edge := {"aspen": [3.0, Vector2(6.8, 9.4)], "street_tree": [2.0, Vector2(6.5, 8.6)],
		"spruce": [2.0, Vector2(7.0, 9.6)], "fir": [1.5, Vector2(6.6, 9.0)]}
	for clump: Array in [[Vector2(-25.6, -35.0), 2], [Vector2(-26.4, 3.0), 2], [Vector2(-25.4, 13.4), 3],
			[Vector2(30.2, -33.5), 2], [Vector2(29.6, 4.5), 2], [Vector2(30.6, 19.5), 1]]:
		_clump(near, edge, Vector3(clump[0].x, GROUND, clump[0].y), clump[1], 2.6)
	for x: float in [-8.0, 8.4]:
		near.plant("poplar", Vector3(x, GROUND, 37.6 + absf(x) * 0.05), 10.5)
	var shrubs := {"shrub": [1.0, Vector2(1.1, 1.9)]}
	for side: float in [-1.0, 1.0]:
		for south: float in [-1.0, 1.0]:
			near.along(shrubs, Vector3(side * 9.0, GROUND, south * 18.5), Vector3(side * 9.0, GROUND, south * 33.5),
				6.5, 0.6)
		near.plant("shrub", Vector3(side * 15.9, GROUND, -2.6), 1.6)
		near.plant("shrub", Vector3(side * 29.4, GROUND, -2.6), 1.8)
	var tufts := {"grass": [3.0, Vector2(0.35, 0.65)], "weeds": [1.0, Vector2(0.45, 0.8)]}
	for side: float in [-1.0, 1.0]:
		near.along(tufts, Vector3(side * 12.3, GROUND, -16.0), Vector3(side * 12.3, GROUND, 16.0), 1.6, 0.2,
			false, 0.8)
		near.along(tufts, Vector3(side * 13.6, GROUND, -23.0), Vector3(side * 13.6, GROUND, -7.0), 2.0, 0.2,
			false, 0.7)
		for south: float in [-1.0, 1.0]:
			near.along(tufts, Vector3(side * 6.6, GROUND, south * 17.0), Vector3(side * 6.6, GROUND, south * 34.0),
				2.4, 0.2, false, 0.9)
	var woods := {"spruce": [3.0, Vector2(7.5, 11.0)], "fir": [2.0, Vector2(7.0, 10.0)],
		"aspen": [2.5, Vector2(7.8, 11.4)]}
	for side: float in [-1.0, 1.0]:
		var x := -34.5 if side < 0.0 else 38.5
		far.along(woods, Vector3(x, GROUND, -42.0), Vector3(x, GROUND, 41.0), 9.2, 4.0, true)
		far.along(woods, Vector3(-28.0, GROUND, side * 40.6), Vector3(32.0, GROUND, side * 40.6), 10.0, 2.0, true)
	near.build(site, "NearTrees")
	far.build(site, "FarTrees")


## A precast yard on bare ground: a few low pines bent east by the wind, young pines in their lee,
## loose dry scrub and weeds, a dusty yellow cast and plenty of open ground between.
static func _granite(site: Node3D) -> void:
	const GROUND := -0.23
	var near := Woodland.new(5113, Color(1.04, 1.0, 0.9))
	var far := Woodland.new(5114, Color(1.05, 1.01, 0.88))
	near.max_plants = 50
	near.max_triangles = 11500
	far.max_plants = 20
	far.max_triangles = 2500
	far.haze = Vector2(0.26, 0.38)
	for wood: Woodland in [near, far]:
		wood.exclude(Rect2(-19.8, -29.8, 39.6, 59.6), 0.3)
		wood.exclude(Rect2(-5.3, -44.8, 28.9, 7.6), 0.5)
		for x: float in [-13.8, -8.2, -2.6]:
			wood.exclude(_disc(Vector2(x, -33.1), 1.75), 0.15)
	for at: Vector2 in [Vector2(-29.5, -20.0), Vector2(-32.0, -5.0), Vector2(-30.0, 8.0),
			Vector2(-33.5, 21.0), Vector2(-28.0, 36.0)]:
		near.plant("windswept_pine", Vector3(at.x, GROUND, at.y), near.rng.randf_range(4.4, 6.4))
	for at: Vector2 in [Vector2(-26.2, -18.4), Vector2(-27.4, 9.8), Vector2(-25.6, 37.6)]:
		near.plant("young_pine", Vector3(at.x, GROUND, at.y), near.rng.randf_range(2.2, 3.4))
	var scrub := {"scrub": [3.0, Vector2(0.7, 1.3)], "juniper": [1.0, Vector2(0.6, 1.0)]}
	for group: Array in [[Vector2(-23.6, -6.0), 5], [Vector2(-13.5, 34.0), 4], [Vector2(9.0, 36.0), 5]]:
		_clump(near, scrub, Vector3(group[0].x, GROUND, group[0].y), group[1], 3.2)
	var weeds := {"weeds": [2.0, Vector2(0.4, 0.75)], "grass": [1.0, Vector2(0.3, 0.55)]}
	for side: float in [-1.0, 1.0]:
		near.along(weeds, Vector3(side * 20.8, GROUND, -29.0), Vector3(side * 20.8, GROUND, 29.0), 3.0, 0.2,
			false, 0.5)
	near.along(weeds, Vector3(-18.5, GROUND, -30.9), Vector3(18.5, GROUND, -30.9), 3.0, 0.1, false, 0.4)
	for at: Vector2 in [Vector2(-11.0, -33.0), Vector2(-5.4, -33.4), Vector2(-16.6, -32.2),
			Vector2(0.2, -32.6)]:
		near.along(weeds, Vector3(at.x, GROUND, at.y - 0.8), Vector3(at.x, GROUND, at.y + 0.8), 0.8, 0.2)
	var outskirts := {"windswept_pine": [2.0, Vector2(4.8, 6.8)], "young_conifer": [1.0, Vector2(3.0, 4.6)]}
	far.along(outskirts, Vector3(-43.0, GROUND, -40.0), Vector3(-43.0, GROUND, 30.0), 14.0, 6.0, true)
	far.along(outskirts, Vector3(-40.0, GROUND, 50.0), Vector3(30.0, GROUND, 50.0), 14.0, 8.0, true)
	# Green on the start view's horizon, past the north sheds and over the east fence.
	for at: Vector2 in [Vector2(27.5, -47.5), Vector2(35.0, -53.0), Vector2(42.0, -44.0),
			Vector2(13.0, -56.0), Vector2(37.5, -29.0), Vector2(45.0, -17.5)]:
		_clump(far, {"windswept_pine": [1.0, Vector2(6.2, 8.2)]}, Vector3(at.x, GROUND, at.y), 1, 1.0, true)
	_clump(far, scrub, Vector3(33.0, GROUND, -39.0), 3, 2.4, true)
	near.build(site, "NearTrees")
	far.build(site, "FarTrees")


## A steel service centre on hardstand: a tidy planted verge of shrub beds and grass along both
## fences, evenly spaced street trees, a poplar at each south corner and a hazy conifer treeline
## well back between the neighbouring buildings.
static func _redstone(site: Node3D) -> void:
	const GROUND := -0.23
	var near := Woodland.new(9203, Color(0.94, 1.0, 0.97))
	var far := Woodland.new(9204, Color(0.9, 0.97, 0.98))
	near.max_plants = 64
	near.max_triangles = 13000
	far.max_plants = 26
	far.max_triangles = 5000
	far.haze = Vector2(0.3, 0.44)
	for wood: Woodland in [near, far]:
		wood.exclude(Rect2(-24.8, -31.8, 49.6, 63.6), 0.3)
		wood.exclude(Rect2(-2.9, -46.8, 28.8, 7.6), 0.5)
		for at: Vector2 in [Vector2(-31, -44), Vector2(37, -41), Vector2(34, -12), Vector2(39, 8),
				Vector2(-33, 23)]:
			wood.exclude(Rect2(at.x - 5.8, at.y - 6.0, 11.6, 12.0), 1.0)
	var beds := {"shrub": [1.0, Vector2(1.0, 1.4)]}
	for z: float in [-26.0, -14.0, -2.0, 10.0]:
		near.along(beds, Vector3(-28.2, GROUND, z - 1.8), Vector3(-28.2, GROUND, z + 1.8), 1.7, 0.2)
	for z: float in [-27.0, 0.0, 16.0, 26.0]:
		near.along(beds, Vector3(28.2, GROUND, z - 1.8), Vector3(28.2, GROUND, z + 1.8), 1.7, 0.2)
	for at: Vector2 in [Vector2(-31.0, -12.5), Vector2(-31.0, -3.5), Vector2(-31.0, 5.5),
			Vector2(31.0, -27.5), Vector2(31.0, 21.0), Vector2(31.0, 30.0)]:
		near.plant("street_tree", Vector3(at.x, GROUND, at.y), near.rng.randf_range(6.2, 7.2))
	for x: float in [-31.0, 31.0]:
		near.plant("poplar", Vector3(x, GROUND, 38.0), 11.0)
	var verge := {"grass": [1.0, Vector2(0.35, 0.6)]}
	for side: float in [-1.0, 1.0]:
		near.along(verge, Vector3(side * 26.0, GROUND, -31.0), Vector3(side * 26.0, GROUND, 31.0), 2.6, 0.25,
			false, 0.85)
	var treeline := {"spruce": [3.0, Vector2(8.5, 12.0)], "fir": [2.0, Vector2(8.0, 11.0)],
		"aspen": [1.0, Vector2(8.5, 11.5)]}
	for side: float in [-1.0, 1.0]:
		far.along(treeline, Vector3(side * 50.0, GROUND, -56.0), Vector3(side * 50.0, GROUND, 46.0), 12.5, 4.5, true)
	far.along(treeline, Vector3(-24.0, GROUND, -53.0), Vector3(30.0, GROUND, -53.0), 9.0, 2.5, true)
	near.build(site, "NearTrees")
	far.build(site, "FarTrees")


## A freight yard on a highway verge: tall narrow pines past the cross road framing the end of the
## gate approach, a few street trees along the cross road, low juniper beds both sides of the approach
## and a cool olive cast. The time trial builds the same yard, so it gets this too.
static func _juniper(site: Node3D) -> void:
	const GROUND := -0.19
	var near := Woodland.new(3407, Color(0.95, 0.99, 0.9))
	var far := Woodland.new(3408, Color(0.92, 0.97, 0.93))
	near.max_plants = 58
	near.max_triangles = 10000
	far.max_plants = 8
	far.max_triangles = 2000
	far.haze = Vector2(0.24, 0.36)
	for wood: Woodland in [near, far]:
		# Paved apron, gate approach and cross road, halls (doors on their south faces), containers,
		# the gate booth and the lamps with their arms.
		wood.exclude(Rect2(10.2, -15.3, 39.6, 30.6), 0.3)
		wood.exclude(Rect2(26.4, -33.5, 7.2, 18.5), 0.4)
		wood.exclude(Rect2(-9.5, -39.6, 79.0, 6.2), 0.4)
		for hall: Rect2 in [Rect2(6.5, -30.5, 15.0, 9.0), Rect2(39.0, -29.5, 16.0, 9.0),
				Rect2(44.5, 6.5, 14.0, 9.0)]:
			wood.exclude(hall.grow_individual(0.15, 0.15, 0.15, 0.9), 0.6)
		for box: Vector2 in [Vector2(20.0, -17.8), Vector2(42.8, -17.5), Vector2(46.3, -17.5)]:
			wood.exclude(Rect2(box.x - 1.25, box.y - 3.05, 2.5, 6.1), 0.5)
		wood.exclude(Rect2(34.1, -16.6, 2.8, 2.7), 0.5)
		for lamp: Vector2 in [Vector2(24.5, -16.8), Vector2(35.0, -16.8), Vector2(44.7, 1.6),
				Vector2(21.2, 12.2)]:
			wood.exclude(_disc(lamp, 0.3), 1.2)
	# The verge ends at z -44, so the pines past the cross road are narrow ones.
	var pines := {"tall_pine": [1.0, Vector2(7.8, 9.0)]}
	for x: float in [22.8, 38.0]:
		_clump(near, pines, Vector3(x, GROUND, -43.2), 1, 0.4)
	var street := {"street_tree": [1.0, Vector2(5.8, 6.8)]}
	for at: Vector2 in [Vector2(-5.5, -27.6), Vector2(1.6, -26.8), Vector2(60.2, -26.2), Vector2(67.4, -27.4)]:
		_clump(near, street, Vector3(at.x, GROUND, at.y), 1, 0.6)
	var beds := {"juniper": [2.0, Vector2(0.42, 0.58)], "scrub": [1.0, Vector2(0.7, 1.0)]}
	near.along(beds, Vector3(24.1, GROUND, -32.4), Vector3(24.1, GROUND, -19.6), 1.7, 0.3)
	near.along(beds, Vector3(36.0, GROUND, -32.4), Vector3(36.0, GROUND, -19.6), 1.7, 0.5)
	_clump(near, beds, Vector3(-2.0, GROUND, -23.4), 2, 1.6)
	var tufts := {"grass": [3.0, Vector2(0.35, 0.6)], "weeds": [1.0, Vector2(0.45, 0.75)]}
	near.along(tufts, Vector3(8.8, GROUND, -14.0), Vector3(8.8, GROUND, 14.0), 1.6, 0.2, false, 0.9)
	near.along(tufts, Vector3(51.0, GROUND, -13.5), Vector3(51.0, GROUND, 5.0), 1.8, 0.2, false, 0.9)
	near.along(tufts, Vector3(11.0, GROUND, 16.3), Vector3(43.5, GROUND, 16.3), 2.2, 0.2, false, 0.9)
	var outskirts := {"tall_pine": [2.0, Vector2(8.0, 9.6)], "young_conifer": [1.0, Vector2(3.6, 4.8)]}
	for x: float in [22.8, 38.0]:
		far.exclude(_disc(Vector2(x, -43.2), 2.0), 2.0)
	far.along(outskirts, Vector3(-9.0, GROUND, -43.3), Vector3(69.0, GROUND, -43.3), 11.0, 0.2, true)
	far.along(outskirts, Vector3(-9.0, GROUND, 33.0), Vector3(4.0, GROUND, 40.0), 5.5, 1.5, true)
	near.build(site, "NearTrees")
	far.build(site, "FarTrees")


## A port's west boundary: low coastal scrub and juniper in loose drifts on the dirt strip between
## the fence and the stores, thicker at the ends, salt-grey grass along the fence and a few far pines
## bent north-east past the stores. Nothing east of the west fence, so the apron, stacks, rail
## approach and every mast view stay open.
static func _port_mason(site: Node3D) -> void:
	const GROUND := -0.22
	const STRIP := -0.125
	var near := Woodland.new(6611, Color(0.93, 0.98, 1.0))
	var far := Woodland.new(6612, Color(0.9, 0.96, 0.99))
	near.max_plants = 84
	near.max_triangles = 6000
	far.max_plants = 6
	far.max_triangles = 1200
	far.haze = Vector2(0.3, 0.42)
	far.wind = PI * 0.25
	for wood: Woodland in [near, far]:
		# Everything east of the west fence: the apron, the stacks, the rail corridor past both ends.
		wood.exclude(Rect2(-30.9, -100.0, 200.0, 200.0), 0.3)
		for store: Rect2 in [Rect2(-49.2, -36.3, 11.4, 19.8), Rect2(-53.4, -14.35, 11.4, 21.7),
				Rect2(-50.2, 16.15, 11.4, 24.5)]:
			wood.exclude(store, 0.6)
		for z: float in [9.4, 13.4]:
			wood.exclude(_disc(Vector2(-53.3, z), 1.6), 0.4)
		for z: float in [-38.0, -15.35, 12.0]:
			wood.exclude(_disc(Vector2(-45.5, z), 1.0), 0.8)
	var scrub := {"scrub": [3.0, Vector2(0.9, 1.45)], "juniper": [2.0, Vector2(0.5, 0.7)]}
	for drift: Array in [[-37.0, 5], [-27.5, 2], [-11.0, 2], [3.5, 2], [19.5, 2], [29.5, 3], [37.5, 4]]:
		_clump(near, scrub, Vector3(-33.9, STRIP, drift[0]), drift[1], 1.4)
	var grass := {"grass": [3.0, Vector2(0.4, 0.7)], "weeds": [1.0, Vector2(0.5, 0.8)]}
	near.along(grass, Vector3(-32.0, STRIP, -38.5), Vector3(-32.0, STRIP, 38.5), 2.2, 0.15, false, 0.95)
	near.along(grass, Vector3(-36.5, GROUND, -41.0), Vector3(-36.5, GROUND, 41.0), 3.0, 0.15, false, 0.9)
	var outskirts := {"windswept_pine": [2.0, Vector2(4.6, 6.4)], "young_pine": [1.0, Vector2(2.6, 3.6)]}
	far.along(outskirts, Vector3(-42.0, GROUND, 47.0), Vector3(-60.0, GROUND, 58.0), 3.4, 2.0, true)
	near.build(site, "NearTrees")
	far.build(site, "FarTrees")


## Cedar Wholesale's loading court and roadside: a boulevard of street trees and aspens set back
## along the road either side of the court, shrub beds under them, a poplar in the gap between the
## halls and one at the east road end, a warm green cast, and dark spruce and fir behind the halls.
## Everything stands on the roadside ground, outside the court, the road and the dock doors.
static func _cedar(site: Node3D) -> void:
	const GROUND := -0.75
	var near := Woodland.new(2219, Color(1.01, 1.02, 0.93))
	var far := Woodland.new(2220, Color(0.92, 0.98, 0.95))
	near.max_plants = 63
	near.max_triangles = 15000
	far.max_plants = 12
	far.max_triangles = 3000
	far.haze = Vector2(0.24, 0.36)
	for wood: Woodland in [near, far]:
		# The warehouse and its roof, the court with its walls, fences and camera blockers, the road
		# and the three halls across it.
		wood.exclude(Rect2(-10.3, -15.5, 20.6, 26.4), 0.5)
		wood.exclude(Rect2(-10.3, 10.8, 20.6, 11.5), 0.3)
		wood.exclude(Rect2(-29.5, 22.0, 59.0, 4.0), 0.3)
		for x: float in [-15.0, 2.0, 17.0]:
			wood.exclude(Rect2(x - 6.2, 25.85, 12.4, 6.5), 0.5)
	var street := {"street_tree": [1.0, Vector2(6.2, 7.0)]}
	var aspen := {"aspen": [1.0, Vector2(6.6, 7.6)]}
	for tree: Array in [[Vector2(16.0, 14.8), street], [Vector2(22.2, 13.2), aspen],
			[Vector2(28.0, 14.4), street], [Vector2(28.2, 31.6), aspen]]:
		for side: float in [-1.0, 1.0]:
			_clump(near, tree[1], Vector3(side * tree[0].x, GROUND, tree[0].y), 1, 0.6)
	_clump(near, {"poplar": [1.0, Vector2(7.0, 7.6)]}, Vector3(-6.5, GROUND, 29.6), 1, 0.2)
	_clump(near, {"poplar": [1.0, Vector2(9.5, 10.5)]}, Vector3(32.6, GROUND, 19.6), 1, 0.4)
	var beds := {"shrub": [1.0, Vector2(1.2, 1.6)]}
	for side: float in [-1.0, 1.0]:
		near.along(beds, Vector3(side * 13.8, GROUND, 12.2), Vector3(side * 13.8, GROUND, 20.4), 2.0, 0.3)
		near.along(beds, Vector3(side * 16.0, GROUND, 19.0), Vector3(side * 28.0, GROUND, 19.0), 2.3, 0.4)
	var grass := {"grass": [1.0, Vector2(0.35, 0.6)]}
	for side: float in [-1.0, 1.0]:
		near.along(grass, Vector3(side * 11.7, GROUND, 11.8), Vector3(side * 11.7, GROUND, 21.0), 1.2, 0.1,
			false, 0.85)
		near.along(grass, Vector3(side * 12.6, GROUND, 20.9), Vector3(side * 29.0, GROUND, 20.9), 2.4, 0.1,
			false, 0.85)
	var woods := {"spruce": [3.0, Vector2(8.5, 11.0)], "fir": [2.0, Vector2(8.0, 10.5)]}
	far.along(woods, Vector3(-30.0, GROUND, 38.6), Vector3(30.0, GROUND, 40.6), 5.0, 2.0, true)
	near.build(site, "NearTrees")
	far.build(site, "FarTrees")


## Plants `count` from `mix` within `radius` of `centre`, trying a few spots for each.
static func _clump(wood: Woodland, mix: Dictionary, centre: Vector3, count: int, radius: float,
		distant := false) -> void:
	var total := 0.0
	for species: String in mix:
		total += float(mix[species][0])
	var placed := 0
	for attempt: int in count * 4:
		if placed >= count:
			return
		var pick := wood.rng.randf() * total
		var species: String = mix.keys().back()
		for kind: String in mix:
			pick -= float(mix[kind][0])
			if pick <= 0.0:
				species = kind
				break
		var heights: Vector2 = mix[species][1]
		var turn := wood.rng.randf_range(0.0, TAU)
		var at := centre + Vector3(cos(turn), 0.0, sin(turn)) * radius * sqrt(wood.rng.randf())
		if wood.plant(species, at, wood.rng.randf_range(heights.x, heights.y), distant):
			placed += 1


static func _disc(centre: Vector2, radius: float) -> PackedVector2Array:
	var outline := PackedVector2Array()
	for i: int in 16:
		outline.append(centre + Vector2.from_angle(TAU * i / 16.0) * radius)
	return outline
