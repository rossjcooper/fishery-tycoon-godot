extends Node
## The player's settings, available everywhere as `Settings` (an autoload). They're kept
## apart from the saved game, so starting a new game doesn't reset them.
##
## ConfigFile is Godot's reader and writer for ini-style files. To add a setting: a
## property below, and a line each in load_settings() and save_settings().

signal changed

const DEFAULT_MUSIC_VOLUME := 0.5

var path := "user://settings.cfg"

## Stops time while a menu is open.
var pause_while_menus_open := true:
	set(value):
		if value == pause_while_menus_open:
			return
		pause_while_menus_open = value
		_on_setting_changed()

## Music, on the title screen.
var is_music_on := true:
	set(value):
		if value == is_music_on:
			return
		is_music_on = value
		_on_setting_changed()

## 0 silent to 1 full.
var music_volume := DEFAULT_MUSIC_VOLUME:
	set(value):
		var limited := clampf(value, 0.0, 1.0)
		if limited == music_volume:
			return
		music_volume = limited
		_on_setting_changed()

## The hidden debug menu has been unlocked, by tapping the Settings title seven times.
var is_debug_menu_unlocked := false:
	set(value):
		if value == is_debug_menu_unlocked:
			return
		is_debug_menu_unlocked = value
		_on_setting_changed()

## Run from the editor or exported with debug, where the debug menu is always on.
## Not saved; a variable only so tests can pretend.
var is_debug_build := OS.is_debug_build()

var _is_loading := false


func _ready() -> void:
	load_settings()


func load_settings() -> void:
	var file := ConfigFile.new()
	var error := file.load(path)
	if error != OK and error != ERR_FILE_NOT_FOUND:
		push_warning("Couldn't read the settings, using the defaults: %s" % error_string(error))
	# The last argument is the default, used when the file or the setting isn't there.
	_is_loading = true
	pause_while_menus_open = bool(file.get_value("game", "pause_while_menus_open", true))
	is_music_on = bool(file.get_value("sound", "music_on", true))
	music_volume = float(file.get_value("sound", "music_volume", DEFAULT_MUSIC_VOLUME))
	is_debug_menu_unlocked = bool(file.get_value("debug", "menu_unlocked", false))
	_is_loading = false
	changed.emit()


func save_settings() -> void:
	var file := ConfigFile.new()
	file.set_value("game", "pause_while_menus_open", pause_while_menus_open)
	file.set_value("sound", "music_on", is_music_on)
	file.set_value("sound", "music_volume", music_volume)
	file.set_value("debug", "menu_unlocked", is_debug_menu_unlocked)
	var error := file.save(path)
	if error != OK:
		push_warning("Couldn't save the settings: %s" % error_string(error))


func is_debug_menu_on() -> bool:
	return is_debug_build or is_debug_menu_unlocked


func _on_setting_changed() -> void:
	if _is_loading:
		return
	save_settings()
	changed.emit()
