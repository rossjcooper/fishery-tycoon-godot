extends SceneTree
## Tests for the title screen. Run from the project folder:
##   godot --headless --script res://tests/test_title.gd
## Prints each test and exits with code 1 if any fail.

const TEST_SAVE_PATH := "user://test_title_save.json"
const TEST_SETTINGS_PATH := "user://test_title_settings.cfg"

var _failures := 0
var _game: Node
var _settings: Node
var _title: Control


func _initialize() -> void:
	# The autoloads are added just after this, so wait for them. A --script run can't use
	# their global names, so find the nodes.
	await process_frame
	_game = root.get_node("Game")
	_settings = root.get_node("Settings")
	_settings.path = TEST_SETTINGS_PATH
	_settings.load_settings()
	_game.save_path = TEST_SAVE_PATH   # never the player's save
	DirAccess.remove_absolute(TEST_SAVE_PATH)
	_game.speed = 10
	_game.simulation.new_game(1)
	_game.has_saved_game = false
	var main: Node = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
	_title = main.get_node("Hud/TitleScreen")
	await _test_first_launch()
	await _test_continue()
	await _test_replacing_a_save()
	_test_music_button()
	_test_art()
	_game.autosave_enabled = false
	DirAccess.remove_absolute(TEST_SAVE_PATH)
	DirAccess.remove_absolute(TEST_SETTINGS_PATH)
	print("All tests passed" if _failures == 0 else "%d FAILED" % _failures)
	quit(0 if _failures == 0 else 1)


func _test_first_launch() -> void:
	_check("no Continue without a save", not _title.continue_button.visible and _title.new_game_button.theme_type_variation == &"TitlePrimaryButton")
	_settings.pause_while_menus_open = false
	var minutes_before := _total_minutes()
	for frame in 5:
		await process_frame
	_check("paused behind the title whatever the setting", not _game.is_running() and _total_minutes() == minutes_before)
	_settings.pause_while_menus_open = true
	_press(KEY_SPACE)
	_check("space doesn't reach the game", _game.speed == 10)
	_game.save_game()
	_check("nothing is saved from the title", not FileAccess.file_exists(TEST_SAVE_PATH))
	_game.speed = 1
	_title.new_game_button.pressed.emit()
	_check("New game starts straight away", _game.is_running() and not _title.confirm_card.visible)
	_check("and is saved", FileAccess.file_exists(TEST_SAVE_PATH))
	await create_timer(0.8).timeout
	_check("the title has gone", not _title.visible)
	_press(KEY_SPACE)
	_check("space reaches the game now", _game.speed == 0)


func _test_continue() -> void:
	_game.simulation.state.money = 777.0
	_game.has_saved_game = true
	_game.speed = 10
	_title.open()
	_check("Continue with a save", _title.visible and _title.continue_button.visible and _title.new_game_button.theme_type_variation == &"TitleButton")
	_title.continue_button.pressed.emit()
	_check("Continue keeps the game and its speed", _game.simulation.state.money == 777.0 and _game.speed == 10 and _game.is_running())
	await create_timer(0.8).timeout


func _test_replacing_a_save() -> void:
	_game.simulation.state.day = 130
	_game.simulation.state.money = 4321.0
	_game.simulation.rename_lake("Mill Pool")
	_title.open()
	_title.new_game_button.pressed.emit()
	_check("New game asks first", _title.confirm_card.visible and not _title.main_buttons.visible and not _game.is_running())
	_check("it says what will be lost", _title.confirm_text.text == "Your saved game at Mill Pool (Spring, Year 2, £4,321) will be lost. This can't be undone.", _title.confirm_text.text)
	_title.keep_button.pressed.emit()
	_check("keeping the save goes back", _title.main_buttons.visible and not _title.confirm_card.visible and _game.simulation.lake_name() == "Mill Pool")
	_title.new_game_button.pressed.emit()
	_press(KEY_ESCAPE)
	_check("so does Escape", _title.main_buttons.visible and not _title.confirm_card.visible)
	_title.new_game_button.pressed.emit()
	_title.confirm_button.pressed.emit()
	_check("confirming starts again at 1x", _game.simulation.lake_name() == "Willow Pond" and _game.simulation.state.day == 0 and _game.speed == 1 and _game.is_running())
	await create_timer(0.8).timeout


func _test_music_button() -> void:
	_title.open()
	_check("music on to start with", _title.music_button.icon == _title.MUSIC_ON_ICON)
	_title.music_button.pressed.emit()
	_check("music button turns it off", not _settings.is_music_on and _title.music_button.icon == _title.MUSIC_OFF_ICON and AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Music")))
	_title.music_button.pressed.emit()
	_check("and on", _settings.is_music_on and _title.music_button.icon == _title.MUSIC_ON_ICON)
	var sound := root.get_node("Sound")
	_check("the music loops", sound.TITLE_MUSIC.loop)


func _test_art() -> void:
	root.size = Vector2i(390, 844)
	_title._fit_screen()
	_check("phone art in portrait", _title.art.texture == _title.PHONE_ART)
	root.size = Vector2i(1280, 720)
	_title._fit_screen()
	_check("laptop art in landscape", _title.art.texture == _title.LAPTOP_ART)


func _press(keycode: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = keycode
	key.physical_keycode = keycode
	key.pressed = true
	root.push_input(key)


func _total_minutes() -> float:
	return _game.simulation.state.day * 1440.0 + _game.simulation.state.minute_of_day


func _check(what: String, passed: bool, detail: String = "") -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what if passed or detail == "" else "%s: %s" % [what, detail]])
	if not passed:
		_failures += 1
