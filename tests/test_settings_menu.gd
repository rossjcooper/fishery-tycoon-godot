extends SceneTree
## Tests for the Settings and debug menus. Run from the project folder:
##   godot --headless --script res://tests/test_settings_menu.gd
## Prints each test and exits with code 1 if any fail.

const TEST_SAVE_PATH := "user://test_settings_menu_save.json"
const TEST_SETTINGS_PATH := "user://test_settings_menu_settings.cfg"

var _failures := 0
var _game: Node
var _events: Node
var _settings: Node
var _main: Node
var _menu: Control
var _messages: Array[String] = []


func _initialize() -> void:
	# The autoloads are added just after this, so wait for them. A --script run can't use
	# their global names, so find the nodes.
	await process_frame
	_game = root.get_node("Game")
	_events = root.get_node("Events")
	_settings = root.get_node("Settings")
	_game.set_process(false)   # The tests move time themselves.
	_game.save_path = TEST_SAVE_PATH   # never the player's save
	_settings.path = TEST_SETTINGS_PATH
	DirAccess.remove_absolute(TEST_SETTINGS_PATH)
	_settings.load_settings()
	_game.simulation.new_game(1)
	_main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(_main)
	_main.get_node("Hud/TitleScreen").close()
	_menu = _main.get_node("Hud/SettingsMenu")
	_menu.message.connect(func(text: String) -> void: _messages.append(text))
	_test_opening()
	_test_every_event_button()
	_test_money()
	_test_date()
	_test_hidden_from_players()
	_test_new_game()
	_game.autosave_enabled = false
	DirAccess.remove_absolute(TEST_SAVE_PATH)
	DirAccess.remove_absolute(TEST_SETTINGS_PATH)
	print("All tests passed" if _failures == 0 else "%d FAILED" % _failures)
	quit(0 if _failures == 0 else 1)


func _test_opening() -> void:
	_check("closed to start with", not _menu.visible)
	_main.get_node("Hud/BottomBar").screen_buttons.get_node("Settings").pressed.emit()
	_check("the cog opens it and pauses", _menu.visible and _menu.main_pane.visible and _game.is_paused_by_menu)
	_check("Debug is there when run from the editor", _menu.debug_button.visible)
	_menu.debug_button.pressed.emit()
	_check("Debug opens", _menu.debug_pane.visible and not _menu.main_pane.visible)
	_press_escape()
	_check("Escape goes back", _menu.main_pane.visible and not _menu.debug_pane.visible)
	_press_escape()
	_check("then closes and unpauses", not _menu.visible and not _game.is_paused_by_menu)


func _test_every_event_button() -> void:
	var expected := {
		"OtterPrints": _events.otter_prints_found, "OtterGetsIn": _events.otter_got_in,
		"OtterKill": _events.otter_killed_fish, "Raid": _events.raid_started,
		"TipOff": _events.poacher_tip_off, "Tree": _events.tree_fell_on_fence,
	}
	var buttons: Array = _menu.debug_pane.event_buttons.get_children()
	buttons.erase(_menu.debug_pane.fish_splash_button)   # only for show: see test_lake_view.gd
	_check("every event button is tested", buttons.size() == expected.size())
	for button: Button in buttons:
		_game.simulation.new_game(1)
		var event_signal: Signal = expected[str(button.name)]
		var count := [0]
		var argument_count := 0
		for signal_info in _events.get_signal_list():
			if signal_info.name == event_signal.get_name():
				argument_count = signal_info.args.size()
		var count_one := func() -> void: count[0] += 1
		event_signal.connect(count_one.unbind(argument_count) if argument_count > 0 else count_one)
		_menu.open()
		_menu.debug_pane.show()
		button.pressed.emit()
		_check("%s waits for the menu to close" % button.text, count[0] == 0 and _messages.back() == "%s: happens when you close this menu" % button.text)
		_menu.close_button.pressed.emit()
		_game.advance_time(1.0)
		_check("%s then happens" % button.text, count[0] == 1, str(count[0]))


func _test_money() -> void:
	_game.simulation.new_game(1)
	_menu.open()
	_menu.debug_button.pressed.emit()
	var pane: Control = _menu.debug_pane
	_check("shows the money", pane.money_edit.text == "5000", pane.money_edit.text)
	pane.money_edit.text = "-250.4"
	pane.set_money_button.pressed.emit()
	_check("sets the money", _game.simulation.state.money == -250.0 and _messages.back() == "Money set to −£250", _messages.back())
	pane.money_edit.text = "lots"
	pane.set_money_button.pressed.emit()
	_check("only takes a number", _game.simulation.state.money == -250.0)


func _test_date() -> void:
	var pane: Control = _menu.debug_pane
	_check("shows the date", pane.year_edit.text == "1" and pane.day_edit.text == "1" and pane.hour_edit.text == "6" and pane.season_buttons.get_child(0).button_pressed)
	pane.year_edit.text = "3"
	pane.season_buttons.get_child(2).button_pressed = true
	pane.day_edit.text = "99"
	pane.hour_edit.text = "21"
	pane.set_date_button.pressed.emit()
	var today: GameDate = _game.simulation.date()
	_check("sets the date, within limits", today.year == 3 and today.season_index == 2 and today.day_of_season == 30 and _game.simulation.state.minute_of_day == 1260.0)
	_check("and shows what it set", pane.day_edit.text == "30" and _messages.back() == "Now Autumn day 30, Year 3", _messages.back())
	_check("setting it was saved", FileAccess.get_file_as_string(TEST_SAVE_PATH).contains("\"day\":%d" % _game.simulation.state.day))
	_menu.close()


func _test_hidden_from_players() -> void:
	var sim_button := _main.get_node("Hud/SimDebugButton")
	_settings.is_debug_build = false
	_settings.changed.emit()
	_menu.open()
	_check("players don't see Debug or Sim", not _menu.debug_button.visible and not sim_button.visible)
	for tap in 7:
		_menu._on_title_tapped(10.0 + tap * 1.0)
	_check("slow taps don't unlock it", not _menu.debug_button.visible)
	for tap in 7:
		_menu._on_title_tapped(100.0 + tap * 0.2)
	_check("seven quick taps do", _menu.debug_button.visible and sim_button.visible and _messages.back() == "Debug menu unlocked")
	_settings.load_settings()
	_check("and it stays unlocked", _settings.is_debug_menu_on())
	_menu.debug_button.pressed.emit()
	_menu.debug_pane.hide_button.pressed.emit()
	_check("Hide hides it", not _menu.debug_button.visible and not sim_button.visible and _menu.main_pane.visible)
	_settings.is_debug_build = true
	_menu.close()


func _test_new_game() -> void:
	_game.simulation.rename_lake("Mill Pool")
	_game.speed = 50
	_menu.open()
	_menu.new_game_button.pressed.emit()
	_check("New game asks first", _menu.confirm_pane.visible and _menu.confirm_text.text.begins_with("Your saved game at Mill Pool (Autumn, Year 3"), _menu.confirm_text.text)
	_menu.keep_button.pressed.emit()
	_check("and can be refused", _menu.main_pane.visible and _game.simulation.lake_name() == "Mill Pool")
	_menu.new_game_button.pressed.emit()
	_menu.confirm_button.pressed.emit()
	_check("confirming starts again", _game.simulation.lake_name() == "Willow Pond" and _game.speed == 1 and not _menu.visible and not _game.is_paused_by_menu)


func _press_escape() -> void:
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape)


func _check(what: String, passed: bool, detail: String = "") -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what if passed or detail == "" else "%s: %s" % [what, detail]])
	if not passed:
		_failures += 1
