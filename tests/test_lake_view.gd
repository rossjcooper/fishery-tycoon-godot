extends SceneTree
## Tests for what happens on the lake: fish shadows, leaps, bite alarms, pop-ups, ripples and light. Run from the project folder:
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
	_test_fish_shadows()
	_test_swimming()
	_test_gasping()
	_test_leaps()
	_test_every_frame_lists_its_gear()
	_test_weather()
	_test_sparkles()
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


func _test_fish_shadows() -> void:
	var shadows: Node2D = _view.fish_shadows
	var state: GameState = _game.simulation.state
	var wanted: Dictionary = shadows._choose_fish()
	_check("as many shadows as the stock calls for", shadows._shadows.size() == wanted.size() and wanted.size() > 0, "%d of %d" % [shadows._shadows.size(), wanted.size()])
	var single_fish := wanted.keys().filter(func(shadow_name: String) -> bool: return shadow_name.begins_with("fish"))
	_check("up to 14 single fish", single_fish.size() == mini(14, ceili(state.fish.size() * 0.6)), str(single_fish.size()))
	_check("up to 12 from shoals", wanted.size() - single_fish.size() <= 12)
	for species: String in GameDefs.SPECIES:
		_check("there's a %s sprite" % species, SpriteSheet.load_sheet("fish_shadows").has_frame("shadow_%s_8" % species))
	# A well-stocked lake shows the same 14 each time it looks.
	var first_fish: Fish = state.fish[0]
	for extra in 30:
		var fish := Fish.new()
		fish.id = 9000 + extra
		fish.weight_lb = first_fish.weight_lb
		state.fish.append(fish)
	var full: Dictionary = shadows._choose_fish()
	var full_single := full.keys().filter(func(shadow_name: String) -> bool: return shadow_name.begins_with("fish"))
	_check("never more than 14 single fish", full_single.size() == 14, str(full_single.size()))
	_check("always the same ones", shadows._choose_fish().keys() == full.keys())
	state.fish.resize(state.fish.size() - 30)
	# One fish goes: the others stay where they are.
	var before := {}
	for shadow_name: String in shadows._shadows:
		before[shadow_name] = shadows._shadows[shadow_name].grid_position
	var gone: Fish = state.fish.filter(func(fish: Fish) -> bool: return wanted.has("fish %d" % fish.id))[0]
	state.fish.erase(gone)
	shadows._match_stock()
	var kept: Array = before.keys().filter(func(shadow_name: String) -> bool: return shadows._shadows.has(shadow_name))
	var moved := kept.filter(func(shadow_name: String) -> bool: return shadows._shadows[shadow_name].grid_position != before[shadow_name])
	_check("a lost fish's shadow goes", not shadows._shadows.has("fish %d" % gone.id))
	_check("and the rest don't jump", kept.size() >= before.size() - 2 and moved.is_empty(), "%d kept, %d moved" % [kept.size(), moved.size()])
	state.fish.append(gone)
	shadows._match_stock()
	var shadow: FishShadow = shadows._shadows["fish %d" % gone.id]
	var small := shadow.length_in_tiles
	gone.weight_lb += 10.0
	shadows._match_stock()
	_check("a bigger fish has a bigger shadow", is_equal_approx(shadow.length_in_tiles, small + 6.0 / 36.0))


func _test_swimming() -> void:
	var shadows: Node2D = _view.fish_shadows
	var strays := 0
	for step in 600:
		shadows._swim(0.1)
		for shadow: FishShadow in shadows._shadows.values():
			if not Rect2(0, 0, GameDefs.MAP_SIZE, GameDefs.MAP_SIZE).has_point(shadow.grid_position):
				strays += 1
	_check("a minute's swimming stays on the map", strays == 0)
	var shadow: FishShadow = shadows._shadows.values()[0]
	shadow.grid_position = Vector2(10, 10)
	shadow.target = Vector2(12, 10)
	shadow.heading = 0.0
	shadow.swim(0.1, 1.0)
	var warm := shadow.grid_position.x - 10.0
	shadow.grid_position = Vector2(10, 10)
	shadow.swim(0.1, 0.0)
	var cold := shadow.grid_position.x - 10.0
	_check("fish swim towards their target, faster in warm water", warm > cold and cold > 0.0, "%s, %s" % [warm, cold])
	shadow.heading = 0.0
	shadow.show_in_water(5.0)
	var nose := shadow.transform * Vector2(64, 0)
	_check("the shadow lies along the grid", is_equal_approx((nose - shadow.position).angle(), Vector2(32, 16).angle()))
	_check("and is as long as it should be", is_equal_approx((nose - shadow.position).length(), Vector2(32, 16).length() * shadow.length_in_tiles))
	_check("deeper fish are fainter", is_equal_approx(shadow.modulate.a, 0.43))
	var targets := range(50).map(func(_i: int) -> Vector2: return shadows._pick_target(Vector2(13, 12), 0.0))
	var shallow := targets.filter(func(target: Vector2) -> bool: return _game.simulation.tile(roundi(target.x), roundi(target.y)).depth <= 6.0)
	_check("fish stay deep in the cold", shallow.is_empty(), str(shallow))
	_game.speed = 0
	var position_before := shadow.grid_position
	shadows._process(0.1)
	_check("fish stop when the game's paused", shadow.grid_position == position_before)
	_game.speed = 1


func _test_gasping() -> void:
	var shadows: Node2D = _view.fish_shadows
	var gasps: Array = shadows._gasps.values()
	_check("no gasping to start with", gasps.all(func(gasp: Sprite2D) -> bool: return not gasp.visible))
	_game.simulation.state.water.oxygen = 3.9
	shadows._show_gasps()
	_check("every fish gasps when oxygen's low", gasps.size() == shadows._shadows.size() and gasps.all(func(gasp: Sprite2D) -> bool: return gasp.visible))
	_game.simulation.state.water.oxygen = 8.0
	shadows._show_gasps()


func _test_leaps() -> void:
	var leaps: Node2D = _view.leaps
	var rate: GDScript = load("res://scenes/lake/lake_leaps.gd")
	_check("leaps every 25 to 80 seconds in warm water", rate.seconds_between_leaps(0.0, 15.0, 12.0) == 25.0 and rate.seconds_between_leaps(1.0, 15.0, 12.0) == 80.0)
	_check("less often in the cold", is_equal_approx(rate.seconds_between_leaps(0.0, 5.0, 12.0), 125.0))
	_check("more often at dusk", is_equal_approx(rate.seconds_between_leaps(0.0, 15.0, 19.0), 15.625))
	leaps.clear()
	_view.ripples.clear()
	_main.get_node("Hud/SettingsMenu").debug_pane.fish_splash_button.pressed.emit()
	_game.speed = 0
	leaps._process(0.01)
	_check("the debug splash waits while paused", leaps._leaps.is_empty())
	_game.speed = 1
	leaps._process(0.01)
	_check("then a fish leaps", leaps._leaps.size() == 1 and leaps._drops.size() == 4 and _view.ripples._ages.size() == 1)
	var leap: Dictionary = leaps._leaps[0]
	var sprite: Sprite2D = leap.sprite
	leaps._move_leaps(0.425)
	var water_level := LakeGeometry.grid_to_world(leap.from.x, leap.from.y).lerp(LakeGeometry.grid_to_world(leap.to.x, leap.to.y), 0.5).y + 2.0
	_check("clear of the water half way", is_equal_approx(water_level - sprite.position.y, 30.0 if leap.is_big else 22.0), str(water_level - sprite.position.y))
	_check("at its proper size", sprite.scale.abs().is_equal_approx(Vector2(0.5, 0.5)), str(sprite.scale))
	var is_big: bool = leap.is_big
	leaps._move_leaps(0.43)
	_check("and lands with a splash", leaps._leaps.is_empty() and leaps._drops.size() == 4 + (14 if is_big else 9) and _view.ripples._ages.size() == 4)
	for step in 20:
		leaps._move_drops(0.1)
	_check("the drops fall back", leaps._drops.is_empty())


func _test_bite_alarms() -> void:
	var lights := {}
	for angler_id: int in _view._gear:
		if not _view._gear[angler_id].lights.is_empty():
			lights[angler_id] = _view._gear[angler_id].lights
	_check("carp anglers have two alarm lights, float anglers none", lights.has(1) and lights[1].size() == 2 and not lights.has(2) and lights.has(3))
	_check("lights are off to start with", _lit_rods(1).is_empty())
	_catch(1)
	_catch(2)
	_view._show_bites()
	var rod: int = _view._bites[1].rod
	_check("a bite lights that rod", _lit_rods(1) == [rod], str(_lit_rods(1)))
	_check("only that angler's", _lit_rods(3).is_empty() and not _view._bites.has(2))
	var gear: Node2D = _view._gear[1]
	var resting: float = gear.bobbins[1 - rod].position.y
	var hanging := func(which: int) -> float: return gear.bobbins[which].position.y - gear._bobbin_strings[which].position.y
	_view._bites[1].started = Time.get_ticks_msec() - 1200
	_view._show_bites()
	_check("that rod's bobbin lifts", is_equal_approx(hanging.call(rod), 1.6), str(hanging.call(rod)))
	_check("the other stays down", gear.bobbins[1 - rod].position.y == resting)
	_view._bites[1].started = Time.get_ticks_msec() - 110
	_view._show_bites()
	_check("it flashes off", _lit_rods(1).is_empty())
	_view._bites[1].started -= 110
	_view._dynamic_key = ""   # something else changed, so the swims are drawn again
	await process_frame
	_view._bites[1].started = Time.get_ticks_msec() - 220
	_view._show_bites()
	_check("and carries on when the swims are drawn again", _lit_rods(1) == [rod], str(_lit_rods(1)))
	_view._bites[1].started -= 4500
	_view._show_bites()
	_check("and stops", _lit_rods(1).is_empty() and _view._bites.is_empty())
	gear = _view._gear[1]
	_check("and the bobbin drops back", [0, 1].all(func(which: int) -> bool: return is_equal_approx(gear.bobbins[which].position.y - gear._bobbin_strings[which].position.y, 4.6)))
	var float_gear: Node2D = _view._gear[2]
	_check("float anglers have a float and no bobbins", float_gear.float_sprite != null and float_gear.bobbins.is_empty() and gear.float_sprite == null)
	float_gear.show_float(0.0)
	var first_height: float = float_gear.float_sprite.position.y
	float_gear.show_float(0.4)
	_check("which bobs a little", first_height != float_gear.float_sprite.position.y and absf(first_height - float_gear.float_sprite.position.y) <= 1.2)
	_check("on the end of the line", (float_gear._float_line.position + float_gear._float_line.get_point_position(1)).is_equal_approx(float_gear.float_sprite.position - Vector2(0, 1)))


func _test_every_frame_lists_its_gear() -> void:
	var sheet := SpriteSheet.load_sheet("swims_and_anglers")
	var missing: Array = sheet.frames.keys().filter(func(frame: String) -> bool:
		if frame.begins_with("angler_carp"):
			return sheet.frame_points(frame, "bobbins").size() != 2 or sheet.frame_points(frame, "bite_alarm_lights").size() != 2
		if frame.begins_with("angler_float"):
			return sheet.frame_points(frame, "float").size() != 1 or sheet.frame_points(frame, "rod_tip").size() != 1
		return false)
	_check("every angler frame says where the moving parts go", missing.is_empty(), str(missing))


func _test_weather() -> void:
	var weather_layer := _main.get_node("LakeWeather")
	weather_layer.set_process(false)
	var script: GDScript = load("res://scenes/lake/lake_weather.gd")
	var report := WeatherReport.new()
	var rain := 0
	var snow := 1
	var leaf := 2
	_check("nothing on a dry summer's day", script.wanted_counts(report, 200) == {rain: 0, snow: 0, leaf: 0})
	report.wetness = 0.8
	report.wind = 0.5
	_check("rain", script.wanted_counts(report, 200) == {rain: 136, snow: 0, leaf: 0})
	report.is_snowing = true
	_check("snow", script.wanted_counts(report, 20) == {rain: 0, snow: 104, leaf: 0})
	_check("leaves in autumn", script.wanted_counts(report, 300)[leaf] == 21 and script.leaf_fall(261) == 0.0 and script.leaf_fall(272) == 0.5 and script.leaf_fall(340) == 0.0)
	report.is_snowing = false
	_view.ripples.clear()
	for step in 100:
		weather_layer.move_particles(0.1, report, script.wanted_counts(report, 300))
	_check("as many as there should be", weather_layer.particles.size() == 136 + 21, str(weather_layer.particles.size()))
	_check("rain rings the water", not _view.ripples._ages.is_empty())
	var screen: Vector2 = _view.get_viewport_rect().size
	var lost: Array = weather_layer.particles.filter(func(particle: RefCounted) -> bool: return particle.position.y > screen.y + 10.0 or particle.position.x < -120.0 or particle.position.x > screen.x + 120.0)
	_check("all on or near the screen", lost.is_empty())
	report.wetness = 0.0
	for step in 300:
		weather_layer.move_particles(0.1, report, script.wanted_counts(report, 200))
	_check("and it clears up", weather_layer.particles.is_empty())
	_check("under the night and the HUD", weather_layer.layer < _main.get_node("LakeLight").layer)
	_view.ripples.clear()


func _test_sparkles() -> void:
	var glints: Array = _view.sparkles._sprites
	_check("glints on some of the water", glints.size() > 20)
	_view.sparkles._process(0.5)
	_check("of the right brightness", glints.all(func(glint: Sprite2D) -> bool: return glint.modulate.a >= 0.059 and glint.modulate.a <= 0.281))


func _lit_rods(angler_id: int) -> Array:
	var lights: Array = _view._gear[angler_id].lights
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
	_check("alarm lights work from the bivvy too", _view._gear[3].lights.size() == 2)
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
