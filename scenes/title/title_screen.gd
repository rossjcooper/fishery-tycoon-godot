class_name TitleScreen
extends Control
## The title screen, shown over the lake each time the game opens, with the game paused
## behind it. Nothing is saved until the player leaves it (see Game.autosave_enabled).

signal new_game_started

const PHONE_ART := preload("res://assets/ui/title_phone.jpg")
const LAPTOP_ART := preload("res://assets/ui/title_laptop.jpg")
const MUSIC_ON_ICON := preload("res://assets/ui/icons/music_on.svg")
const MUSIC_OFF_ICON := preload("res://assets/ui/icons/music_off.svg")
const FADE_SECONDS := 0.6

@onready var art: TextureRect = %Art
@onready var button_area: MarginContainer = %ButtonArea
@onready var main_buttons: VBoxContainer = %MainButtons
@onready var continue_button: Button = %ContinueButton
@onready var new_game_button: Button = %NewGameButton
@onready var sound_hint: Label = %SoundHint
@onready var confirm_card: PanelContainer = %ConfirmCard
@onready var confirm_text: Label = %ConfirmText
@onready var confirm_button: Button = %ConfirmButton
@onready var keep_button: Button = %KeepButton
@onready var music_button: Button = %MusicButton

var _is_open := false


func _ready() -> void:
	continue_button.pressed.connect(close)
	new_game_button.pressed.connect(_on_new_game_pressed)
	confirm_button.pressed.connect(_start_new_game)
	keep_button.pressed.connect(_show_confirmation.bind(false))
	music_button.pressed.connect(func() -> void: Settings.is_music_on = not Settings.is_music_on)
	Settings.changed.connect(_show_music_state)
	get_viewport().size_changed.connect(_fit_screen)
	open()


func open() -> void:
	show()
	modulate.a = 1.0
	_is_open = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
	Game.menu_opened(self, true)
	Sound.start_music()
	# With nothing to continue, New game is the main button.
	continue_button.visible = Game.has_saved_game
	new_game_button.theme_type_variation = &"TitleButton" if Game.has_saved_game else &"TitlePrimaryButton"
	_show_confirmation(false)
	_show_music_state()
	_fit_screen()


## Starts time and fades the title away. It stops taking taps straight away.
func close() -> void:
	_is_open = false
	Game.menu_closed(self)
	Game.autosave_enabled = true
	Sound.stop_music()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	# A button that was clicked keeps the keyboard, so Space would press it again.
	get_viewport().gui_release_focus()
	var fade := create_tween()
	fade.tween_property(self, "modulate:a", 0.0, FADE_SECONDS)
	fade.tween_callback(hide)


## Browsers stay silent until the first tap, which is what the hint is for.
func _input(event: InputEvent) -> void:
	if not _is_open:
		return
	if event is InputEventMouseButton and event.pressed:
		sound_hint.modulate.a = 0.0   # hidden without moving the buttons
	elif event.is_action_pressed("ui_cancel") and confirm_card.visible:
		_show_confirmation(false)
		get_viewport().set_input_as_handled()


## Keys mustn't reach the game behind, where Space would pause and play it.
func _unhandled_key_input(_event: InputEvent) -> void:
	if _is_open:
		get_viewport().set_input_as_handled()


func _on_new_game_pressed() -> void:
	if Game.has_saved_game:
		_show_confirmation(true)
	else:
		_start_new_game()


func _show_confirmation(is_asking: bool) -> void:
	main_buttons.visible = not is_asking
	confirm_card.visible = is_asking
	if is_asking:
		var simulation := Game.simulation
		var today := simulation.date()
		confirm_text.text = "Your saved game at %s (%s, Year %d, %s) will be lost. This can't be undone." % [simulation.lake_name(), today.season_name, today.year, TextFormat.money(simulation.state.money)]


func _start_new_game() -> void:
	# The first game was made when the app opened, so it's only made again to replace a save.
	if Game.has_saved_game:
		Game.new_game()
	close()
	Game.save_game()
	new_game_started.emit()


func _show_music_state() -> void:
	music_button.icon = MUSIC_ON_ICON if Settings.is_music_on else MUSIC_OFF_ICON
	var action := "Turn music off" if Settings.is_music_on else "Turn music on"
	music_button.tooltip_text = action
	music_button.accessibility_name = action
	sound_hint.visible = Settings.is_music_on and OS.has_feature("web")


## Tall art for portrait and wide art for landscape, with the buttons a little lower in landscape.
func _fit_screen() -> void:
	var screen := get_viewport_rect().size
	var is_landscape := screen.x > screen.y
	art.texture = LAPTOP_ART if is_landscape else PHONE_ART
	button_area.add_theme_constant_override("margin_bottom", roundi(screen.y * (0.05 if is_landscape else 0.08)))
