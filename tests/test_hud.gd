extends SceneTree
## Tests for the header, bottom bar and rename pop-up. Run from the project folder:
##   godot --headless --script res://tests/test_hud.gd
## Prints each test and exits with code 1 if any fail.

var _failures := 0
var _game: Node
var _main: Node


func _initialize() -> void:
	# The autoloads are added just after this, so wait for them. A --script run can't use
	# their global names, so the game is found as a node and scenes are loaded, not preloaded.
	await process_frame
	_game = root.get_node("Game")
	_game.set_process(false)   # The tests move time themselves.
	_game.save_path = "user://no_such_folder/never_saved.json"   # never the player's save
	_game.simulation.new_game(1)
	_main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(_main)
	_main.get_node("Hud/TitleScreen").close()
	_game.autosave_enabled = false   # closing the title turns it on
	await process_frame
	_test_clock_and_date()
	_test_weather_icons()
	_test_header_follows_the_sim()
	_test_long_name_fits()
	_test_speed_buttons()
	_test_space_bar()
	_test_status_icon()
	_test_lake_alert()
	_test_screen_buttons()
	_test_rename()
	print("All tests passed" if _failures == 0 else "%d FAILED" % _failures)
	quit(0 if _failures == 0 else 1)


func _test_clock_and_date() -> void:
	var header: GDScript = load("res://scenes/hud/header.gd")
	_check("clock in ten-minute steps", header.clock_text(369.9) == "06:00" and header.clock_text(370.0) == "06:10" and header.clock_text(1439.9) == "23:50", header.clock_text(370.0))
	_check("date", header.date_text(_game.simulation.date(120)) == "Tue · Spring · day 1 · Year 2", header.date_text(_game.simulation.date(120)))


func _test_weather_icons() -> void:
	# type, label, wetness, snowing, minute -> icon
	var cases: Array[Array] = [
		["Sunny", "Sunny", 0.0, false, 720.0, "sunny"],
		["Sunny", "Sunny", 0.0, false, 1260.0, "clear_night"],
		["Sunny", "Sunny", 0.0, false, 359.0, "clear_night"],
		["Sunny", "Sunny", 0.0, false, 360.0, "sunny"],
		["Sunny", "Heatwave", 0.0, false, 720.0, "heatwave"],
		["Sunny", "Heatwave", 0.0, false, 0.0, "clear_night"],
		["Cloudy", "Cloudy", 0.0, false, 720.0, "cloudy"],
		["Fog", "Overcast", 0.0, false, 720.0, "fog"],
		["Windy", "Windy", 0.0, false, 720.0, "windy"],
		["Showers", "Sunny spells", 0.0, false, 720.0, "sunny_spells"],
		["Showers", "Sunny spells", 0.0, false, 0.0, "sunny_spells_night"],
		["Showers", "Showers", 0.4, false, 720.0, "showers"],
		["Showers", "Showers", 0.4, false, 0.0, "showers_night"],
		["Rain", "Rain", 0.8, false, 720.0, "rain"],
		["Rain", "Snow", 0.8, true, 720.0, "snow"],
	]
	var header: GDScript = load("res://scenes/hud/header.gd")
	for case in cases:
		var report := WeatherReport.new()
		report.type = case[0]
		report.label = case[1]
		report.wetness = case[2]
		report.is_snowing = case[3]
		var icon: String = header.weather_icon_name(report, case[4])
		_check("weather icon %s at %d" % [case[1], case[4]], icon == case[5] and header.WEATHER_ICONS.has(icon), icon)


func _test_header_follows_the_sim() -> void:
	var header := _main.get_node("Hud/Header")
	var state: GameState = _game.simulation.state
	state.money = 1234.0
	header.refresh()
	_check("money in green", header.money_label.text == "£1,234" and header.money_label.modulate == header.OK_COLOUR, header.money_label.text)
	state.money = 0.0
	header.refresh()
	_check("money red at £0", header.money_label.modulate == header.IN_DEBT_COLOUR)
	state.money = 5000.0
	_check("open", header.open_pill.text == "OPEN")
	_game.simulation.lake_rules.close_lake()
	header.refresh()
	_check("closed by you", header.open_pill.text == "CLOSED" and header.open_pill.tooltip_text == "Closed by you", header.open_pill.tooltip_text)
	_game.simulation.lake_rules.reopen_lake()


func _test_long_name_fits() -> void:
	var header := _main.get_node("Hud/Header")
	_game.simulation.rename_lake("WWWWWWWWWWWWWWWWWWWWWWWWWWWW")
	_game.simulation.state.money = -1234567.0
	header.refresh()
	var screen_width: float = header.get_viewport_rect().size.x
	_check("a long name fits the screen", header.get_combined_minimum_size().x <= screen_width, "%d wide on a %d screen" % [header.get_combined_minimum_size().x, screen_width])
	_game.simulation.state.money = 5000.0
	_game.simulation.rename_lake("Willow Pond")


func _test_speed_buttons() -> void:
	var buttons := _main.get_node("Hud/BottomBar").speed_buttons as HBoxContainer
	for index in 4:
		(buttons.get_child(index) as Button).pressed.emit()
		_check("button %d sets the speed" % index, _game.speed == _game.SPEEDS[index], str(_game.speed))
		_check("only button %d is lit" % index, _lit(buttons) == [index], str(_lit(buttons)))
	_game.speed = 10   # as when poachers slow the game
	_check("lit button follows the game", _lit(buttons) == [2], str(_lit(buttons)))


func _lit(buttons: HBoxContainer) -> Array:
	return range(4).filter(func(index: int) -> bool: return (buttons.get_child(index) as Button).button_pressed)


func _test_space_bar() -> void:
	var space := InputEventKey.new()
	space.keycode = KEY_SPACE
	space.pressed = true
	_game.speed = 10
	root.push_input(space)
	_check("space pauses", _game.speed == 0, str(_game.speed))
	root.push_input(space)
	_check("space plays", _game.speed == 1, str(_game.speed))


func _test_status_icon() -> void:
	var header := _main.get_node("Hud/Header")
	_game.speed = 50
	_check("fast icon", header.speed_icon.texture == header.SPEED_ICONS[50] and header.speed_icon.modulate == header.OK_COLOUR)
	_game.menu_opened(_main)
	_check("pause icon while a menu is open", header.speed_icon.texture == header.SPEED_ICONS[0] and header.speed_icon.modulate == header.PAUSED_COLOUR)
	_game.menu_closed(_main)
	_check("fast icon again", header.speed_icon.texture == header.SPEED_ICONS[50])


func _test_lake_alert() -> void:
	var bar := _main.get_node("Hud/BottomBar")
	var state: GameState = _game.simulation.state
	state.water.oxygen = 8.0
	state.otter.stage = "none"
	state.fence.fill(100.0)
	_check("no alert when all is well", not bar.lake_needs_attention(_game.simulation))
	state.water.oxygen = 3.9
	_check("low oxygen alert", bar.lake_needs_attention(_game.simulation))
	state.water.oxygen = 8.0
	state.otter.stage = "signs"
	_check("otter alert", bar.lake_needs_attention(_game.simulation))
	state.otter.stage = "none"
	state.fence[3] = 10.0
	_check("fence alert", bar.lake_needs_attention(_game.simulation))
	state.fence.fill(100.0)


func _test_screen_buttons() -> void:
	var bar := _main.get_node("Hud/BottomBar")
	var requested: Array[String] = []
	bar.screen_requested.connect(func(screen_name: String) -> void: requested.append(screen_name))
	for button: Button in bar.screen_buttons.get_children():
		button.pressed.emit()
	_check("screen buttons", requested == (["Build", "Stock", "Records", "Business", "Lake", "Settings"] as Array[String]), str(requested))
	_main.get_node("Hud/SettingsMenu").close()   # the only one that opens something yet


func _test_rename() -> void:
	var dialog := _main.get_node("Hud/RenameLakeDialog")
	_main.get_node("Hud/Header").lake_name_button.pressed.emit()
	_check("tapping the name opens the pop-up and pauses", dialog.visible and _game.is_paused_by_menu)
	_check("starts with the current name", dialog.name_edit.text == "Willow Pond", dialog.name_edit.text)
	dialog.name_edit.text = "   "
	dialog.save_button.pressed.emit()
	_check("a blank name is refused", dialog.visible and _game.simulation.lake_name() == "Willow Pond" and _main.get_node("Hud/Toast").message_label.text == "Type a name first")
	dialog.name_edit.text = "Old  Mill Pool"
	dialog.save_button.pressed.emit()
	_check("renamed, closed and unpaused", not dialog.visible and not _game.is_paused_by_menu and _game.simulation.lake_name() == "Old Mill Pool", _game.simulation.lake_name())
	dialog.open()
	dialog.name_edit.text = "Something else"
	dialog.cancel_button.pressed.emit()
	_check("cancel keeps the name", not dialog.visible and _game.simulation.lake_name() == "Old Mill Pool")
	dialog.open()
	var speed_before: int = _game.speed
	var space := InputEventKey.new()
	space.keycode = KEY_SPACE
	space.unicode = 32
	space.pressed = true
	root.push_input(space)
	_check("typing a space doesn't pause the game", _game.speed == speed_before)
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape)
	_check("escape closes it", not dialog.visible and not _game.is_paused_by_menu)


func _check(what: String, passed: bool, detail: String = "") -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what if passed or detail == "" else "%s: %s" % [what, detail]])
	if not passed:
		_failures += 1
