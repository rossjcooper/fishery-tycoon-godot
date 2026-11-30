class_name LakeBird
extends RefCounted
## One duck or swan. It flies in, lands, swims about, then runs across the water to take off
## again (or just flies over). Looked after by LakeBirds. Positions are in grid units; height
## is in game pixels above the water.

enum State { FLYING, SWIMMING, TAKING_OFF }

const LEFT_THE_MAP := GameDefs.MAP_SIZE * 1.05
const SHADOW_SPRITE_WIDTH := 9.0

var is_swan := false
var is_male := false
var state := State.FLYING
var will_land := false
var is_gone := false                      ## Flown away: LakeBirds removes it.
var position := Vector2.ZERO
var target := Vector2.ZERO
var leaving_for := Vector2.ZERO
var height := 0.0
var cruising_height := 50.0
var flying_speed := 2.9                   ## Tiles a second.
var heading := 0.0                        ## Radians, on screen.
var wing_phase := 0.0
var seconds_in_state := 0.0
var seconds_to_stay := 60.0
var seconds_to_pause := 0.0

var ripples: LakeRipples
var leaps: LakeLeaps                      ## For the splash when it lands.
var water_tiles: Array[MapTile] = []

var swimming_sprite: Sprite2D
var flying_sprite: Sprite2D
var shadow_sprite: Sprite2D

var _sheet := SpriteSheet.load_sheet("wildlife_and_effects")


## Makes its sprites. Swimming birds are drawn low, flying birds above everything.
func make_sprites(low_layer: Node2D, high_layer: Node2D) -> void:
	swimming_sprite = _sheet.make_sprite(_frame_prefix() + "_swim")
	flying_sprite = _sheet.make_sprite(_frame_prefix() + "_fly_0")
	shadow_sprite = SpriteSheet.load_sheet("effects").make_sprite("shadow")
	low_layer.add_child(shadow_sprite)
	low_layer.add_child(swimming_sprite)
	high_layer.add_child(flying_sprite)


func remove_sprites() -> void:
	for sprite: Sprite2D in [swimming_sprite, flying_sprite, shadow_sprite]:
		sprite.queue_free()


func move(delta: float, is_daytime: bool) -> void:
	seconds_in_state += delta
	wing_phase += delta * (7.0 if is_swan else 12.0)
	match state:
		State.FLYING:
			_fly(delta)
		State.SWIMMING:
			_swim(delta, is_daytime)
		State.TAKING_OFF:
			_take_off(delta)


func is_on_water() -> bool:
	return state == State.SWIMMING or (state == State.TAKING_OFF and height < 2.0)


## Moves the sprites to match.
func show(time: float) -> void:
	var on_screen := LakeGeometry.grid_to_world(position.x, position.y)
	swimming_sprite.visible = is_on_water()
	flying_sprite.visible = not is_on_water()
	shadow_sprite.visible = not is_on_water()
	if is_on_water():
		swimming_sprite.position = on_screen + Vector2(0, sin(time * 2.0 + wing_phase) * 0.4)
		swimming_sprite.scale.x = absf(swimming_sprite.scale.x) * (-1.0 if cos(heading) < 0.0 else 1.0)
		return
	_sheet.set_frame(flying_sprite, "%s_fly_%d" % [_frame_prefix(), wing_frame(wing_phase)])
	# The sprite's anchor is 2px above the bird's middle, which it should turn about.
	flying_sprite.offset -= Vector2(0, 2) * _sheet.pixels_per_game_pixel
	flying_sprite.position = on_screen + Vector2(0, 2.0 - height)
	flying_sprite.rotation = heading
	var shadow_size := maxf(0.3, 1.0 - height / 120.0)
	shadow_sprite.position = on_screen + Vector2(0, 2)
	shadow_sprite.scale = Vector2.ONE * 0.5 * shadow_size * (1.0 if is_swan else 6.0 / SHADOW_SPRITE_WIDTH)
	shadow_sprite.modulate = Color(0, 0, 0, 0.18 * shadow_size)


static func wing_frame(phase: float) -> int:
	return posmod(roundi(phase / TAU * 8.0), 8)


func _frame_prefix() -> String:
	if is_swan:
		return "swan"
	return "duck_drake" if is_male else "duck_hen"


## Turns towards a direction in grid space.
func _turn_towards(grid_direction: Vector2, delta: float) -> void:
	var wanted := LakeGeometry.grid_to_world(grid_direction.x, grid_direction.y).angle()
	heading += angle_difference(heading, wanted) * minf(1.0, delta * 3.0)


func _fly(delta: float) -> void:
	var to_target := target - position
	var distance := to_target.length()
	_turn_towards(to_target, delta)
	if not will_land:
		position += to_target.normalized() * flying_speed * delta
		if distance < 0.3 or (position.distance_to(LakeBirds.LAKE_CENTRE) > LEFT_THE_MAP and seconds_in_state > 3.0):
			is_gone = true
		return
	# Coming down: lower and slower as it gets close.
	height = minf(cruising_height, distance * 14.0)
	position += to_target.normalized() * minf(distance, flying_speed * clampf(distance / 3.0, 0.35, 1.0) * delta)
	if distance < 0.08:
		state = State.SWIMMING
		height = 0.0
		seconds_in_state = 0.0
		target = position
		for ring in 3:
			ripples.add_ripple(position, ring * 0.2)
		leaps.splash(position, 8 if is_swan else 4)


func _swim(delta: float, is_daytime: bool) -> void:
	var to_target := target - position
	var distance := to_target.length()
	if distance < 0.05:
		var near_by := water_tiles.filter(func(map_tile: MapTile) -> bool: return absf(map_tile.x - position.x) + absf(map_tile.y - position.y) < 4.0)
		var chosen: MapTile = near_by.pick_random() if not near_by.is_empty() else water_tiles[0]
		target = Vector2(chosen.x + randf_range(-0.3, 0.3), chosen.y + randf_range(-0.3, 0.3))
		seconds_to_pause = randf_range(0.0, 4.0)
	else:
		seconds_to_pause -= delta
		if seconds_to_pause < 0.0:
			_turn_towards(to_target, delta)
			position += to_target.normalized() * minf(distance, (0.22 if is_swan else 0.3) * delta)
			if randf() < delta * 0.6:
				ripples.add_ripple(position, -0.3)
	if seconds_in_state > seconds_to_stay or not is_daytime:
		state = State.TAKING_OFF
		seconds_in_state = 0.0
		leaving_for = LakeBirds.LAKE_CENTRE + Vector2.from_angle(randf() * TAU) * GameDefs.MAP_SIZE * 1.2


func _take_off(delta: float) -> void:
	var to_leave := leaving_for - position
	_turn_towards(to_leave, delta)
	position += to_leave.normalized() * flying_speed * minf(1.0, 0.2 + seconds_in_state * 0.5) * delta
	height = maxf(0.0, (seconds_in_state - (1.2 if is_swan else 0.5)) * 25.0)
	if height < 3.0 and randf() < delta * 14.0:
		ripples.add_ripple(position, -0.2)
	if height >= cruising_height * 0.8:
		state = State.FLYING
		will_land = false
		target = leaving_for
		seconds_in_state = 0.0
