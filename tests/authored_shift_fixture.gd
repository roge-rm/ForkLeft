extends RefCounted

const Career := preload("res://scripts/career.gd")


# Keep the original paths for scripted driving tests. Generation and migration have their own checks.
static func write(path: String, state: Dictionary, offers: Array) -> Error:
	var fixture := state.duplicate(true)
	fixture.offers = offers
	fixture.board_version = Career.BOARD_VERSION
	fixture.economy_version = Career.Economy.VERSION
	fixture.board_seed = 6241
	fixture.board = {}
	fixture.seen_jobs = {}
	fixture.recent_jobs = []
	fixture.invoice_shift = {}
	var save := ConfigFile.new()
	save.set_value("career", "state", fixture)
	return save.save(path)
