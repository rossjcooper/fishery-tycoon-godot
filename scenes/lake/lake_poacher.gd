class_name LakePoacher
extends Node2D
## The poacher on the bank during a raid. Their torch, the time left and "Tap to chase off"
## are drawn over the dark by PoacherMarker.

const TAP_RADIUS_ON_SCREEN := 34.0
const TAP_RADIUS_ON_MAP := 30.0

var _sheet := SpriteSheet.load_sheet("lake_objects")
var _sprite: Sprite2D
var _time := 0.0


func _ready() -> void:
	_sprite = _sheet.make_sprite("poacher_s_0")
	add_child(_sprite)


func _process(delta: float) -> void:
	_time += delta
	var raid := Game.simulation.state.raid
	visible = raid != null
	if raid == null:
		return
	var direction := LakeGeometry.DIRECTION_NAMES[_direction_index()]
	_sheet.set_frame(_sprite, "poacher_%s_%d" % [direction, 1 if sin(_time * 6.0) > 0.0 else 0])
	_sprite.position = feet_position() + Vector2(0, LakeGeometry.LAND_HEIGHT)   # its anchor is at water level


## Their feet, in world pixels. They stand a little towards the water.
func feet_position() -> Vector2:
	var raid := Game.simulation.state.raid
	var stand := Vector2(raid.tile) + LakeGeometry.direction_vector(_direction_index()) * 0.25
	return LakeGeometry.grid_to_world_on_land(stand.x, stand.y)


## Which way they're facing on screen, in radians.
func facing_angle() -> float:
	var direction := LakeGeometry.direction_vector(_direction_index())
	return LakeGeometry.grid_to_world(direction.x, direction.y).angle()


## 1 when the raid starts to 0 when they get away.
func share_of_time_left() -> float:
	var raid := Game.simulation.state.raid
	var now := Game.simulation.state.day * 24.0 + Game.simulation.state.minute_of_day / 60.0
	return clampf((raid.until_hour - now) / (raid.until_hour - raid.start_hour), 0.0, 1.0)


## Whether a tap on the map is on them. Easier to hit than they look, however far out the camera is.
func is_tapped(world_position: Vector2, zoom: float) -> bool:
	if Game.simulation.state.raid == null:
		return false
	var radius := maxf(TAP_RADIUS_ON_SCREEN, TAP_RADIUS_ON_MAP * zoom) / zoom
	return world_position.distance_to(feet_position() - Vector2(0, 12)) < radius


func _direction_index() -> int:
	return LakeGeometry.nearest_direction_index(LakeGeometry.water_direction(Game.simulation, Game.simulation.state.raid.tile))
