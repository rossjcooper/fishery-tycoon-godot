class_name LakeGeometry
extends RefCounted
## Converting between map tiles and screen positions, as in the web game.
## The map is isometric: each tile is a 64 x 32 diamond, and land is raised 8px.

const TILE_WIDTH := 64.0
const TILE_HEIGHT := 32.0
const LAND_HEIGHT := 8.0                ## "EL" in the web game.
const MAP_SIZE := GameDefs.MAP_SIZE


## The centre of a tile (or any point in grid units) at water level, in world pixels.
static func grid_to_world(grid_x: float, grid_y: float) -> Vector2:
	return Vector2((grid_x - grid_y) * TILE_WIDTH / 2.0, (grid_x + grid_y) * TILE_HEIGHT / 2.0)


## The same point raised to land level.
static func grid_to_world_on_land(grid_x: float, grid_y: float) -> Vector2:
	return grid_to_world(grid_x, grid_y) - Vector2(0.0, LAND_HEIGHT)


## The reverse of grid_to_world: which grid point is under a world position (at water level).
static func world_to_grid(world_position: Vector2) -> Vector2:
	var across := world_position.x / (TILE_WIDTH / 2.0)
	var down := world_position.y / (TILE_HEIGHT / 2.0)
	return Vector2((across + down) / 2.0, (down - across) / 2.0)


## Objects are drawn back to front by grid x + y (the web game's depth key). In Godot,
## Y-sort orders by the y position of a node, and y = (x + y) * 16, so a depth key turns
## into a y position like this.
static func depth_key_to_y(depth_key: float) -> float:
	return depth_key * TILE_HEIGHT / 2.0


## Which way a bank tile faces the water, as a unit vector in grid space (waterDir() in the web game).
static func water_direction(sim: Simulation, cell: Vector2i) -> Vector2:
	var total_x := 0.0
	var total_y := 0.0
	for offset_y in range(-2, 3):
		for offset_x in range(-2, 3):
			var nearby := sim.tile(cell.x + offset_x, cell.y + offset_y)
			if nearby != null and nearby.terrain == "water":
				var distance := sqrt(offset_x * offset_x + offset_y * offset_y)
				if distance == 0.0:
					distance = 1.0
				total_x += offset_x / distance
				total_y += offset_y / distance
	var length := sqrt(total_x * total_x + total_y * total_y)
	if length == 0.0:
		length = 1.0
	return Vector2(total_x / length, total_y / length)


## The 8 directions the swim sprites were drawn for, named by screen direction.
const DIRECTION_NAMES: Array[String] = ["se", "s", "sw", "w", "nw", "n", "ne", "e"]


## The nearest of the 8 sprite directions to a grid direction. Returns its index.
static func nearest_direction_index(grid_direction: Vector2) -> int:
	return posmod(roundi(atan2(grid_direction.y, grid_direction.x) / (PI / 4.0)), 8)


## The unit grid vector for a direction index (what the sprite was drawn with).
static func direction_vector(direction_index: int) -> Vector2:
	var angle := direction_index * PI / 4.0
	return Vector2(cos(angle), sin(angle)).normalized()
