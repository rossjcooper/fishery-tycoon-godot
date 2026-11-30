class_name LakeLeaps
extends Node2D
## Now and then a fish leaps clear of the water and lands with a splash. More often in warm
## water, and at dawn and dusk. tickCrash() in the web game.

const LEAP_SECONDS := 0.85
const GRAVITY := 260.0                    ## Game pixels a second, each second.
const SPRAY_COLOUR := Color(0.902, 0.949, 1.0, 0.85)
const DROP_SPRITE_RADIUS := 2.0
const CHANCE_FROM_A_SHADOW := 0.7
const CHANCE_OF_BIG := 0.35

var ripples: LakeRipples
var fish_shadows: LakeFishShadows

var _seconds_to_next := 8.0 + randf() * 20.0
var _is_asked_for := false                ## By the debug menu: happens even with no fish.
var _leaps: Array[Dictionary] = []        ## {"sprite", "from", "to", "is_big", "age"}; from and to are grid positions.
var _drops: Array[Dictionary] = []        ## {"sprite", "base", "sideways", "height", "speed_across", "speed_up"}
var _wildlife_sheet := SpriteSheet.load_sheet("wildlife_and_effects")
var _effects_sheet := SpriteSheet.load_sheet("effects")


func _process(delta: float) -> void:
	_move_leaps(delta)
	_move_drops(delta)
	if not Game.is_running() or (Game.simulation.state.fish.is_empty() and not _is_asked_for):
		return
	_seconds_to_next -= delta
	if _seconds_to_next <= 0.0 or _is_asked_for:
		_is_asked_for = false
		_seconds_to_next = seconds_between_leaps(randf(), Game.simulation.lake_rules.weather().water_temp, Game.simulation.state.minute_of_day / 60.0)
		start_leap()


## For the debug menu: leap as soon as time is running.
func leap_soon() -> void:
	_is_asked_for = true


func clear() -> void:
	for each: Dictionary in _leaps + _drops:
		(each.sprite as Sprite2D).queue_free()
	_leaps.clear()
	_drops.clear()
	_is_asked_for = false


static func seconds_between_leaps(random: float, water_temp: float, hour: float) -> float:
	var warmth := 1.0 if water_temp > 14.0 else (0.6 if water_temp > 8.0 else 0.2)
	var is_dawn_or_dusk := (hour >= 5.0 and hour < 8.5) or (hour >= 18.0 and hour < 21.5)
	return (25.0 + random * 55.0) / (warmth * (1.6 if is_dawn_or_dusk else 1.0))


func start_leap() -> void:
	var shadow := fish_shadows.random_shadow()
	var from: Vector2
	if shadow != null and randf() < CHANCE_FROM_A_SHADOW:
		from = shadow.grid_position
	else:
		var water := Game.simulation.map_tiles.filter(func(map_tile: MapTile) -> bool: return map_tile.terrain == "water")
		var chosen: MapTile = water.pick_random()
		from = Vector2(chosen.x, chosen.y)
	var to := from + Vector2.from_angle(randf() * TAU) * 0.6
	var landing := Game.simulation.tile(roundi(to.x), roundi(to.y))
	if landing == null or landing.terrain != "water":
		to = from + Vector2(0.01, 0.0)   # straight up and down
	var is_big := randf() < CHANCE_OF_BIG
	# The sprite's anchor is 2px above the middle of the fish, which it should turn about.
	var sprite := _wildlife_sheet.make_sprite("carp_leap_big" if is_big else "carp_leap")
	sprite.offset -= Vector2(0, 2) * _wildlife_sheet.pixels_per_game_pixel
	add_child(sprite)
	_leaps.append({"sprite": sprite, "from": from, "to": to, "is_big": is_big, "age": 0.0})
	_splash(from, 4)
	ripples.add_ripple(from)
	_move_leaps(0.0)


func _move_leaps(delta: float) -> void:
	for leap: Dictionary in _leaps.duplicate():
		leap.age += delta
		var sprite: Sprite2D = leap.sprite
		if leap.age >= LEAP_SECONDS:
			_leaps.erase(leap)
			sprite.queue_free()
			_splash(leap.to, 14 if leap.is_big else 9)
			for ring in 3:
				ripples.add_ripple(leap.to, ring * 0.22)
			continue
		var progress: float = leap.age / LEAP_SECONDS
		var start := LakeGeometry.grid_to_world(leap.from.x, leap.from.y)
		var finish := LakeGeometry.grid_to_world(leap.to.x, leap.to.y)
		var height := 30.0 if leap.is_big else 22.0
		sprite.position = start.lerp(finish, progress) + Vector2(0, 2.0 - sin(PI * progress) * height)
		# Nose along the arc; mirrored when leaping left.
		var across := absf(finish.x - start.x) + 0.5
		var down := (finish.y - start.y) - cos(PI * progress) * PI * height
		var direction := -1.0 if finish.x < start.x else 1.0
		var size := 1.0 / _wildlife_sheet.pixels_per_game_pixel
		sprite.transform = Transform2D(Vector2(direction, 0), Vector2(0, 1), sprite.position) * Transform2D(atan2(down, across * 3.0), Vector2(size, size), 0.0, Vector2.ZERO)


## Throws up drops of water.
func _splash(grid_position: Vector2, drop_count: int) -> void:
	for drop in drop_count:
		var speed_across := cos(randf() * TAU) * (6.0 + randf() * 22.0)
		var sprite := _effects_sheet.make_sprite("drop")
		sprite.scale *= (0.8 + randf() * 1.1) / DROP_SPRITE_RADIUS
		sprite.modulate = SPRAY_COLOUR
		var base := LakeGeometry.grid_to_world(grid_position.x, grid_position.y) + Vector2(0, 2)
		sprite.position = base
		add_child(sprite)
		_drops.append({"sprite": sprite, "base": base, "sideways": 0.0, "height": 0.0, "speed_across": speed_across, "speed_up": 45.0 + randf() * 65.0})


func _move_drops(delta: float) -> void:
	for drop: Dictionary in _drops.duplicate():
		drop.speed_up -= GRAVITY * delta
		drop.height += drop.speed_up * delta
		drop.sideways += drop.speed_across * delta
		var sprite: Sprite2D = drop.sprite
		if drop.height < 0.0:
			_drops.erase(drop)
			sprite.queue_free()
		else:
			sprite.position = drop.base + Vector2(drop.sideways, -drop.height)
