extends Node
## The running game, available everywhere as `Game` (an autoload).
##
## Owns the one Simulation and moves time forward each frame: 30 game minutes per
## real second at 1x, times the speed (0 pause, 1, 10 or 50). Events from the sim are
## re-sent as the sim_event signal, so screens can react without knowing about each other.
## It also loads the saved game at start-up and saves while you play (see SaveGame).
## (Still to come in Phase 3: menu pause, typed signals per event and the title screen.)

signal sim_event(event: Dictionary)
signal game_started            ## A new game began: screens should rebuild from scratch.
signal time_advanced
signal speed_changed(new_speed: int)

const GAME_MINUTES_PER_SECOND := 30.0
const SECONDS_BETWEEN_SAVES := 5.0
const SPEEDS: Array[int] = [0, 1, 10, 50]

var simulation := Simulation.new()
var speed := 1:
	set(value):
		speed = value
		simulation.state.speed = value   # so it's saved
		speed_changed.emit(value)

## Off until the game screen turns it on, so tools and tests run with --script never
## touch the player's save.
var autosave_enabled := false
var _seconds_since_save := 0.0


func _ready() -> void:
	if not _load_saved_game():
		simulation.new_game()


## Godot calls this for system events. Leaving the app saves it, because phones and
## browsers can close it without another word.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		save_game()


func _exit_tree() -> void:
	save_game()


func _process(delta: float) -> void:
	if speed == 0:
		return
	# Cap the step so a long frame (or a backgrounded tab) can't run hours at once.
	var game_minutes := minf(delta, 0.25) * GAME_MINUTES_PER_SECOND * speed
	var events := simulation.advance(game_minutes)
	for event in events:
		if event.type == "raid_started" or event.type == "poacher_tip_off":
			speed = 1   # owner's rule: poachers and tip-offs drop the game to 1x
		sim_event.emit(event)
	time_advanced.emit()
	_seconds_since_save += delta
	if _seconds_since_save >= SECONDS_BETWEEN_SAVES:
		save_game()


func save_game() -> void:
	if not autosave_enabled:
		return
	_seconds_since_save = 0.0
	var error := SaveGame.write(simulation.state)
	if error != OK:
		push_warning("Couldn't save the game: %s" % error_string(error))


func _load_saved_game() -> bool:
	if not SaveGame.exists():
		return false
	var result := SaveGame.read()
	if not result.ok:
		push_warning("Couldn't load the saved game: %s" % result.why)
		return false
	simulation.load_state(result.state)
	var saved_speed: int = simulation.state.speed
	speed = saved_speed if saved_speed in SPEEDS else 1
	return true


func new_game() -> void:
	simulation.new_game()
	simulation.state.speed = speed
	game_started.emit()
	time_advanced.emit()
