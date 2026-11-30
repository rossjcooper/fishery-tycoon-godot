class_name LakeSparkles
extends Node2D
## Glints of light that come and go on the water.

const DARKEST_SHADE := 0.55               ## Tiles with more random shade than this have a glint.

var _tiles: Array[MapTile] = []
var _sprites: Array[Sprite2D] = []
var _time := 0.0
var _effects_sheet := SpriteSheet.load_sheet("effects")


func start_lake() -> void:
	for sprite in _sprites:
		sprite.queue_free()
	_sprites.clear()
	_tiles.assign(Game.simulation.map_tiles.filter(func(map_tile: MapTile) -> bool: return map_tile.terrain == "water" and map_tile.shade > DARKEST_SHADE))
	for map_tile in _tiles:
		var sprite := _effects_sheet.make_sprite("sparkle")
		var across := (map_tile.shade - DARKEST_SHADE) * 40.0 - 8.0
		sprite.position = LakeGeometry.grid_to_world(map_tile.x, map_tile.y) + Vector2(across - 2.0, 2.0 + map_tile.shade * 10.0 - 5.0)
		add_child(sprite)
		_sprites.append(sprite)


func _process(delta: float) -> void:
	_time += delta
	for index in _sprites.size():
		var map_tile := _tiles[index]
		_sprites[index].modulate.a = 0.06 + 0.22 * (0.5 + 0.5 * sin(_time * 1.6 + map_tile.shade * 12.0 + map_tile.x * 0.7))
