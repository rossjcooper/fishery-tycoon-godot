class_name Toast
extends VBoxContainer
## A short message near the top of the screen that fades away by itself.

const SECONDS_SHOWN := 2.2
const FADE_SECONDS := 0.25
const WIDEST := 520.0

@onready var pill: PanelContainer = %Pill
@onready var message_label: Label = %Message

var _fade: Tween


func _ready() -> void:
	modulate.a = 0.0


func show_message(message: String) -> void:
	_fit_message(message)
	# Cutting the last message short: stop its fade so it can't hide this one.
	if _fade != null:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(self, "modulate:a", 1.0, FADE_SECONDS)
	_fade.tween_interval(SECONDS_SHOWN)
	_fade.tween_property(self, "modulate:a", 0.0, FADE_SECONDS)


## Wraps a message that's too long for the screen on to more lines.
func _fit_message(message: String) -> void:
	var widest := minf(get_viewport_rect().size.x * 0.92, WIDEST) - pill.get_theme_stylebox("panel").get_minimum_size().x
	var font := message_label.get_theme_font("font")
	var text_width := font.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, message_label.get_theme_font_size("font_size")).x
	message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if text_width > widest else TextServer.AUTOWRAP_OFF
	message_label.custom_minimum_size.x = widest if text_width > widest else 0.0
	message_label.text = message
