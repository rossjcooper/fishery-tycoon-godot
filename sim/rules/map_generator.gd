class_name MapGenerator
extends RefCounted
## Builds the Willow Pond map from a seed: a wobbly round lake with an island,
## depths, reeds, a footpath, the car park, the hut and trees.
## Ported from Sim.gen() in the web game. Same seed, same map.

const SIZE := GameDefs.MAP_SIZE


static func generate(seed_value: int) -> Array[MapTile]:
	var random := SeededRandom.new(seed_value)
	var tiles: Array[MapTile] = []
	var centre_x := 13.5
	var centre_y := 12.5
	var shore_phases: Array[float] = [random.next_float() * 6.28, random.next_float() * 6.28, random.next_float() * 6.28]
	var island_x := centre_x + 2.6
	var island_y := centre_y - 1.8

	# Lake radius at an angle: a circle with a few wobbles so the shore looks natural.
	var shore_radius := func(angle: float) -> float:
		return 7.3 * (1.0 + 0.13 * sin(2.0 * angle + shore_phases[0]) + 0.08 * sin(3.0 * angle + shore_phases[1]) + 0.05 * sin(5.0 * angle + shore_phases[2]))

	for y in SIZE:
		for x in SIZE:
			var offset_x := x - centre_x
			var offset_y := y - centre_y
			var distance := JsCompat.hypot(offset_x, offset_y)
			var radius: float = shore_radius.call(atan2(offset_y, offset_x))
			var island_distance := JsCompat.hypot(x - island_x, y - island_y)
			var is_island := island_distance < 1.5 and distance < radius
			var is_water := distance < radius and not is_island
			var depth := 0.0
			if is_water:
				depth = 1.0 + (1.0 - distance / radius) * 8.5 - ((3.2 - island_distance) * 1.6 if island_distance < 3.2 else 0.0) + (random.next_float() - 0.5) * 0.8
				depth = maxf(0.8, minf(9.5, depth))
			var tile := MapTile.new()
			tile.x = x
			tile.y = y
			tile.terrain = "water" if is_water else "grass"
			tile.depth = JsCompat.round_to_places(depth, 1)
			tile.shade = random.next_float()
			tile.is_island = is_island
			tile.distance_from_shore = distance - radius
			tiles.append(tile)

	for tile in tiles:
		if tile.terrain == "water":
			if tile.depth < 2.4 and random.next_float() < 0.45:
				tile.has_reeds = true
			continue
		if tile.x <= 4 and tile.y >= SIZE - 6 and tile.y <= SIZE - 2:
			tile.terrain = "gravel"   # the car park
		elif tile.distance_from_shore > 2.2 and tile.distance_from_shore < 3.3:
			tile.terrain = "path"

	# A footpath from the car park up to the lakeside path, in steps.
	var path_x := 5
	var path_y := SIZE - 4
	while path_x < SIZE and path_y >= 0:
		var step_tile := tile_at(tiles, path_x, path_y)
		if step_tile == null or step_tile.terrain == "path" or step_tile.terrain == "water":
			break
		step_tile.terrain = "path"
		if (path_x + path_y) % 2 != 0:
			path_x += 1
		else:
			path_y -= 1

	var hut_tile := tile_at(tiles, 5, SIZE - 7)
	if hut_tile != null and hut_tile.terrain == "grass":
		hut_tile.has_hut = true

	var tree_random := SeededRandom.new(seed_value + 99)
	var pick_weighted := func(options: Array) -> String:
		var roll := tree_random.next_float()
		var index := 0
		while roll > options[index][1] and index < options.size() - 1:
			roll -= options[index][1]
			index += 1
		return options[index][0]

	for tile in tiles:
		if tile.terrain != "grass" or tile.has_hut:
			continue
		var is_edge := tile.x < 1 or tile.y < 1 or tile.x > SIZE - 2 or tile.y > SIZE - 2
		var has_tree := false
		if tile.is_island:
			has_tree = random.next_float() < 0.55
		elif tile.distance_from_shore > 3.3:
			has_tree = random.next_float() < (0.7 if is_edge else 0.28)
		elif tile.distance_from_shore > 1.2 and tile.distance_from_shore < 2.2:
			has_tree = random.next_float() < 0.12
		if not has_tree:
			continue
		if tile.is_island:
			tile.tree = pick_weighted.call([["willow", 0.6], ["oak", 0.4]])
		elif tile.distance_from_shore < 2.2:
			tile.tree = pick_weighted.call([["willow", 0.7], ["bush", 0.3]])
		elif is_edge:
			tile.tree = pick_weighted.call([["pine", 0.55], ["oak", 0.25], ["birch", 0.2]])
		else:
			tile.tree = pick_weighted.call([["oak", 0.38], ["birch", 0.27], ["pine", 0.15], ["bush", 0.2]])

	for tile in tiles:
		tile.is_bank = false
		if tile.terrain != "grass" or tile.tree != "" or tile.has_hut or tile.is_island:
			continue
		for direction in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var neighbour := tile_at(tiles, tile.x + direction.x, tile.y + direction.y)
			if neighbour != null and neighbour.terrain == "water":
				tile.is_bank = true
				break
	return tiles


static func tile_at(tiles: Array[MapTile], x: int, y: int) -> MapTile:
	if x >= 0 and y >= 0 and x < SIZE and y < SIZE:
		return tiles[y * SIZE + x]
	return null
