extends SceneTree
## Tests for the Game, Events and Settings autoloads. Run from the project folder:
##   godot --headless --script res://tests/test_game_loop.gd
## Prints each test and exits with code 1 if any fail.

const TEST_SETTINGS_PATH := "user://test_settings.cfg"

var _failures := 0
var _game: Node
var _events: Node
var _settings: Node


func _initialize() -> void:
	# The autoloads are added just after this, so wait for them. A --script run can't use
	# their global names, so find the nodes.
	await process_frame
	_game = root.get_node("Game")
	_events = root.get_node("Events")
	_settings = root.get_node("Settings")
	_game.set_process(false)   # The tests move time themselves.
	_settings.path = TEST_SETTINGS_PATH
	_settings.load_settings()
	_game.simulation.new_game(1)
	_test_every_sim_event_has_a_signal()
	_test_events_are_sent_out()
	_test_record_broken()
	_test_falling_tree_sound()
	_test_slowing_down()
	_test_menu_pause()
	await _test_process_respects_pause()
	_test_settings()
	DirAccess.remove_absolute(TEST_SETTINGS_PATH)
	print("All tests passed" if _failures == 0 else "%d FAILED" % _failures)
	quit(0 if _failures == 0 else 1)


## Reads the sim's source for its event types, so a new one can't be forgotten.
func _test_every_sim_event_has_a_signal() -> void:
	var types := {}
	var finder := RegEx.create_from_string("append\\(\\{\"type\": \"(\\w+)\"")
	for path: String in ["res://sim/simulation.gd", "res://sim/rules/angler_rules.gd", "res://sim/rules/fish_rules.gd", "res://sim/rules/lake_rules.gd", "res://sim/rules/threat_rules.gd"]:
		for found in finder.search_all(FileAccess.get_file_as_string(path)):
			types[found.get_string(1)] = true
	var handled := FileAccess.get_file_as_string("res://autoload/events.gd")
	var missing: Array = types.keys().filter(func(type: String) -> bool: return not handled.contains("\t\t\"%s\":" % type))
	_check("every sim event has a signal (%d types)" % types.size(), types.size() >= 29 and missing.is_empty(), str(missing))


## Plays a busy lake and counts the signals, which must match what the sim reported.
func _test_events_are_sent_out() -> void:
	var counts := {"angler_arrived": 0, "angler_left": 0, "fish_caught": 0, "day_started": 0, "season_changed": 0, "booking_requested": 0}
	var arguments := {"angler_arrived": 2, "angler_left": 3, "fish_caught": 5, "day_started": 0, "season_changed": 0, "booking_requested": 1}
	for signal_name: String in counts:
		var count_one := func() -> void: counts[signal_name] += 1
		var argument_count: int = arguments[signal_name]
		_events.connect(signal_name, count_one.unbind(argument_count) if argument_count > 0 else count_one)
	var simulation: Simulation = _game.simulation
	for map_tile in simulation.map_tiles:
		if simulation.state.swims.size() < 6 and simulation.can_place_swim(map_tile.cell()).ok:
			simulation.place_swim(map_tile.cell())
	# Accept bookings as they arrive, as a listener that changes the sim would.
	_events.booking_requested.connect(func(request: Booking) -> void: simulation.angler_rules.accept_request(request.id))
	for hour in 24 * 40:
		_game.advance_time(60.0)
	var stats := simulation.current_year_stats()
	_check("a signal for each arrival", counts.angler_arrived == stats.sessions and stats.sessions > 10, str(counts))
	_check("a signal for each catch", counts.fish_caught == stats.catches and stats.catches > 10, str(counts))
	_check("a signal for each departure", counts.angler_left == stats.sessions - simulation.state.anglers.size(), str(counts))
	_check("a signal for each day and season", counts.day_started == 40 and counts.season_changed == 1, str(counts))
	_check("booking requests are sent out", counts.booking_requested > 5, str(counts))


func _test_record_broken() -> void:
	var broken: Array[CatchRecord] = []
	_events.record_broken.connect(func(record: CatchRecord, _previous: CatchRecord, _fish: Fish) -> void: broken.append(record))
	var event := {"type": "catch", "record": CatchRecord.new(), "angler": Angler.new(), "fish": null, "previous_record": null, "is_first_catch": false}
	for flags: Array in [[false, true], [true, false], [true, true]]:
		_events.emit_event(event.merged({"is_species_record": flags[0], "is_notable": flags[1]}, true))
	_check("record_broken only for notable species records", broken.size() == 1)


func _test_falling_tree_sound() -> void:
	var sound := root.get_node("Sound")
	sound._effects_player.stream = null
	_events.emit_event({"type": "tree_fell", "section": 3})
	_check("a tree on the fence plays the demolition sound", sound._effects_player.stream == sound.FENCE_BREAK)


func _test_slowing_down() -> void:
	var tip_offs: Array[bool] = []
	_events.poacher_tip_off.connect(func() -> void: tip_offs.append(true))
	for kind: String in ["raid", "tip_off"]:
		_game.speed = 50
		_game.simulation.debug_event(kind)
		_game.advance_time(1.0)
		_check("a %s drops the speed to 1x" % kind, _game.speed == 1)
		_game.simulation.state.raid = null
	_game.speed = 0
	_game.simulation.debug_event("tip_off")
	_game.advance_time(1.0)
	_check("a tip-off doesn't unpause the game", _game.speed == 0 and tip_offs.size() == 2)
	_game.speed = 1


func _test_menu_pause() -> void:
	var changes: Array[bool] = []
	_game.menu_pause_changed.connect(func(is_paused: bool) -> void: changes.append(is_paused))
	var menu := Node.new()
	var second_menu := Node.new()
	root.add_child(menu)
	root.add_child(second_menu)
	_check("running to begin with", _game.is_running())
	_game.menu_opened(menu)
	_game.menu_opened(menu)
	_check("a menu stops time", not _game.is_running() and _game.speed == 1)
	_game.menu_opened(second_menu)
	_game.menu_closed(menu)
	_check("still stopped while another menu is open", not _game.is_running())
	_game.menu_closed(second_menu)
	_game.menu_closed(second_menu)
	_check("starts again when the last menu closes", _game.is_running() and changes == [true, false], str(changes))
	_game.menu_opened(menu)
	_game.speed = 0
	_game.menu_closed(menu)
	_check("the player's own pause stays", not _game.is_running())
	_game.speed = 1

	_game.menu_opened(menu)
	_settings.pause_while_menus_open = false
	_check("turning the setting off starts time", _game.is_running())
	_game.menu_opened(second_menu, true)
	_check("the title and record screens pause anyway", not _game.is_running())
	second_menu.free()
	_check("a removed menu counts as closed", _game.is_running())
	_settings.pause_while_menus_open = true
	_check("turning the setting on stops time", not _game.is_running())
	menu.free()
	_check("and that one closes too", _game.is_running())


## The real frame loop, rather than advance_time().
func _test_process_respects_pause() -> void:
	var menu := Node.new()
	root.add_child(menu)
	_game.set_process(true)
	_game.menu_opened(menu)
	var minutes_before := _total_minutes()
	for frame in 5:
		await process_frame
	_check("frames don't move time in a menu", _total_minutes() == minutes_before)
	menu.free()
	for frame in 5:
		await process_frame
	_check("frames move time outside menus", _total_minutes() > minutes_before)
	_game.set_process(false)


func _total_minutes() -> float:
	return _game.simulation.state.day * 1440.0 + _game.simulation.state.minute_of_day


func _test_settings() -> void:
	_settings.pause_while_menus_open = false
	_settings.path = "user://no_such_settings.cfg"
	_settings.load_settings()
	_check("defaults without a settings file", _settings.pause_while_menus_open)
	_settings.path = TEST_SETTINGS_PATH
	_settings.load_settings()
	_check("settings are kept", not _settings.pause_while_menus_open)
	_settings.pause_while_menus_open = true
	_settings.load_settings()
	_check("changed settings are kept", _settings.pause_while_menus_open)
	_check("music is on at half volume to start with", _settings.is_music_on and _settings.music_volume == 0.5)
	_settings.is_music_on = false
	_settings.music_volume = 0.25
	var music_bus := AudioServer.get_bus_index(&"Music")
	_check("music settings reach the bus", AudioServer.is_bus_mute(music_bus) and is_equal_approx(AudioServer.get_bus_volume_linear(music_bus), 0.25))
	_settings.is_music_on = true
	_settings.music_volume = 3.0
	_check("volume is limited", _settings.music_volume == 1.0 and not AudioServer.is_bus_mute(music_bus))
	_settings.is_music_on = false
	_settings.load_settings()
	_check("music settings are kept", not _settings.is_music_on and _settings.music_volume == 1.0)


func _check(test_name: String, passed: bool, details: String = "") -> void:
	if not passed:
		_failures += 1
	print("  %s  %s  %s" % ["ok  " if passed else "FAIL", test_name, "" if passed else details])
