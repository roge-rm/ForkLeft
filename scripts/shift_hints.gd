extends RefCounted

## First-time hints in career shifts, keyed by mechanic. A lesson names the matching Practice course
## by its label in the Practice menu (JobHUD.LESSON_LABELS).
const HINTS := {
	"drive_lock": {"text": "Slide off the side of the drive stick to lock speed. Brake to let go.",
		"lesson": "Drive lock"},
	"traffic": {"text": "Stop at crossings and wait for the lane to clear."},
	"side_shift": {"text": "Use the fork pad to shift and space the forks to fit the slots.", "lesson": "Fork fit"},
	"stamp": {"text": "Back into Check-in, lower the forks, park, then tap Stamp manifest.", "lesson": "Trailer stamp"},
	"reach": {"text": "Push the fork pad up to slide the mast out, down to bring it back.", "lesson": "Reach slide"},
	"locks": {"text": "Lower the spreader onto the container, then tap Locks.", "lesson": "Container locks"},
	"raised": {"text": "Raised stand. Lift the forks to its height before you drive in.", "lesson": "Shelf lift"},
	"fragile": {"text": "Fragile load. Set it down gently, a hard knock writes it off."},
}
## Hints that show a moment after the shift starts, from what the job asks for.
const AT_START := ["side_shift", "reach", "locks", "raised", "fragile"]
## Seconds into a shift before a start hint shows.
const START_DELAY := 1.5
## Seconds of steady driving before the drive lock hint.
const DRIVE_LOCK_AFTER := 4.0


static func text(key: String) -> String:
	return HINTS[key].text


static func lesson(key: String) -> String:
	return HINTS[key].get("lesson", "")


## Mechanics a job uses, from its terms alone.
static func mechanics(contract: Dictionary) -> Array[String]:
	var found: Array[String] = []
	if contract.is_empty() or contract.get("orientation", false):
		return found
	var container: bool = contract.get("cargo_kind", "") == "container"
	if contract.get("yard", false):
		found.append("traffic")
	if contract.has("fork_fit"):
		found.append("side_shift")
	if contract.get("dock_check_in", false):
		found.append("stamp")
	if contract.get("high_bay", false):
		found.append("reach")
	if container:
		found.append("locks")
	if not container:
		for at: Vector3 in contract.get("pickups", []) + contract.get("drops", []):
			if at.y >= 0.3 and not contract.get("rough_yard", false):
				found.append("raised")
				break
	if contract.has("damage_speed") or contract.get("cargo_kind", "") == "glass":
		found.append("fragile")
	return found
