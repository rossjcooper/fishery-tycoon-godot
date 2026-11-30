extends SceneTree
## Tests for what happens on the lake: bite alarms, pop-ups, ripples and light. Run from the project folder:
##   godot --headless --script res://tests/test_lake_view.gd
## Prints each test and exits with code 1 if any fail.

var _failures := 0
var _game: Node
var _events: Node
var _main: Node
var _view: Node2D


func _initialize() -> void:
	# The autoloads are added just after this, so wait for them. A --script run can't use
	# their global names, so find the nodes.
	await process_frame
	_game = root.get_node("Game")
	_events = root.get_node("Events")
	_game.set_process(false)   # The tests move time themselves.
	_game.save_path = "user://no_such_folder/never_saved.json"   # never the player's save
	_game.simulation.new_game(1)
	_main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(_main)
	_main.get_node("Hud/TitleScreen").close()
	_game.autosave_enabled = false
	_view = _main.get_node("LakeView")
	_add_anglers()
	await process_frame
	await process_frame
	await _test_bite_alarms()
	_test_pop_ups()
	_test_light()
	await _test_bivvy_glow()
	await _test_new_game_clears_up()
	print("All tests passed" if _failures == 0 else "%d FAILED" % _failures)
	quit(0 if _failures == 0 else 1)


## Peg 1: carp angler on a day ticket. Peg 2: float angler. Peg 3: carp angler overnight.
func _add_anglers() -> void:
	var simulation: Simulation = _game.simulation
	for map_tile in simulation.map_tiles:
		if simulation.state.swims.size() < 3 and simulation.can_place_swim(map_tile.cell()).ok:
			simulation.place_swim(map_tile.cell())
	for index in 3:
		var angler := Angler.new()
		angler.id = index + 1
		angler.name = "Angler %d" % (index + 1)
		angler.peg = index + 1
		angler.style = "float" if index == 1 else "carp"
		angler.ticket_type = "h24" if index == 2 else "day"
		simulation.state.anglers.append(angler)
	simulation.state.minute_of_day = 720.0


func _catch(peg: int, fish_name: String = "", is_notable_record: bool = false) -> void:
	var record := CatchRecord.new()
	record.species = "bream"
	record.fish_name = fish_name
	record.weight_lb = 9.5
	record.peg = peg
	_events.fish_caught.emit(record, _game.simulation.state.anglers[peg - 1], null, is_notable_record, false)
	if is_notable_record:
		_events.record_broken.emit(record, null, null)


func _test_bite_alarms() -> void:
	var lights: Dictionary = _view._bite_lights
	_check("carp anglers have two alarm lights, float anglers none", lights.has(1) and lights[1].size() == 2 and not lights.has(2) and lights.has(3))
	_check("lights are off to start with", _lit_rods(1).is_empty())
	_catch(1)
	_catch(2)
	_view._flash_bite_lights()
	var rod: int = _view._bites[1].rod
	_check("a bite lights that rod", _lit_rods(1) == [rod], str(_lit_rods(1)))
	_check("only that angler's", _lit_rods(3).is_empty() and not _view._bites.has(2))
	_view._bites[1].started -= 110
	_view._flash_bite_lights()
	_check("it flashes off", _lit_rods(1).is_empty())
	_view._bites[1].started -= 110
	_view._dynamic_key = ""   # something else changed, so the swims are drawn again
	await process_frame
	_view._bites[1].started = Time.get_ticks_msec() - 220
	_view._flash_bite_lights()
	_check("and carries on when the swims are drawn again", _lit_rods(1) == [rod], str(_lit_rods(1)))
	_view._bites[1].started -= 4500
	_view._flash_bite_lights()
	_check("and stops", _lit_rods(1).is_empty() and _view._bites.is_empty())


func _lit_rods(angler_id: int) -> Array:
	var lights: Array = _view._bite_lights[angler_id]
	return range(lights.size()).filter(func(rod: int) -> bool: return lights[rod].visible)


func _test_pop_ups() -> void:
	var pop_ups: Node2D = _view.pop_ups
	var state: GameState = _game.simulation.state
	pop_ups.clear()
	_view.ripples.clear()
	_events.angler_arrived.emit(state.anglers[0], 25)
	_check("money paid", _newest().text == "Angler 1 · +£25" and _newest().kind == LakePopUp.Kind.CASH, _newest().text)
	_catch(1)
	_check("a fish", _newest().text == "Bream 9lb 8oz" and _newest().kind == LakePopUp.Kind.FISH, _newest().text)
	_check("with rings on the water", _view.ripples._ages.size() == 3)   # cleared ones linger until the frame ends
	_catch(2, "Two Tone", true)
	_check("a named record fish", _newest().text == "Two Tone 9lb 8oz" and _newest().kind == LakePopUp.Kind.RECORD, _newest().text)
	_events.angler_left.emit(state.anglers[0], 2, 9.5)
	_check("a happy face", _newest().kind == LakePopUp.Kind.HAPPY and _newest().bubble.visible and not _newest().pill.visible)
	_events.angler_left.emit(state.anglers[1], 0, 0.0)
	_check("a sad face", _newest().kind == LakePopUp.Kind.SAD)
	var booking := Booking.new()
	booking.angler_name = "Sam"
	booking.peg = 1
	_events.booking_not_shown_up.emit(booking)
	_check("a no-show", _newest().text == "Sam didn't show" and _newest().kind == LakePopUp.Kind.INFO, _newest().text)
	for extra in 20:
		_events.angler_arrived.emit(state.anglers[0], extra)
	_check("never more than ten", pop_ups.get_child_count() == 10)
	var count := pop_ups.get_child_count()
	state.anglers[0].peg = 99
	_events.angler_arrived.emit(state.anglers[0], 25)
	state.anglers[0].peg = 1
	_check("nothing for a swim that's gone", pop_ups.get_child_count() == count)
	var oldest: LakePopUp = pop_ups.get_child(0)
	oldest._process(LakePopUp.SECONDS - 0.4)
	_check("they fade", is_equal_approx(oldest.modulate.a, 0.5), str(oldest.modulate.a))
	oldest._process(0.5)
	_check("and go", oldest.is_queued_for_deletion())


func _newest() -> LakePopUp:
	return _view.pop_ups.get_child(-1)


func _test_light() -> void:
	var light: GDScript = load("res://scenes/lake/lake_light.gd")
	for case: Array in [[0.0, 0.5], [5.0, 0.5], [6.0, 0.25], [7.0, 0.0], [12.0, 0.0], [19.0, 0.0], [20.0, 0.25], [21.0, 0.5], [23.0, 0.5]]:
		_check("night at %s" % case[0], is_equal_approx(light.night_strength(case[0]), case[1]), str(light.night_strength(case[0])))
	for case: Array in [[12.0, 0.0], [6.5, 0.16], [19.5, 0.16], [18.85, 0.08]]:
		_check("warm light at %s" % case[0], is_equal_approx(light.warm_strength(case[0]), case[1]), str(light.warm_strength(case[0])))
	var weather := WeatherReport.new()
	for case: Array in [["Sunny", 0.0, 0.0], ["Cloudy", 0.0, 0.08], ["Rain", 0.8, 0.16], ["Showers", 0.0, 0.03], ["Showers", 0.5, 0.12], ["Fog", 0.0, 0.05]]:
		weather.type = case[0]
		weather.wetness = case[1]
		_check("%s gloom" % case[0], light.gloom_strength(weather) == case[2])


func _test_bivvy_glow() -> void:
	var glows := _main.get_node("LakeLight/GlowLayer/Glows")
	_check("no glow by day", _view.bivvy_glow_positions.is_empty() and glows.get_child_count() == 0)
	_game.simulation.state.minute_of_day = 23.0 * 60.0
	await process_frame
	await process_frame
	_check("the overnight angler's bivvy glows at night", _view.bivvy_glow_positions.size() == 1 and glows.get_child_count() == 1)
	_check("alarm lights work from the bivvy too", _view._bite_lights[3].size() == 2)
	_check("drawn over the dark, under the HUD", _main.get_node("LakeLight").layer < _main.get_node("LakeLight/GlowLayer").layer and _main.get_node("LakeLight/GlowLayer").layer < _main.get_node("Hud").layer)


func _test_new_game_clears_up() -> void:
	_catch(1)
	_game.new_game()
	await process_frame
	await process_frame
	_check("a new game clears the lake", _view.pop_ups.get_child_count() == 0 and _view.ripples.get_child_count() == 0 and _view._bites.is_empty() and _view.bivvy_glow_positions.is_empty() and _main.get_node("LakeLight/GlowLayer/Glows").get_child_count() == 0)


func _check(what: String, passed: bool, detail: String = "") -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what if passed or detail == "" else "%s: %s" % [what, detail]])
	if not passed:
		_failures += 1
