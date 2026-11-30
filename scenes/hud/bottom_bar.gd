class_name HudBottomBar
extends PanelContainer
## The icon bar along the bottom: the four speeds, then a button for each screen.
## Phones get two rows; wider screens fit it all on one.

## One of the ScreenButtons was pressed; screen_name is its node name ("Stock", "Lake"...).
signal screen_requested(screen_name: String)

const ONE_ROW_WIDTH := 520.0
const LOW_OXYGEN := 4.0

@onready var rows: BoxContainer = %Rows
@onready var speed_buttons: HBoxContainer = %SpeedButtons
@onready var screen_buttons: HBoxContainer = %ScreenButtons
@onready var alert_dot: Panel = %AlertDot


func _ready() -> void:
	# The speed buttons are in the same order as Game.SPEEDS. They share a ButtonGroup
	# (set in the scene), so only one is ever lit.
	for index in Game.SPEEDS.size():
		var button: Button = speed_buttons.get_child(index)
		var speed := Game.SPEEDS[index]
		button.pressed.connect(func() -> void: Game.speed = speed)
	for button: Button in screen_buttons.get_children():
		button.pressed.connect(func() -> void: screen_requested.emit(str(button.name)))
	Game.speed_changed.connect(_show_speed)
	get_viewport().size_changed.connect(_lay_out)
	_show_speed(Game.speed)
	_lay_out()


func _process(_delta: float) -> void:
	alert_dot.visible = lake_needs_attention(Game.simulation)


## Space pauses and plays. A text box that's being typed in takes the key first.
func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and (event as InputEventKey).keycode == KEY_SPACE:
		Game.speed = 1 if Game.speed == 0 else 0
		get_viewport().set_input_as_handled()


func _show_speed(speed: int) -> void:
	# Setting button_pressed unlights the others in the group. It doesn't send "pressed".
	(speed_buttons.get_child(Game.SPEEDS.find(speed)) as Button).button_pressed = true


func _lay_out() -> void:
	var is_one_row := get_viewport_rect().size.x > ONE_ROW_WIDTH
	rows.vertical = not is_one_row
	screen_buttons.alignment = BoxContainer.ALIGNMENT_END
	# On a phone the screen buttons share the whole width; otherwise they sit at the right.
	for button: Button in screen_buttons.get_children():
		button.size_flags_horizontal = Control.SIZE_FILL if is_one_row else Control.SIZE_EXPAND_FILL


## The red dot on the Lake button: low oxygen, an otter about or a gap in the fence.
static func lake_needs_attention(simulation: Simulation) -> bool:
	return simulation.state.water.oxygen < LOW_OXYGEN or simulation.state.otter.stage != "none" or simulation.lake_rules.fence_has_gap()
