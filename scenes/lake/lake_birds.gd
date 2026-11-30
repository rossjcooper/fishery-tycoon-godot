class_name LakeBirds
extends Node2D
## Ducks and swans: now and then, by day, a few fly over, and most of them land for a while
## (see LakeBird). This node draws the ones on the water; high_layer draws the ones in the air.

const LAKE_CENTRE := Vector2(13.5, 12.5)
const START_DISTANCE := GameDefs.MAP_SIZE * 0.85
const MOST_BIRDS := 9                     ## No more arrive once there are this many.
const DEEP_FEET := 6.0

var high_layer := Node2D.new()
var ripples: LakeRipples
var leaps: LakeLeaps

var birds: Array[LakeBird] = []
var _water_tiles: Array[MapTile] = []
var _deep_tiles: Array[MapTile] = []
var _seconds_to_next := 6.0 + randf() * 12.0
var _time := 0.0


func _ready() -> void:
	high_layer.name = "BirdsFlying"


## Called when a lake is loaded or a new game starts.
func start_lake() -> void:
	for bird in birds:
		bird.remove_sprites()
	birds.clear()
	_water_tiles.assign(Game.simulation.map_tiles.filter(func(map_tile: MapTile) -> bool: return map_tile.terrain == "water"))
	_deep_tiles.assign(_water_tiles.filter(func(map_tile: MapTile) -> bool: return map_tile.depth > DEEP_FEET))


func _process(delta: float) -> void:
	_time += delta
	if Game.is_running():
		move_birds(minf(0.1, delta))
	for bird in birds:
		bird.show(_time)


func move_birds(delta: float) -> void:
	var hour := Game.simulation.state.minute_of_day / 60.0
	var is_daytime := hour >= 5.5 and hour < 20.0
	_seconds_to_next -= delta
	if _seconds_to_next <= 0.0:
		_seconds_to_next = randf_range(25.0, 70.0)
		if is_daytime and birds.size() < MOST_BIRDS:
			add_flock()
	for bird: LakeBird in birds.duplicate():
		bird.move(delta, is_daytime)
		if bird.is_gone:
			bird.remove_sprites()
			birds.erase(bird)


## One or two swans, or up to four ducks, in a loose V.
func add_flock() -> void:
	var is_swan := randf() < 0.3
	var count := 1 + (1 if randf() < 0.4 else 0) if is_swan else randi_range(1, 4)
	var from_angle := randf() * TAU
	var start := LAKE_CENTRE + Vector2.from_angle(from_angle) * START_DISTANCE
	var will_land := randf() < 0.65
	var target := LAKE_CENTRE - Vector2.from_angle(from_angle + randf_range(-0.5, 0.5)) * START_DISTANCE
	if will_land:
		var landing: MapTile = (_water_tiles if _deep_tiles.is_empty() else _deep_tiles).pick_random()
		target = Vector2(landing.x, landing.y)
	var forwards := (target - start).normalized()
	var sideways := Vector2(forwards.y, -forwards.x)
	var cruising_height := randf_range(55.0, 70.0) if is_swan else randf_range(45.0, 65.0)
	for index in count:
		var side := 1.0 if index % 2 == 1 else -1.0
		var row := ceili(index / 2.0)     # the leader is row 0
		var bird := LakeBird.new()
		bird.is_swan = is_swan
		bird.is_male = randf() < 0.5
		bird.will_land = will_land
		bird.position = start - forwards * row * 0.7 + sideways * side * row * 0.7 * 0.6
		bird.target = target + sideways * side * 0.5 * row
		if will_land and not _is_water(bird.target):
			bird.target = target
		bird.cruising_height = cruising_height
		bird.height = cruising_height + randf_range(-4.0, 4.0)
		bird.flying_speed = 2.2 if is_swan else 2.9
		bird.wing_phase = randf() * TAU
		bird.heading = LakeGeometry.grid_to_world(forwards.x, forwards.y).angle()
		bird.seconds_to_stay = randf_range(40.0, 120.0)
		bird.ripples = ripples
		bird.leaps = leaps
		bird.water_tiles = _water_tiles
		bird.make_sprites(self, high_layer)
		birds.append(bird)


func _is_water(grid_position: Vector2) -> bool:
	var map_tile := Game.simulation.tile(roundi(grid_position.x), roundi(grid_position.y))
	return map_tile != null and map_tile.terrain == "water"
