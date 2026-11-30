class_name SettingsMenu
extends Control
## The cog menu: New game, and the hidden debug menu. Tapping the "Settings" title seven
## times shows or hides Debug (it's always there when run from the editor).
## Game options and Sound join it in Phase 6. A menu, so it pauses the game (see Game.menu_opened).

signal message(text: String)   ## Something to tell the player, shown as a toast.

const TAPS_TO_UNLOCK := 7
const TAP_SECONDS := 3.0

@onready var main_pane: VBoxContainer = %MainPane
@onready var title: Label = %Title
@onready var debug_button: Button = %DebugButton
@onready var new_game_button: Button = %NewGameButton
@onready var debug_pane: DebugPane = %DebugPane
@onready var confirm_pane: VBoxContainer = %ConfirmPane
@onready var confirm_text: Label = %ConfirmText
@onready var confirm_button: Button = %ConfirmButton
@onready var keep_button: Button = %KeepButton
@onready var close_button: Button = %CloseButton

var _title_tap_times: Array[float] = []


func _ready() -> void:
	hide()
	title.gui_input.connect(_on_title_input)
	debug_button.pressed.connect(_show_pane.bind(debug_pane))
	new_game_button.pressed.connect(_show_pane.bind(confirm_pane))
	confirm_button.pressed.connect(_start_new_game)
	keep_button.pressed.connect(_show_pane.bind(main_pane))
	close_button.pressed.connect(close)
	debug_pane.back_requested.connect(_show_pane.bind(main_pane))
	debug_pane.message.connect(message.emit)
	debug_pane.hide_requested.connect(_on_hide_debug_requested)
	Settings.changed.connect(_show_debug_button)


func open() -> void:
	_show_pane(main_pane)
	_show_debug_button()
	show()
	Game.menu_opened(self)


func close() -> void:
	hide()
	Game.menu_closed(self)


## Escape goes back a pane, then closes.
func _input(event: InputEvent) -> void:
	if not visible or not event.is_action_pressed("ui_cancel"):
		return
	if main_pane.visible:
		close()
	else:
		_show_pane(main_pane)
	get_viewport().set_input_as_handled()


func _show_pane(pane: Control) -> void:
	for each_pane: Control in [main_pane, debug_pane, confirm_pane]:
		each_pane.visible = each_pane == pane
	close_button.visible = pane != confirm_pane
	if pane == debug_pane:
		debug_pane.fill_in()
	elif pane == confirm_pane:
		confirm_text.text = Game.new_game_warning()


func _show_debug_button() -> void:
	debug_button.visible = Settings.is_debug_menu_on()


func _start_new_game() -> void:
	close()
	Game.new_game()
	Game.save_game()
	message.emit("New game started")


func _on_title_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_on_title_tapped(Time.get_ticks_msec() / 1000.0)


## Seven taps within three seconds.
func _on_title_tapped(now: float) -> void:
	if Settings.is_debug_build:
		return
	_title_tap_times.assign(_title_tap_times.filter(func(tap_time: float) -> bool: return now - tap_time < TAP_SECONDS))
	_title_tap_times.append(now)
	if _title_tap_times.size() >= TAPS_TO_UNLOCK:
		_title_tap_times.clear()
		Settings.is_debug_menu_unlocked = not Settings.is_debug_menu_unlocked
		message.emit("Debug menu unlocked" if Settings.is_debug_menu_unlocked else "Debug menu hidden")


func _on_hide_debug_requested() -> void:
	Settings.is_debug_menu_unlocked = false
	_show_pane(main_pane)
	message.emit("Debug menu hidden. Tap the Settings title 7 times to bring it back")
