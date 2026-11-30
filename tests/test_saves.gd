extends SceneTree
## Tests for saved games. Run from the project folder:
##   godot --headless --script res://tests/test_saves.gd
## Prints each test and exits with code 1 if any fail.
##
## The fixtures in tests/saves/ are real web game saves, with the state the web game
## loaded from each one (see tools/save_fixtures/make_fixtures.js).

const SAVES_FOLDER := "res://tests/saves/"
const TEST_PATH := "user://test_save.json"
const TOLERANCE := 1e-9

## What a missing field means in an older save.
const DEFAULTS := {"st": "carp", "sp": "carp", "value": 1.0, "n": 1.0, "speed": 1.0, "hour": 8.0, "kind": "info"}

var _failures := 0


func _init() -> void:
	var fixture_names: Array[String] = []
	for file_name in DirAccess.get_files_at(SAVES_FOLDER):
		if file_name.ends_with(".json"):
			fixture_names.append(file_name.get_basename())
	_check("found the fixtures", fixture_names.size() >= 13, "only %d" % fixture_names.size())
	for fixture_name in fixture_names:
		_test_fixture(fixture_name)
	_test_round_trip_is_stable()
	_test_rejected_saves()
	_test_files()
	print("%s" % ("All tests passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(0 if _failures == 0 else 1)


## An old save loads to the same state as in the web game, and plays on the same way.
func _test_fixture(fixture_name: String) -> void:
	var text := FileAccess.get_file_as_string(SAVES_FOLDER + fixture_name + ".json")
	var expected: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVES_FOLDER + "expected/" + fixture_name + ".json"))
	var result := SaveGame.from_text(text)
	_check(fixture_name + ": loads", result.ok, result.get("why", ""))
	if not result.ok:
		return
	var state: GameState = result.state
	var loaded: Dictionary = expected.loaded
	_check(fixture_name + ": remembers the pause setting", result.pause_while_menus_open == loaded.get("pauseMenus"))
	# These are meant to differ: the version, the moved setting and the dropped aerator count.
	loaded.v = float(GameState.SAVE_VERSION)
	loaded.erase("pauseMenus")
	loaded.aer.erase("n")
	if loaded.get("stockSeed") == null:
		loaded.stockSeed = loaded.seed
	var saved_again: Dictionary = JSON.parse_string(SaveGame.to_text(state))
	_check(fixture_name + ": same state as the web game", true, "", _first_difference(loaded, saved_again, "save"))

	var simulation := Simulation.new()
	simulation.load_state(state)
	for expected_day: Dictionary in expected.days:
		for hour in 24:
			simulation.advance(60.0)
		var difference := _first_difference(expected_day, JSON.parse_string(JSON.stringify(BalanceRunner.snapshot(simulation), "", false, true)), "day %d" % expected_day.day, 1e-6)
		if difference != "":
			_check(fixture_name + ": plays on like the web game", false, difference)
			return
	_check(fixture_name + ": plays on like the web game", true)


## Saving and loading again changes nothing.
func _test_round_trip_is_stable() -> void:
	var simulation := Simulation.new()
	simulation.new_game(1)
	simulation.fish_rules.buy_pack("singles")
	for hour in 24 * 10:
		simulation.advance(60.0)
	simulation.advance(17.25)   # Part-way through an hour.
	var first_text := SaveGame.to_text(simulation.state)
	var second_text := SaveGame.to_text(SaveGame.from_text(first_text).state)
	_check("round trip: nothing changes", true, "", _first_difference(JSON.parse_string(first_text), JSON.parse_string(second_text), "save"))


func _test_rejected_saves() -> void:
	var good_text := SaveGame.to_text(_new_state())
	_check("rejects text that isn't JSON", not SaveGame.from_text("hello {").ok)
	_check("rejects an empty file", not SaveGame.from_text("").ok)
	_check("rejects some other JSON", not SaveGame.from_text("{\"v\": 7}").ok)
	_check("rejects a half-written save", not SaveGame.from_text(good_text.left(good_text.length() / 2)).ok)
	var newer: Dictionary = JSON.parse_string(good_text)
	newer.v = GameState.SAVE_VERSION + 1
	_check("rejects a save from a newer game", not SaveGame.from_text(JSON.stringify(newer)).ok)
	for damaged_field: String in ["v", "fish", "records", "water", "fence", "money", "aer", "inbox"]:
		var damaged: Dictionary = JSON.parse_string(good_text)
		damaged[damaged_field] = "oops"
		_check("rejects a save with damaged " + damaged_field, not SaveGame.from_text(JSON.stringify(damaged)).ok)


func _test_files() -> void:
	var unreadable_path := TEST_PATH.get_basename() + ".unreadable.json"
	_check("no save to begin with", not SaveGame.exists(TEST_PATH) and not SaveGame.read(TEST_PATH).ok)
	var state := _new_state()
	state.lake_name = "Mill Pool, \"the\" lake £"
	_check("writes a save", SaveGame.write(state, TEST_PATH) == OK)
	state.money = 1234.5
	_check("writes over a save", SaveGame.write(state, TEST_PATH) == OK)
	var result := SaveGame.read(TEST_PATH)
	_check("reads it back", result.ok and result.state.money == 1234.5 and result.state.lake_name == state.lake_name)
	_check("leaves no temporary file", not FileAccess.file_exists(TEST_PATH + ".new"))
	var file := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string("broken")
	file.close()
	_check("won't read a broken save", not SaveGame.read(TEST_PATH).ok)
	_check("keeps a copy of a broken save", FileAccess.get_file_as_string(unreadable_path) == "broken")
	DirAccess.remove_absolute(TEST_PATH)
	DirAccess.remove_absolute(unreadable_path)


func _new_state() -> GameState:
	var simulation := Simulation.new()
	simulation.new_game(1)
	return simulation.state


## Where two parsed JSON values first differ, or "" if they match. A missing field
## matches its default, because older saves leave fields out.
func _first_difference(expected: Variant, actual: Variant, where: String, tolerance: float = TOLERANCE) -> String:
	if expected is Dictionary and actual is Dictionary:
		for key: String in expected:
			var difference := _first_difference(expected[key], actual.get(key), where + "." + key, tolerance)
			if difference != "":
				return difference
		for key: String in actual:
			if not expected.has(key) and not _is_default(key, actual[key]):
				return "%s.%s: not expected, got %s" % [where, key, str(actual[key]).left(80)]
		return ""
	if expected is Array and actual is Array:
		if expected.size() != actual.size():
			return "%s: expected %d items, got %d" % [where, expected.size(), actual.size()]
		for i in expected.size():
			var difference := _first_difference(expected[i], actual[i], "%s[%d]" % [where, i], tolerance)
			if difference != "":
				return difference
		return ""
	if expected is float and actual is float:
		if absf(expected - actual) <= tolerance * maxf(1.0, absf(expected)):
			return ""
	elif typeof(expected) == typeof(actual) and expected == actual:
		return ""
	elif (expected == null or actual == null) and _is_default("", actual if expected == null else expected):
		return ""
	return "%s: expected %s, got %s" % [where, str(expected).left(80), str(actual).left(80)]


func _is_default(key: String, value: Variant) -> bool:
	return not value or (DEFAULTS.has(key) and DEFAULTS[key] == value)


func _check(test_name: String, passed: bool, details: String = "", difference: String = "") -> void:
	if passed and difference == "":
		print("  ok    ", test_name)
		return
	_failures += 1
	print("  FAIL  %s  %s%s" % [test_name, details, difference])
