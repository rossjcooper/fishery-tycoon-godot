class_name LakePopUp
extends Node2D
## A message that floats up from a swim and fades: money paid, a fish caught, or a happy or
## sad face as an angler leaves. It's part of the map, so it moves and zooms with it.

enum Kind { CASH, FISH, RECORD, INFO, HAPPY, SAD }

const SECONDS := 3.2
const FADE_SECONDS := 0.8
const STYLES: Dictionary = {Kind.CASH: &"CashPill", Kind.FISH: &"FishPill", Kind.RECORD: &"RecordPill", Kind.INFO: &"InfoPill"}

@onready var pill: PanelContainer = $Pill
@onready var pill_label: Label = $Pill/Text
@onready var bubble: Sprite2D = $Bubble

var kind := Kind.INFO
var text := ""
var swim_position := Vector2.ZERO   ## The swim's tile, in world pixels at land level.
var age := 0.0


## Called before it's added to the scene.
func set_up(new_kind: Kind, new_text: String, new_swim_position: Vector2) -> void:
	kind = new_kind
	text = new_text
	swim_position = new_swim_position


func _ready() -> void:
	var is_face := kind == Kind.HAPPY or kind == Kind.SAD
	pill.visible = not is_face
	bubble.visible = is_face
	if is_face:
		SpriteSheet.load_sheet("wildlife_and_effects").set_frame(bubble, "bubble_happy" if kind == Kind.HAPPY else "bubble_sad")
	else:
		_fill_pill()
	_update()


## Turns a fish's pop-up into the orange one for a notable record.
func show_as_record() -> void:
	kind = Kind.RECORD
	_fill_pill()


func _fill_pill() -> void:
	pill.theme_type_variation = STYLES[kind]
	pill_label.theme_type_variation = StringName(str(STYLES[kind]) + "Text")
	pill_label.text = text
	pill.reset_size()
	pill.position = -pill.size / 2.0


func _process(delta: float) -> void:
	age += delta
	if age > SECONDS:
		queue_free()
	else:
		_update()


func _update() -> void:
	modulate.a = clampf((SECONDS - age) / FADE_SECONDS, 0.0, 1.0)
	if bubble.visible:
		position = swim_position - Vector2(0, 30.0 + age * 6.0)
		scale = Vector2.ONE * (0.6 + 0.4 * minf(1.0, age * 6.0))   # pops up to full size
	else:
		position = swim_position - Vector2(0, 44.0 + age * 14.0)
