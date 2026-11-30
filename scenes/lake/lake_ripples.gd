class_name LakeRipples
extends Node2D
## Rings spreading on the water: where a fish is landed, and later rain, birds and fish.

const SECONDS := 1.0
const FRAME_COUNT := 9
const COLOUR := Color(0.902, 0.949, 1.0)

var effects_sheet := SpriteSheet.load_sheet("effects")
var _ages: Dictionary = {}   ## Sprite2D -> seconds since it started (negative: still waiting)


## Starts a ripple at a grid position, after a delay.
func add_ripple(grid_position: Vector2, delay: float = 0.0) -> void:
	var sprite := effects_sheet.make_sprite("ripple_0")
	sprite.position = LakeGeometry.grid_to_world(grid_position.x, grid_position.y) + Vector2(0, 2)
	sprite.visible = false
	add_child(sprite)
	_ages[sprite] = -delay


func _process(delta: float) -> void:
	for sprite: Sprite2D in _ages.keys():
		_ages[sprite] += delta
		var age: float = _ages[sprite]
		if age > SECONDS:
			_ages.erase(sprite)
			sprite.queue_free()
		elif age >= 0.0:
			sprite.visible = true
			effects_sheet.set_frame(sprite, "ripple_%d" % roundi(age * (FRAME_COUNT - 1)))
			sprite.modulate = Color(COLOUR, 0.55 * (1.0 - age))


func clear() -> void:
	for sprite: Sprite2D in _ages:
		sprite.queue_free()
	_ages.clear()
