class_name SaveMigrations
extends RefCounted
## Brings an old save up to the newest format, one version at a time.
##
## Works on the save as plain data (the Dictionary parsed from its JSON), before
## SaveCodec turns it into a GameState. v1 to v7 are the web game's own steps from
## its load() function, so any web save can be loaded here; v8 is the first Godot format.
## Field names are the web game's short ones ("rep", "lb"...) so both games' saves line up.

const NEWEST_VERSION := GameState.SAVE_VERSION
## The fields the newest version must have, by type. Lists hold Dictionaries unless noted.
const REQUIRED_NUMBERS: Array[String] = ["seed", "day", "min", "money", "nextFish", "nextShoal", "nextMsg", "peakPct", "poachWarn"]
const REQUIRED_LISTS: Array[String] = ["swims", "fish", "shoals", "anglers", "bookings", "requests", "reviews", "inbox", "incidents"]
const REQUIRED_GROUPS: Array[String] = ["aer", "records", "prices", "ledger", "water", "otter", "sec"]
const OLD_DAYS_PER_YEAR := 365   ## Up to v2 a game year was 365 days.


## Upgrades the save in place. Returns {"ok": true}, or {"ok": false, "why": String}
## if it isn't a save we can read.
static func upgrade(save: Dictionary) -> Dictionary:
	if not save.get("swims") is Array or not _is_number(save.get("v")):
		return {"ok": false, "why": "This isn't a Fishery Tycoon save"}
	if int(save.v) > NEWEST_VERSION:
		return {"ok": false, "why": "This save is from a newer version of the game"}
	if not _has_right_types(save, false):
		return {"ok": false, "why": "This save is damaged"}
	for required_number: String in ["seed", "day", "min", "money"]:
		if not _is_number(save.get(required_number)):
			return {"ok": false, "why": "This save is damaged"}

	if int(save.v) == 1:
		_add_starting_fish(save)
		save.v = 2
	if int(save.v) >= 2 and not save.get("fish") is Array:
		return {"ok": false, "why": "This save is damaged"}
	if int(save.v) == 2:
		_shorten_years(save)
		save.v = 3
	if int(save.v) == 3:
		_add_anglers(save)
		save.v = 4
	if int(save.v) == 4:
		_add_business(save)
		save.v = 5
	if int(save.v) == 5:
		_add_business(save)
		_add_lake(save)
		save.v = 6
	if int(save.v) == 6:
		_mark_every_fish_as_seen(save)
		save.v = 7
	if int(save.v) == 7:
		if not save.get("records") is Dictionary or not save.get("prices") is Dictionary:
			return {"ok": false, "why": "This save is damaged"}
		# The web game runs these on every load, because features were added to
		# v7 without changing its number (other species, aerator positions...).
		_add_business(save)
		_add_lake(save)
		_place_unplaced_aerators(save)
		save.v = 8
	if int(save.v) != NEWEST_VERSION or not _has_right_types(save, true):
		return {"ok": false, "why": "This save is damaged"}
	return {"ok": true}


## v1 had no fish: give the lake its starting stock.
static func _add_starting_fish(save: Dictionary) -> void:
	_set_if_missing(save, "stockSeed", save.seed)
	var simulation := _scratch_simulation(save)
	simulation.state.stock_seed = int(save.stockSeed)
	simulation.fish_rules.add_starting_stock()
	var with_stock := SaveCodec.encode(simulation.state)
	for key: String in ["fish", "nextFish", "feed", "spawnYr", "lastNet", "closed"]:
		save[key] = with_stock[key]


## v2 to v3: years went from 365 days to 120.
static func _shorten_years(save: Dictionary) -> void:
	save.day = _convert_old_day(int(save.day))
	for fish: Dictionary in save.fish:
		fish.stocked = _convert_old_day(int(fish.stocked))
		for weighing: Array in fish.hist:
			weighing[0] = _convert_old_day(int(weighing[0]))


static func _convert_old_day(old_day: int) -> int:
	var years := floori(float(old_day) / OLD_DAYS_PER_YEAR)
	return years * GameDefs.DAYS_PER_YEAR + JsCompat.round_to_int((old_day % OLD_DAYS_PER_YEAR) / GameDefs.YEAR_SCALE)


## v3 to v4, the web game's initAnglers().
static func _add_anglers(save: Dictionary) -> void:
	_set_if_missing(save, "rep", 30)
	_set_if_missing(save, "anglers", [])
	_set_if_missing(save, "nextAngler", 1)
	_set_if_missing(save, "records", {"big": null, "vars": {}, "top": [], "log": [], "sp": {}})
	_set_if_missing(save, "stats", {})


## v4 to v5, the web game's initBiz(). Also adds species to saves from before there were any but carp.
static func _add_business(save: Dictionary) -> void:
	_set_if_missing(save, "prices", GameState.new().ticket_prices)
	_set_if_missing(save, "peakPct", 20)
	for list_name: String in ["bookings", "reviews", "requests", "inbox", "shoals"]:
		_set_if_missing(save, list_name, [])
	_set_if_missing(save, "ledger", {})
	_set_if_missing(save, "autoAccept", false)
	_set_if_missing(save, "nextMsg", 1)
	_set_if_missing(save, "nextShoal", 1)
	for fish: Dictionary in save.fish:
		_set_if_missing(fish, "sp", "carp")
	if not save.get("records") is Dictionary:
		return
	var records: Dictionary = save.records
	_set_if_missing(records, "sp", {})
	if records.get("big") != null and not records.sp.has("carp"):
		var carp_record: Dictionary = records.big.duplicate()
		carp_record.sp = "carp"
		records.sp.carp = carp_record
	for list_name: String in ["top", "log"]:
		if records.get(list_name) != null:
			for record: Dictionary in records[list_name]:
				_set_if_missing(record, "sp", "carp")
	for species: String in records.sp:
		records.sp[species].sp = species


## v5 to v6, the web game's initLake().
static func _add_lake(save: Dictionary) -> void:
	_set_if_missing(save, "water", {"do": 8.5, "algae": 0.2, "hist": [], "low": 8.5, "alert": 0})
	_set_if_missing(save, "aer", {"n": 0, "mode": "auto", "on": false})
	_set_if_missing(save, "fence", Simulation.starting_fence(int(save.seed)))
	_set_if_missing(save, "otter", {"state": "none", "seg": -1, "quiet": 0})
	_set_if_missing(save, "sec", {"gate": false, "cctv": false, "bailiff": false})
	_set_if_missing(save, "poachWarn", -99)
	_set_if_missing(save, "incidents", [])


## v6 to v7: stock became hidden. Fish the player already had count as just netted.
static func _mark_every_fish_as_seen(save: Dictionary) -> void:
	for fish: Dictionary in save.fish:
		fish.seen = [save.day, JsCompat.round_to_places(fish.lb, 2)]
		fish.how = "net"
		fish.seenHp = fish.health
		fish.obs = fish.hist.duplicate(true) if fish.get("hist") != null else []
	save.lastNet = null
	save.closed = null


## v7 to v8: older v7 saves only counted aerators; put them where the web game does,
## at the deepest spots. From v8 on the positions are the only record of them.
static func _place_unplaced_aerators(save: Dictionary) -> void:
	if not save.aer.get("pos") is Array:
		var simulation := _scratch_simulation(save)
		simulation.lake_rules.place_starting_aerators(int(save.aer.get("n", 0)))
		save.aer.pos = simulation.state.aerators.positions.map(
			func(cell: Vector2i) -> Dictionary: return {"x": cell.x, "y": cell.y})
	save.aer.erase("n")


## A throwaway Simulation on this save's map, for steps that need the game rules.
static func _scratch_simulation(save: Dictionary) -> Simulation:
	var simulation := Simulation.new()
	var state := GameState.new()
	state.map_seed = int(save.seed)
	state.day = int(save.day)
	simulation.load_state(state)
	return simulation


## JavaScript's `save.key = save.key ?? value`: null counts as missing.
static func _set_if_missing(target: Dictionary, key: String, value: Variant) -> void:
	if target.get(key) == null:
		target[key] = value


## Whether every field we rely on holds the right sort of value. Older saves don't have
## them all yet, so missing ones only matter with is_complete.
static func _has_right_types(save: Dictionary, is_complete: bool) -> bool:
	for key in REQUIRED_NUMBERS:
		if not _is_number(save.get(key)) and (is_complete or save.get(key) != null):
			return false
	for key in REQUIRED_GROUPS:
		if not save.get(key) is Dictionary and (is_complete or save.get(key) != null):
			return false
	for key in REQUIRED_LISTS:
		var list: Variant = save.get(key)
		if list is Array:
			if not list.all(func(item: Variant) -> bool: return item is Dictionary):
				return false
		elif is_complete or list != null:
			return false
	var fence: Variant = save.get("fence")
	if fence is Array:
		return fence.size() == GameDefs.FENCE_SECTIONS and fence.all(_is_number)
	return fence == null and not is_complete


static func _is_number(value: Variant) -> bool:
	return value is int or value is float
