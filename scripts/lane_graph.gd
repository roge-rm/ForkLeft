extends RefCounted
## Cedar's travel lanes as a small graph: a cross aisle at each end of the rack block and three
## aisles between them. Floor points join their nearest node. Used to close an aisle for a shift event.

# Each aisle's floor between the wall and the racks, as x from and to.
const CEDAR_AISLES := {
	"west": Vector2(-9.85, -4.25),
	"centre": Vector2(-2.15, 2.15),
	"east": Vector2(4.25, 9.85),
}
# The rack block the aisles run through, as z from and to.
const RACK_Z := Vector2(-10.5, -0.5)
# A closure sits across the aisle at one of these z, clear of each family's floor props.
const CLOSURE_Z := [-8.4, -4.6]
const CLOSURE_DEPTH := 0.7
const NODES := [
	Vector3(-6.6, 0, -11.4), Vector3(0, 0, -11.4), Vector3(6.6, 0, -11.4),
	Vector3(-6.6, 0, -5.0), Vector3(0, 0, -5.0), Vector3(6.6, 0, -5.0),
	Vector3(-6.6, 0, 1.2), Vector3(0, 0, 1.2), Vector3(6.6, 0, 1.2),
]
# Node pairs, with the aisle each lane runs through or "" for the cross aisles.
const EDGES := [
	[0, 1, ""], [1, 2, ""], [6, 7, ""], [7, 8, ""],
	[0, 3, "west"], [3, 6, "west"], [1, 4, "centre"], [4, 7, "centre"], [2, 5, "east"], [5, 8, "east"],
]


## The aisle a floor point is in, or "" outside the rack block.
static func aisle_of(at: Vector3) -> String:
	if at.z < RACK_Z.x or at.z > RACK_Z.y:
		return ""
	for aisle: String in CEDAR_AISLES:
		var span: Vector2 = CEDAR_AISLES[aisle]
		if at.x >= span.x and at.x <= span.y:
			return aisle
	return ""


static func nearest(at: Vector3) -> int:
	var best := 0
	for index: int in NODES.size():
		if (NODES[index] as Vector3).distance_squared_to(at * Vector3(1, 0, 1)) \
				< (NODES[best] as Vector3).distance_squared_to(at * Vector3(1, 0, 1)):
			best = index
	return best


## Node path from one floor point to another with the closed aisle's lanes taken out, or [] if none.
static func path(from: Vector3, to: Vector3, closed := "") -> Array:
	var start := nearest(from)
	var goal := nearest(to)
	if not closed.is_empty() and (_in_aisle(start, closed) or _in_aisle(goal, closed)):
		return []
	var came := {start: -1}
	var queue := [start]
	while not queue.is_empty():
		var node: int = queue.pop_front()
		if node == goal:
			var route := []
			while node >= 0:
				route.push_front(NODES[node])
				node = came[node]
			return route
		for edge: Array in EDGES:
			if edge[2] == closed and not closed.is_empty():
				continue
			for side: int in 2:
				var next: int = edge[1 - side]
				if edge[side] == node and not came.has(next):
					came[next] = node
					queue.append(next)
	return []


## True when every point can still be reached from the start with the aisle closed.
static func reachable(closed: String, start: Vector3, points: Array) -> bool:
	return points.all(func(at: Vector3) -> bool: return not path(start, at, closed).is_empty())


## A node in the middle of the closed aisle is cut off along with it.
static func _in_aisle(node: int, aisle: String) -> bool:
	return aisle_of(NODES[node]) == aisle
