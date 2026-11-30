class_name DebugPane
extends VBoxContainer
## The debug part of the Settings menu: make things happen, and set the money and date.
## Each event button names the event it forces in its "event_kind" metadata (at the bottom
## of the Inspector). A fish splash is only for show, so that one is a signal to the lake view.
## The web game's test record screens join in Phase 6, when there's a screen for them to show.

signal back_requested
signal hide_requested
signal fish_splash_requested
signal message(text: String)

@onready var back_button: Button = %BackButton
@onready var event_buttons: GridContainer = %EventButtons
@onready var fish_splash_button: Button = %FishSplash
@onready var money_edit: LineEdit = %MoneyEdit
@onready var set_money_button: Button = %SetMoneyButton
@onready var season_buttons: HBoxContainer = %SeasonButtons
@onready var year_edit: LineEdit = %YearEdit
@onready var day_edit: LineEdit = %DayEdit
@onready var hour_edit: LineEdit = %HourEdit
@onready var set_date_button: Button = %SetDateButton
@onready var hide_button: Button = %HideButton


func _ready() -> void:
	back_button.pressed.connect(back_requested.emit)
	hide_button.pressed.connect(hide_requested.emit)
	for button: Button in event_buttons.get_children():
		if not button.has_meta("event_kind"):
			continue
		button.pressed.connect(_force_event.bind(button))
	fish_splash_button.pressed.connect(_ask_for_splash)
	set_money_button.pressed.connect(_set_money)
	money_edit.text_submitted.connect(_set_money.unbind(1))
	set_date_button.pressed.connect(_set_date)


## Shows the game's money and date in the boxes.
func fill_in() -> void:
	var today := Game.simulation.date()
	money_edit.text = str(JsCompat.round_to_int(Game.simulation.state.money))
	year_edit.text = str(today.year)
	day_edit.text = str(today.day_of_season)
	hour_edit.text = str(floori(Game.simulation.state.minute_of_day / 60.0))
	(season_buttons.get_child(today.season_index) as Button).button_pressed = true
	hide_button.visible = not Settings.is_debug_build   # where it's always on


func _force_event(button: Button) -> void:
	Game.simulation.debug_event(button.get_meta("event_kind"))
	Game.save_game()
	_say_when(button)


func _ask_for_splash() -> void:
	fish_splash_requested.emit()
	_say_when(fish_splash_button)


func _say_when(button: Button) -> void:
	message.emit("%s: happens when you close this menu" % button.text)


func _set_money() -> void:
	if not money_edit.text.is_valid_float():
		message.emit("Type a number first")
		return
	Game.simulation.state.money = JsCompat.round_half_up(money_edit.text.to_float())
	Game.save_game()
	message.emit("Money set to %s" % TextFormat.money(Game.simulation.state.money))


func _set_date() -> void:
	var season_index := 0
	for index in season_buttons.get_child_count():
		if (season_buttons.get_child(index) as Button).button_pressed:
			season_index = index
	Game.simulation.set_date(_number_in(year_edit, 1, 999), season_index, _number_in(day_edit, 1, GameDefs.DAYS_PER_SEASON), _number_in(hour_edit, 0, 23))
	Game.save_game()
	fill_in()
	var today := Game.simulation.date()
	message.emit("Now %s day %d, Year %d" % [today.season_name, today.day_of_season, today.year])


## Anything that isn't a number counts as 0 before limiting, as in the web game.
func _number_in(box: LineEdit, lowest: int, highest: int) -> int:
	return clampi(JsCompat.round_to_int(box.text.to_float()), lowest, highest)
