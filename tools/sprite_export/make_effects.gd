extends SceneTree
## Makes the effects sprite sheet (soft glow, bite alarm light, water ripples), which the
## web game draws as it goes. Run from the project folder:
##   godot --headless --script res://tools/sprite_export/make_effects.gd
## Like the other sheets, don't run it again once effects.png has been hand-edited.

const PIXELS_PER_GAME_PIXEL := 2
const CELL := 112
const GLOW_RADIUS := 26.0
const RIPPLE_FRAMES := 9


func _initialize() -> void:
	var frame_names: Array[String] = ["glow", "light_core"]
	for k in RIPPLE_FRAMES:
		frame_names.append("ripple_%d" % k)
	frame_names.append("drop")
	var image := Image.create_empty(CELL * frame_names.size(), CELL, false, Image.FORMAT_RGBA8)
	image.fill(Color(1, 1, 1, 0))   # white, so faded edges don't darken
	var frames := {}
	for index in frame_names.size():
		frames[frame_names[index]] = {"x": index * CELL, "y": 0, "w": CELL, "h": CELL}
		for y in CELL:
			for x in CELL:
				var point := (Vector2(x, y) + Vector2(0.5, 0.5) - Vector2(CELL, CELL) / 2.0) / PIXELS_PER_GAME_PIXEL
				image.set_pixel(index * CELL + x, y, Color(1, 1, 1, _alpha(frame_names[index], point)))
	image.save_png("res://assets/sprites/effects.png")
	var meta := {
		"image": "effects.png", "scale": PIXELS_PER_GAME_PIXEL, "cell_width": CELL, "cell_height": CELL,
		"anchor_x": CELL / 2, "anchor_y": CELL / 2, "columns": frame_names.size(),
		"note": "White, tinted in game. glow: a soft light 26 game pixels in radius (bivvies, bite alarms). light_core: the bright middle of a bite alarm light. ripple_<0-8>: a spreading ring on the water, smallest first. drop: a drop of water, 2 game pixels in radius. Anchor = the middle.",
		"frames": frames,
	}
	var file := FileAccess.open("res://assets/sprites/effects.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(meta, "\t", false) + "\n")
	file.close()
	quit()


func _alpha(frame_name: String, point: Vector2) -> float:
	match frame_name:
		"glow":
			return clampf(1.0 - point.length() / GLOW_RADIUS, 0.0, 1.0)
		"light_core":
			return clampf((0.55 - point.length()) * PIXELS_PER_GAME_PIXEL + 0.5, 0.0, 1.0)
		"drop":
			return clampf((2.0 - point.length()) * PIXELS_PER_GAME_PIXEL + 0.5, 0.0, 1.0)
	# A ring half as tall as it is wide, 1 game pixel thick, growing from 2 to 11.
	var radius := 2.0 + 9.0 * frame_name.get_slice("_", 1).to_int() / (RIPPLE_FRAMES - 1)
	var length := Vector2(point.x, point.y * 2.0).length()
	var slope := Vector2(point.x, point.y * 4.0).length() / maxf(length, 0.001)
	var distance := absf(length - radius) / maxf(slope, 0.001)
	return clampf((0.5 - distance) * PIXELS_PER_GAME_PIXEL + 0.5, 0.0, 1.0)
