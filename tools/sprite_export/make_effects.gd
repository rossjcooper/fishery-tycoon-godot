extends SceneTree
## Makes the effects sprite sheet (soft glow, bite alarm light, water ripples), which the
## web game draws as it goes. Run from the project folder:
##   godot --headless --script res://tools/sprite_export/make_effects.gd
## Like the other sheets, don't run it again once effects.png has been hand-edited.

const PIXELS_PER_GAME_PIXEL := 2
const CELL := 112
const GLOW_RADIUS := 26.0
const RIPPLE_FRAMES := 9
const BEAM_LENGTH := 150
const BEAM_HALF_ANGLE := 0.32


func _initialize() -> void:
	var frame_names: Array[String] = ["glow", "light_core"]
	for k in RIPPLE_FRAMES:
		frame_names.append("ripple_%d" % k)
	frame_names.append_array(["drop", "shadow", "ring", "bobbin", "float", "rain", "leaf", "sparkle"])
	var image := Image.create_empty(CELL * frame_names.size(), CELL, false, Image.FORMAT_RGBA8)
	image.fill(Color(1, 1, 1, 0))   # white, so faded edges don't darken
	var frames := {}
	for index in frame_names.size():
		frames[frame_names[index]] = {"x": index * CELL, "y": 0, "w": CELL, "h": CELL}
		for y in CELL:
			for x in CELL:
				var point := (Vector2(x, y) + Vector2(0.5, 0.5) - Vector2(CELL, CELL) / 2.0) / PIXELS_PER_GAME_PIXEL
				image.set_pixel(index * CELL + x, y, _colour(frame_names[index], point))
	image.save_png("res://assets/sprites/effects.png")
	var meta := {
		"image": "effects.png", "scale": PIXELS_PER_GAME_PIXEL, "cell_width": CELL, "cell_height": CELL,
		"anchor_x": CELL / 2, "anchor_y": CELL / 2, "columns": frame_names.size(),
		"note": "White, tinted in game. glow: a soft light 26 game pixels in radius (bivvies, bite alarms). light_core: the bright middle of a bite alarm light. ripple_<0-8>: a spreading ring on the water, smallest first. drop: a drop of water, 2 game pixels in radius. shadow: under a flying bird, 18 x 6 game pixels. ring: 24 game pixels in radius. bobbin, rain (18 long), leaf and sparkle: as named. float is in colour. Anchor = the middle (the waterline for float).",
		"frames": frames,
	}
	var file := FileAccess.open("res://assets/sprites/effects.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(meta, "\t", false) + "\n")
	file.close()
	_make_torch_beam()
	quit()


## The poacher's torch: a wedge of light pointing right, fading out.
func _make_torch_beam() -> void:
	var size := Vector2i(BEAM_LENGTH + 4, 2 * ceili(BEAM_LENGTH * sin(BEAM_HALF_ANGLE)) + 4)
	var anchor := Vector2(2, size.y / 2)
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y in size.y:
		for x in size.x:
			var point := Vector2(x, y) + Vector2(0.5, 0.5) - anchor
			var distance_inside := (BEAM_HALF_ANGLE - absf(point.angle())) * point.length()
			image.set_pixel(x, y, Color(1, 1, 1, clampf(1.0 - point.length() / BEAM_LENGTH, 0.0, 1.0) * clampf(distance_inside + 0.5, 0.0, 1.0)))
	image.save_png("res://assets/sprites/torch_beam.png")
	var file := FileAccess.open("res://assets/sprites/torch_beam.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({
		"image": "torch_beam.png", "scale": 1, "cell_width": size.x, "cell_height": size.y,
		"anchor_x": anchor.x, "anchor_y": anchor.y, "columns": 1,
		"note": "A poacher's torch beam, white and tinted in game, pointing right (rotate it). Anchor = the torch.",
		"frames": {"torch_beam": {"x": 0, "y": 0, "w": size.x, "h": size.y}},
	}, "\t", false) + "\n")
	file.close()


func _colour(frame_name: String, point: Vector2) -> Color:
	if frame_name != "float":
		return Color(1, 1, 1, _alpha(frame_name, point))
	# An orange tip standing in a small ring of disturbed water.
	var water := clampf((1.0 - Vector2(point.x / 2.6, point.y / 1.1).length()) * 1.1 * PIXELS_PER_GAME_PIXEL + 0.5, 0.0, 1.0) * 0.5
	var tip := _box(point - Vector2(0, -1.7), Vector2(0.8, 1.5))
	return Color(1, 1, 1, water).blend(Color(Color("#ff5a1f"), tip)) if tip > 0.0 else Color(1, 1, 1, water)


## 1 inside a box of this half size, 0 outside, with a soft edge.
func _box(point: Vector2, half_size: Vector2) -> float:
	var inside := half_size - point.abs()
	return clampf(minf(inside.x, inside.y) * PIXELS_PER_GAME_PIXEL + 0.5, 0.0, 1.0)


func _alpha(frame_name: String, point: Vector2) -> float:
	match frame_name:
		"glow":
			return clampf(1.0 - point.length() / GLOW_RADIUS, 0.0, 1.0)
		"light_core":
			return clampf((0.55 - point.length()) * PIXELS_PER_GAME_PIXEL + 0.5, 0.0, 1.0)
		"drop":
			return clampf((2.0 - point.length()) * PIXELS_PER_GAME_PIXEL + 0.5, 0.0, 1.0)
		"shadow":
			return clampf((1.0 - Vector2(point.x / 9.0, point.y / 3.0).length()) * 3.0 * PIXELS_PER_GAME_PIXEL + 0.5, 0.0, 1.0)
		"ring":
			return clampf((1.25 - absf(point.length() - 24.0)) * PIXELS_PER_GAME_PIXEL + 0.5, 0.0, 1.0)
		"bobbin":
			return _box(point, Vector2(0.9, 1.1))
		"rain":
			return _box(point, Vector2(0.65, 9.0))
		"sparkle":
			return _box(point, Vector2(7.0, 0.75))
		"leaf":
			return clampf((1.0 - Vector2(point.x / 4.0, point.y / 2.0).length()) * 2.0 * PIXELS_PER_GAME_PIXEL + 0.5, 0.0, 1.0)
	# A ring half as tall as it is wide, 1 game pixel thick, growing from 2 to 11.
	var radius := 2.0 + 9.0 * frame_name.get_slice("_", 1).to_int() / (RIPPLE_FRAMES - 1)
	var length := Vector2(point.x, point.y * 2.0).length()
	var slope := Vector2(point.x, point.y * 4.0).length() / maxf(length, 0.001)
	var distance := absf(length - radius) / maxf(slope, 0.001)
	return clampf((0.5 - distance) * PIXELS_PER_GAME_PIXEL + 0.5, 0.0, 1.0)
