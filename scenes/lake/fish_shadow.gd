class_name FishShadow
extends Node2D
## One fish's shadow, swimming about under the water (see LakeFishShadows).
##
## The sprites are drawn flat, as if looking straight down. A Transform2D lays them on the
## isometric water: its x and y axes are where one tile across and one tile down the grid
## end up on screen.

const TILE_PIXELS := 64.0                 ## The sprites are drawn 1 tile = 64 game pixels long.
const TAIL_FRAMES := 9
const WIDEST_SWAY := 0.6                  ## The tail's angle, in radians, in the end frames.
const ARRIVED := 0.08

@onready var sprite: Sprite2D = $Sprite

var species := "carp"
var length_in_tiles := 0.5
var grid_position := Vector2.ZERO
var target := Vector2.ZERO
var cruising_speed := 0.5
var heading := 0.0                        ## Radians, in grid space.
var speed := 0.0                          ## Tiles a second.
var smoothed_speed := 0.0                 ## Follows speed, so the tail doesn't jump.
var tail_phase := 0.0

var _sheet := SpriteSheet.load_sheet("fish_shadows")


func set_weight(weight_lb: float) -> void:
	length_in_tiles = (12.0 + weight_lb * 0.6) / 36.0


## temperature_factor is 0 in cold water to 1 in warm: fish swim faster in warm water.
func swim(delta: float, temperature_factor: float) -> void:
	smoothed_speed += (speed - smoothed_speed) * minf(1.0, delta * 1.5)
	tail_phase += delta * (2.2 + smoothed_speed * 5.0)
	var to_target := target - grid_position
	var distance := to_target.length()
	if has_arrived():
		speed = 0.0
		return
	var turn := angle_difference(heading, to_target.angle())
	heading += turn * minf(1.0, delta * 3.0)
	speed = cruising_speed * (0.12 + temperature_factor) * maxf(0.2, cos(turn))
	grid_position += Vector2.from_angle(heading) * minf(distance, speed * delta)


func has_arrived() -> bool:
	return grid_position.distance_to(target) < ARRIVED


## Puts the sprite where the fish is, bending its tail and fading it with depth.
func show_in_water(depth: float) -> void:
	var sway := sin(tail_phase) * (0.14 + smoothed_speed * 0.45)
	var frame := clampi(roundi(sway / WIDEST_SWAY * 4.0) + 4, 0, TAIL_FRAMES - 1)
	_sheet.set_frame(sprite, "shadow_%s_%d" % [species, frame])
	var on_water := Transform2D(
		Vector2(LakeGeometry.TILE_WIDTH, LakeGeometry.TILE_HEIGHT) / 2.0 / TILE_PIXELS,
		Vector2(-LakeGeometry.TILE_WIDTH, LakeGeometry.TILE_HEIGHT) / 2.0 / TILE_PIXELS,
		LakeGeometry.grid_to_world(grid_position.x, grid_position.y) + Vector2(0, 2))
	transform = on_water * Transform2D(heading, Vector2.ONE * length_in_tiles, 0.0, Vector2.ZERO)
	modulate.a = 0.58 - depth * 0.03
