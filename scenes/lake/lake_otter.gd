class_name LakeOtter
extends Node2D
## The otter swimming about the lake at night, while it can get through the fence.

const SPEED := 0.9                        ## Tiles a second.
const ROAMING_TILES := 5.0

var grid_position := Vector2.ZERO
var target := Vector2.ZERO
var _has_started := false
var _water_tiles: Array[MapTile] = []
var _sprite: Sprite2D


func _ready() -> void:
	var sheet := SpriteSheet.load_sheet("lake_objects")
	_sprite = sheet.make_sprite("otter")
	# The sprite's anchor is 2px above the otter's middle, which it should turn about.
	_sprite.offset -= Vector2(0, 2) * sheet.pixels_per_game_pixel
	add_child(_sprite)


func start_lake() -> void:
	_has_started = false
	_water_tiles.assign(Game.simulation.map_tiles.filter(func(map_tile: MapTile) -> bool: return map_tile.terrain == "water"))


func _process(delta: float) -> void:
	visible = is_about()
	if not visible:
		return
	if not _has_started or Game.is_running():
		swim(minf(0.1, delta))
	_sprite.position = LakeGeometry.grid_to_world(grid_position.x, grid_position.y) + Vector2(0, 2)


func is_about() -> bool:
	var hour := Game.simulation.state.minute_of_day / 60.0
	return Game.simulation.lake_rules.is_otter_in() and (hour < 5.5 or hour >= 21.0)


func swim(delta: float) -> void:
	if not _has_started:
		_has_started = true
		var start: MapTile = _water_tiles.pick_random()
		grid_position = Vector2(start.x, start.y)
		target = grid_position
	var to_target := target - grid_position
	if to_target.length() < 0.1:
		var near_by := _water_tiles.filter(func(map_tile: MapTile) -> bool: return absf(map_tile.x - grid_position.x) + absf(map_tile.y - grid_position.y) < ROAMING_TILES)
		var chosen: MapTile = near_by.pick_random() if not near_by.is_empty() else _water_tiles[0]
		target = Vector2(chosen.x, chosen.y)
		return
	grid_position += to_target.normalized() * minf(to_target.length(), SPEED * delta)
	_sprite.rotation = LakeGeometry.grid_to_world(to_target.x, to_target.y).angle()
