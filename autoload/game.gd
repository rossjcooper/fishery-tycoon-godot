extends Node
## The running game, available everywhere as `Game` (an autoload).
##
## Owns the one Simulation and moves time forward each frame: 30 game minutes per
## real second at 1x, times the speed (0 pause, 1, 10 or 50). Events from the sim are
## re-sent as the sim_event signal, so screens can react without knowing about each other.
## (Phase 3 turns this into the full GameLoop with saves and typed signals per event.)

signal sim_event(event: Dictionary)
signal game_started            ## A new game began: screens should rebuild from scratch.
signal time_advanced
signal speed_changed(new_speed: int)

const GAME_MINUTES_PER_SECOND := 30.0
const SPEEDS: Array[int] = [0, 1, 10, 50]

var simulation := Simulation.new()
var speed := 1:
	set(value):
		speed = value
		speed_changed.emit(value)


func _ready() -> void:
	simulation.new_game()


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


func new_game() -> void:
	simulation.new_game()
	game_started.emit()
	time_advanced.emit()
