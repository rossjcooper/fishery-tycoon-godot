class_name PoacherMarker
extends CanvasLayer
## Drawn over the dark during a raid: the poacher's torch beam, a pulsing ring, the time left
## and "Tap to chase off". It's in screen space, so the words stay readable when zoomed out,
## and follows the poacher by converting their place on the map to a place on screen.

const PULSES_PER_SECOND := 1.4
const RING_SPRITE_RADIUS := 24.0
const RING_COLOUR := Color("#ff5a4a")
const BEAM_COLOUR := Color(1.0, 0.961, 0.706, 0.55)

## Set in main.tscn.
@export var lake_view: LakeView

@onready var marker: Node2D = %Marker
@onready var beam: Sprite2D = %Beam
@onready var ring: Sprite2D = %Ring
@onready var label_holder: Control = %LabelHolder
@onready var time_bar: ProgressBar = %TimeBar

var _time := 0.0


func _ready() -> void:
	SpriteSheet.load_sheet("torch_beam").set_frame(beam, "torch_beam")
	SpriteSheet.load_sheet("effects").set_frame(ring, "ring")
	beam.modulate = BEAM_COLOUR
	var glowing := CanvasItemMaterial.new()
	glowing.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	beam.material = glowing


func _process(delta: float) -> void:
	_time += delta
	visible = Game.simulation.state.raid != null
	if not visible:
		return
	var poacher := lake_view.poacher
	var map_to_screen := lake_view.get_viewport().get_canvas_transform()
	var zoom := map_to_screen.get_scale().x
	var size := maxf(0.7, zoom)
	marker.position = map_to_screen * (poacher.feet_position() - Vector2(0, 20))   # their head
	beam.rotation = poacher.facing_angle()
	beam.scale = Vector2.ONE * zoom
	var pulse := fmod(_time * PULSES_PER_SECOND, 1.0)
	ring.position = Vector2(0, 8.0 * zoom)
	ring.scale = Vector2.ONE * 0.5 * (14.0 + pulse * 22.0) * size / RING_SPRITE_RADIUS
	ring.modulate = Color(RING_COLOUR, 1.0 - pulse)
	label_holder.position = Vector2(0, -34.0 * size)
	time_bar.value = poacher.share_of_time_left()
