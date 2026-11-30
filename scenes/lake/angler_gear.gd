class_name AnglerGear
extends Node2D
## The parts of an angler's tackle that move: a carp angler's two bobbins and the lights on
## their bite alarms, or a float angler's line and float. The rods are part of the angler's
## sprite, which lists where these go (see swims_and_anglers.json).
## Its position is the swim's anchor.

const BITE_MILLISECONDS := 4500
const FLASH_MILLISECONDS := 110
const ROD_COLOURS: Array[Color] = [Color("#e8432e"), Color("#3aa0ff")]
const BITE_GLOW_RADIUS := 3.2
const GLOW_SPRITE_RADIUS := 26.0          ## of the effects sheet's glow, in game pixels
const BOBBIN_STRING_LENGTH := 4.0
const HIGHEST_BOBBIN_LIFT := 3.0

var lights: Array[Node2D] = []
var bobbins: Array[Sprite2D] = []
var float_sprite: Sprite2D

var _bobbin_strings: Array[Line2D] = []
var _float_position := Vector2.ZERO
var _float_line: Line2D
var _peg := 0
var _effects_sheet := SpriteSheet.load_sheet("effects")


## Makes the parts for an angler shown with this frame of the swims_and_anglers sheet.
func set_up(swim_sheet: SpriteSheet, frame: String, peg: int) -> void:
	_peg = peg
	var light_spots := swim_sheet.frame_points(frame, "bite_alarm_lights")
	var bobbin_spots := swim_sheet.frame_points(frame, "bobbins")
	for rod in light_spots.size():
		_add_bobbin(bobbin_spots[rod], ROD_COLOURS[rod])
		_add_light(light_spots[rod], ROD_COLOURS[rod])
	var float_spots := swim_sheet.frame_points(frame, "float")
	if not float_spots.is_empty():
		_float_position = float_spots[0]
		_float_line = _make_line(swim_sheet.frame_points(frame, "rod_tip")[0], 0.6, Color(0.922, 0.922, 0.922, 0.45))
		float_sprite = _effects_sheet.make_sprite("float")
		add_child(float_sprite)
		show_float(0.0)


## milliseconds_since_bite is -1 when there's no bite.
func show_bite(rod_with_bite: int, milliseconds_since_bite: int) -> void:
	var is_biting := milliseconds_since_bite >= 0 and milliseconds_since_bite < BITE_MILLISECONDS
	for rod in lights.size():
		var has_bite := is_biting and rod == rod_with_bite
		lights[rod].visible = has_bite and milliseconds_since_bite / FLASH_MILLISECONDS % 2 == 0
		var lift := minf(HIGHEST_BOBBIN_LIFT, milliseconds_since_bite / 120.0) if has_bite else 0.0
		bobbins[rod].position.y = _bobbin_strings[rod].position.y + BOBBIN_STRING_LENGTH + 0.6 - lift
		_bobbin_strings[rod].set_point_position(1, Vector2(0, BOBBIN_STRING_LENGTH - lift))


## The float bobs gently.
func show_float(seconds: float) -> void:
	if float_sprite == null:
		return
	float_sprite.position = _float_position + Vector2(0, sin(seconds / 0.42 + _peg) * 0.6)
	_float_line.set_point_position(1, float_sprite.position - Vector2(0, 1) - _float_line.position)


func _add_bobbin(hangs_from: Vector2, colour: Color) -> void:
	_bobbin_strings.append(_make_line(hangs_from, 0.5, Color(0.902, 0.902, 0.902, 0.6)))
	var bobbin := _effects_sheet.make_sprite("bobbin")
	bobbin.position = hangs_from + Vector2(0, BOBBIN_STRING_LENGTH + 0.6)
	bobbin.modulate = colour
	add_child(bobbin)
	bobbins.append(bobbin)


## A small light on the rod's alarm, hidden until there's a bite.
func _add_light(where: Vector2, colour: Color) -> void:
	var light := Node2D.new()
	light.position = where
	light.visible = false
	var glow := _effects_sheet.make_sprite("glow")
	glow.scale *= BITE_GLOW_RADIUS / GLOW_SPRITE_RADIUS
	glow.modulate = Color(colour, 0.85)
	light.add_child(glow)
	light.add_child(_effects_sheet.make_sprite("light_core"))
	add_child(light)
	lights.append(light)


## Line2D is Godot's node for a line; it has a second point that moves.
func _make_line(start: Vector2, width: float, colour: Color) -> Line2D:
	var line := Line2D.new()
	line.position = start
	line.points = PackedVector2Array([Vector2.ZERO, Vector2(0, BOBBIN_STRING_LENGTH)])
	line.width = width
	line.default_color = colour
	add_child(line)
	return line
