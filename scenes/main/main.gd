extends Node2D
## The game screen: the lake (LakeView), the camera, and a simple HUD on top.
## A CanvasLayer draws its children in screen space, so the HUD doesn't move or zoom
## with the camera. The real header and bottom bar arrive in Phase 3; for now the
## "Sim" button opens the text debug screen from Phase 1 over the map.

@onready var lake_name_label: Label = %LakeName
@onready var status_label: Label = %Status
@onready var bottom_bar: HBoxContainer = %BottomBar
@onready var sim_debug: Control = $Hud/SimDebug

var _speed_buttons: Array[Button] = []


func _ready() -> void:
	Game.autosave_enabled = true
	for speed in Game.SPEEDS:
		var button := _add_bar_button("Pause" if speed == 0 else "%d×" % speed)
		button.toggle_mode = true
		button.pressed.connect(func() -> void: Game.speed = speed)
		_speed_buttons.append(button)
	var debug_button := _add_bar_button("Sim")
	debug_button.toggle_mode = true
	debug_button.toggled.connect(func(is_open: bool) -> void: sim_debug.visible = is_open)
	Game.time_advanced.connect(_refresh)
	Game.speed_changed.connect(func(_speed: int) -> void: _refresh())
	_refresh()


func _add_bar_button(label: String) -> Button:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size = Vector2(0, 48)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_bar.add_child(button)
	return button


func _refresh() -> void:
	var sim := Game.simulation
	var today := sim.date()
	var weather := sim.lake_rules.weather()
	var minutes := floori(sim.state.minute_of_day)
	lake_name_label.text = "%s · %s" % [sim.lake_name(), "Open" if sim.is_open() else "Closed"]
	status_label.text = "%s · %d°  ·  %s %d, Y%d  %02d:%02d  ·  %s" % [weather.label, weather.air_temp, today.season_name, today.day_of_season, today.year, minutes / 60, minutes % 60, TextFormat.money(sim.state.money)]
	for i in _speed_buttons.size():
		_speed_buttons[i].button_pressed = Game.SPEEDS[i] == Game.speed
