extends Node
## The running game, available everywhere as `Game` (an autoload).
##
## Owns the one Simulation and moves time forward each frame: 30 game minutes per
## real second at 1x, times the speed (0 pause, 1, 10 or 50). What happens is sent out
## as signals by Events, so screens can react without knowing about each other.
## It also loads the saved game at start-up and saves while you play (see SaveGame).
##
## Menus pause the sim by not advancing it, rather than with Godot's own
## get_tree().paused, so the water, menus and sounds carry on.

signal game_started            ## A new game began: screens should rebuild from scratch.
signal time_advanced
signal speed_changed(new_speed: int)
signal menu_pause_changed(is_paused: bool)

const GAME_MINUTES_PER_SECOND := 30.0
const SECONDS_BETWEEN_SAVES := 5.0
const SPEEDS: Array[int] = [0, 1, 10, 50]

var simulation := Simulation.new()
var speed := 1:
	set(value):
		speed = value
		simulation.state.speed = value   # so it's saved
		speed_changed.emit(value)

## An open menu (or the title or record screen) is stopping time, whatever the speed.
var is_paused_by_menu := false

## A saved game was loaded at start-up, so there's something for Continue to continue.
var has_saved_game := false

## Off until the player leaves the title screen, so an unwanted new game is never saved,
## and tools and tests run with --script never touch the player's save.
var autosave_enabled := false
var save_path := SaveGame.PATH         ## Tests point this somewhere else.

var _open_menus: Array[Node] = []
var _always_pausing_menus: Array[Node] = []
var _seconds_since_save := 0.0
var _last_saved_text := ""


func _ready() -> void:
	has_saved_game = _load_saved_game()
	if not has_saved_game:
		simulation.new_game()
	Settings.changed.connect(_update_menu_pause)
	Events.raid_started.connect(func(_raid: PoachingRaid) -> void: _slow_to_normal_speed())
	Events.poacher_tip_off.connect(_slow_to_normal_speed)


## Godot calls this for system events. Leaving the app saves it, because phones and
## browsers can close it without another word.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		save_game()


func _exit_tree() -> void:
	save_game()


func _process(delta: float) -> void:
	# The save timer runs while paused too: the player can still build, sell and so on.
	_seconds_since_save += delta
	if _seconds_since_save >= SECONDS_BETWEEN_SAVES:
		save_game()
	if is_running():
		# Cap the step so a long frame (or a backgrounded tab) can't run hours at once.
		advance_time(minf(delta, 0.25) * GAME_MINUTES_PER_SECOND * speed)


## Time is moving: not paused by the player or by a menu.
func is_running() -> bool:
	return speed > 0 and not is_paused_by_menu


## Runs the sim forward and sends out what happened.
func advance_time(game_minutes: float) -> void:
	for event in simulation.advance(game_minutes):
		Events.emit_event(event)
	time_advanced.emit()


func new_game() -> void:
	simulation.new_game()
	speed = 1
	game_started.emit()
	time_advanced.emit()


## What starting again would lose, for the confirmations that ask first.
func new_game_warning() -> String:
	var today := simulation.date()
	return "Your saved game at %s (%s, Year %d, %s) will be lost. This can't be undone." % [simulation.lake_name(), today.season_name, today.year, TextFormat.money(simulation.state.money)]


# --- Menu pause --------------------------------------------------------------------------

## A menu opened: stops time if "Pause while menus are open" is on. The title and record
## screens pass always_pauses, so they stop it either way. Closing is either menu_closed()
## or the menu leaving the scene.
func menu_opened(menu: Node, always_pauses: bool = false) -> void:
	if not _open_menus.has(menu):
		_open_menus.append(menu)
		menu.tree_exiting.connect(menu_closed.bind(menu), CONNECT_ONE_SHOT)
	if always_pauses and not _always_pausing_menus.has(menu):
		_always_pausing_menus.append(menu)
	_update_menu_pause()


func menu_closed(menu: Node) -> void:
	if not _open_menus.has(menu):
		return
	_open_menus.erase(menu)
	_always_pausing_menus.erase(menu)
	if menu.tree_exiting.is_connected(menu_closed.bind(menu)):
		menu.tree_exiting.disconnect(menu_closed.bind(menu))
	_update_menu_pause()


func _update_menu_pause() -> void:
	var should_pause := not _always_pausing_menus.is_empty() or (Settings.pause_while_menus_open and not _open_menus.is_empty())
	if should_pause == is_paused_by_menu:
		return
	is_paused_by_menu = should_pause
	menu_pause_changed.emit(is_paused_by_menu)


## Owner's rule: poachers and tip-offs drop the game to 1x.
func _slow_to_normal_speed() -> void:
	if speed > 1:
		speed = 1


# --- Saving ------------------------------------------------------------------------------

func save_game() -> void:
	if not autosave_enabled:
		return
	_seconds_since_save = 0.0
	var text := SaveGame.to_text(simulation.state)
	if text == _last_saved_text:
		return
	var error := SaveGame.write_text(text, save_path)
	if error == OK:
		_last_saved_text = text
	else:
		push_warning("Couldn't save the game: %s" % error_string(error))


func _load_saved_game() -> bool:
	if not SaveGame.exists(save_path):
		return false
	var result := SaveGame.read(save_path)
	if not result.ok:
		push_warning("Couldn't load the saved game: %s" % result.why)
		return false
	simulation.load_state(result.state)
	var saved_speed: int = simulation.state.speed
	speed = saved_speed if saved_speed in SPEEDS else 1
	# Web game saves carry this setting with them.
	if result.pause_while_menus_open is bool:
		Settings.pause_while_menus_open = result.pause_while_menus_open
	return true
