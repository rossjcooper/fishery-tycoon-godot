class_name LakeView
extends Node2D
## Draws Willow Pond from the sprite sheets: tiles, reeds, trees, the hut, the fence,
## swims with their anglers, bivvies, cars and aerators. It only reads the simulation
## (Game.simulation); it never changes it.
##
## Layers (children, drawn in this order):
##   Water        water tiles
##   FishShadows  fish swimming under the surface (LakeFishShadows)
##   Ripples      rings on the water (LakeRipples)
##   Terrain      reeds, then land tiles, back to front
##   Aerators     sit on the water, above the land tiles like in the web game
##   Birds, Otter ducks and swans on the water (LakeBirds), and the otter (LakeOtter)
##   Gasps        rings where fish gasp for air
##   Objects      trees, hut, fence, cars, swims, bivvies. y_sort_enabled makes Godot
##                draw them in order of their y position, which gives the right overlap.
##   Leaps        fish leaping, and their splashes (LakeLeaps)
##   BirdsFlying  ducks and swans in the air
##   Security     the CCTV camera and locked gate
##   Poacher      during a raid (LakePoacher; see also PoacherMarker)
##   PopUps       messages that float up from swims (LakePopUps)
##
## Static things (tiles, trees) only change texture when the season or snow changes.
## Dynamic things (swims, anglers, cars, fence) are rebuilt when anything about them
## changes; that's cheap at this size.

const BACKGROUND := Color("#3f6d33")
const SNOW_BACKGROUND := Color("#b9c4c8")
## Jacket hues of the 6 angler looks in the sprite sheet, in order.
const ANGLER_LOOK_HUES: Array[int] = [8, 210, 120, 35, 275, 180]
## Where each angler's car parks, by peg (grid coordinates), as in the web game.
const CAR_PARKING_SPOTS: Array[Vector2] = [Vector2(0.2, 22.5), Vector2(1.3, 22.5), Vector2(2.4, 22.5), Vector2(3.5, 22.5), Vector2(0.2, 24.2), Vector2(1.3, 24.2), Vector2(2.4, 24.2), Vector2(3.5, 24.2), Vector2(0.2, 25.8), Vector2(1.3, 25.8), Vector2(2.4, 25.8), Vector2(3.5, 25.8)]
const CAR_KINDS: Array[String] = ["van", "pickup", "estate", "hatch"]
const CAR_COLOURS: Array[String] = ["red", "blue", "white", "black"]
const BITE_MILLISECONDS := 4500
const BITE_FLASH_MILLISECONDS := 110
const BITE_LIGHT_COLOURS: Array[Color] = [Color("#e8432e"), Color("#3aa0ff")]   ## one per rod
const BITE_GLOW_RADIUS := 3.2
const GLOW_SPRITE_RADIUS := 26.0          ## of the effects sheet's glow, in game pixels

var terrain_sheet := SpriteSheet.load_sheet("terrain")
var tree_sheet := SpriteSheet.load_sheet("trees")
var swim_sheet := SpriteSheet.load_sheet("swims_and_anglers")
var bivvy_sheet := SpriteSheet.load_sheet("bivvies")
var car_sheet := SpriteSheet.load_sheet("cars")
var object_sheet := SpriteSheet.load_sheet("lake_objects")
var effects_sheet := SpriteSheet.load_sheet("effects")

var water_layer := Node2D.new()
var fish_shadows := LakeFishShadows.new()
var ripples := LakeRipples.new()
var terrain_layer := Node2D.new()
var aerator_layer := Node2D.new()
var object_layer := Node2D.new()
var leaps := LakeLeaps.new()
var birds := LakeBirds.new()
var otter := LakeOtter.new()
var poacher := LakePoacher.new()
var security_layer := Node2D.new()
var pop_ups := LakePopUps.new()
var dynamic_objects: Array[Node] = []

## Where bivvies are lit tonight, in world pixels. LakeLight puts a glow on each.
var bivvy_glow_positions: Array[Vector2] = []
signal bivvy_glows_changed

var _land_tile_sprites: Dictionary = {}   ## MapTile -> Sprite2D
var _tree_sprites: Dictionary = {}        ## MapTile -> Sprite2D
var _hut_sprite: Sprite2D
var _bite_lights: Dictionary = {}         ## angler id -> the light nodes of their two rods
var _bites: Dictionary = {}               ## angler id -> {"started": milliseconds, "rod": 0 or 1}
var _static_look_key := ""
var _dynamic_key := ""


func _ready() -> void:
	water_layer.name = "Water"
	ripples.name = "Ripples"
	terrain_layer.name = "Terrain"
	aerator_layer.name = "Aerators"
	object_layer.name = "Objects"
	object_layer.y_sort_enabled = true
	pop_ups.name = "PopUps"
	pop_ups.ripples = ripples
	fish_shadows.name = "FishShadows"
	leaps.name = "Leaps"
	leaps.ripples = ripples
	leaps.fish_shadows = fish_shadows
	birds.name = "Birds"
	birds.ripples = ripples
	birds.leaps = leaps
	otter.name = "Otter"
	security_layer.name = "Security"
	poacher.name = "Poacher"
	for layer: Node2D in [water_layer, fish_shadows, ripples, terrain_layer, aerator_layer, birds, otter, fish_shadows.gasp_layer, object_layer, leaps, birds.high_layer, security_layer, poacher, pop_ups]:
		add_child(layer)
	Events.fish_caught.connect(_on_fish_caught)
	Game.game_started.connect(_build_map)
	_build_map()


func _process(_delta: float) -> void:
	var sim := Game.simulation
	var look := LakeLook.from_simulation(sim)
	var look_key := "%s|%d|%s" % [look.ground_look(), look.calendar_day, look.is_snowy()]
	if look_key != _static_look_key:
		_static_look_key = look_key
		_apply_static_look(look)
	var dynamic_key := _describe_dynamic_state(sim, look)
	if dynamic_key != _dynamic_key:
		_dynamic_key = dynamic_key
		_rebuild_dynamic_objects(sim, look)
	_flash_bite_lights()


# --- The map that doesn't move ------------------------------------------------------------

## Creates a sprite for every tile, reed bed, tree and the hut. Called for each new game.
func _build_map() -> void:
	for layer in [water_layer, terrain_layer, aerator_layer, object_layer]:
		for child in layer.get_children():
			child.queue_free()
	ripples.clear()
	leaps.clear()
	fish_shadows.start_lake()
	birds.start_lake()
	otter.start_lake()
	_bites.clear()
	_bite_lights.clear()
	_land_tile_sprites.clear()
	_tree_sprites.clear()
	dynamic_objects.clear()
	_static_look_key = ""
	_dynamic_key = ""
	var sim := Game.simulation
	var size := LakeGeometry.MAP_SIZE
	# Water first, with reeds on top of it.
	for map_tile in sim.map_tiles:
		if map_tile.terrain != "water":
			continue
		var depth_index := clampi(floori(map_tile.depth / 0.95), 0, 9)
		var water := terrain_sheet.make_sprite("water_depth_%d" % depth_index)
		water.position = LakeGeometry.grid_to_world(map_tile.x, map_tile.y)
		water_layer.add_child(water)
	for map_tile in sim.map_tiles:
		if map_tile.has_reeds:
			var reeds := object_sheet.make_sprite("reeds_%d" % mini(2, roundi(map_tile.shade * 2.0)))
			reeds.position = LakeGeometry.grid_to_world(map_tile.x, map_tile.y)
			terrain_layer.add_child(reeds)
	# Land tiles in diagonal rows from the back, so nearer tiles overlap the ones behind.
	for diagonal in 2 * size - 1:
		for x in range(maxi(0, diagonal - size + 1), mini(size - 1, diagonal) + 1):
			var map_tile := sim.tile(x, diagonal - x)
			if map_tile.terrain == "water":
				continue
			var land := Sprite2D.new()
			land.position = LakeGeometry.grid_to_world(map_tile.x, map_tile.y)
			terrain_layer.add_child(land)
			_land_tile_sprites[map_tile] = land
	# Trees and the hut stand in the Y-sorted object layer.
	for map_tile in sim.map_tiles:
		if map_tile.tree != "":
			var tree := Sprite2D.new()
			_add_sorted(tree, LakeGeometry.grid_to_world(map_tile.x, map_tile.y), map_tile.x + map_tile.y, false)
			_tree_sprites[map_tile] = tree
		elif map_tile.has_hut:
			_hut_sprite = Sprite2D.new()
			_add_sorted(_hut_sprite, LakeGeometry.grid_to_world(map_tile.x, map_tile.y), map_tile.x + map_tile.y, false)


func _apply_static_look(look: LakeLook) -> void:
	var ground := look.ground_look()
	for map_tile: MapTile in _land_tile_sprites:
		var frame := "grass_%s_%d" % [ground, mini(3, floori(map_tile.shade * 4.0))] if map_tile.terrain == "grass" else "%s_%s" % [map_tile.terrain, ground]
		terrain_sheet.set_frame(_land_tile_sprites[map_tile], frame)
	for map_tile: MapTile in _tree_sprites:
		var sprite: Sprite2D = _tree_sprites[map_tile]
		tree_sheet.set_frame(sprite, "%s_%s" % [map_tile.tree, look.tree_look(map_tile.shade)])
		# The sheet has trees at middle size; the web game scales them by 1 + shade * 0.35.
		sprite.scale *= (1.0 + map_tile.shade * 0.35) / 1.175
	if _hut_sprite != null:
		tree_sheet.set_frame(_hut_sprite, "hut_snow" if look.snow > 0.1 else "hut")
	RenderingServer.set_default_clear_color(SNOW_BACKGROUND if look.snow > 0.3 else BACKGROUND)


# --- Things that change: fence, swims, anglers, bivvies, cars, aerators ---------------------

## A short text summary of everything the dynamic objects depend on. When it changes, they're rebuilt.
func _describe_dynamic_state(sim: Simulation, look: LakeLook) -> String:
	var state := sim.state
	var parts: PackedStringArray = [str(look.is_night), str(look.is_snowy()), str(look.is_hat_season()), str(state.aerators.is_running), str(state.security)]
	for swim in state.swims:
		parts.append("s%d,%d,%d" % [swim.tile.x, swim.tile.y, swim.peg])
	for angler in state.anglers:
		parts.append("a%d,%d" % [angler.id, angler.peg])
	for position in state.aerators.positions:
		parts.append("p%d,%d" % [position.x, position.y])
	for condition in state.fence:
		parts.append(_fence_state(condition))
	return "|".join(parts)


func _rebuild_dynamic_objects(sim: Simulation, look: LakeLook) -> void:
	for node in dynamic_objects:
		node.queue_free()
	dynamic_objects.clear()
	_bite_lights.clear()
	bivvy_glow_positions.clear()
	_add_fence(sim)
	_add_aerators(sim)
	_add_security(sim, look)
	for angler in sim.state.anglers:
		_add_car(angler)
	for swim in sim.state.swims:
		_add_swim(sim, swim, look)
	bivvy_glows_changed.emit()


func _fence_state(condition: float) -> String:
	if condition < GameDefs.FENCE_GAP_BELOW:
		return "gap"
	if condition < 40.0:
		return "old"
	if condition < 80.0:
		return "worn"
	return "new"


## 4 sides x 28 pieces around the edge of the map, as fencePieces() in the web game.
func _add_fence(sim: Simulation) -> void:
	var size := LakeGeometry.MAP_SIZE
	for side in 4:
		for i in size:
			var start: Vector2
			var finish: Vector2
			match side:
				0:
					start = Vector2(i - 0.5, -0.5); finish = Vector2(i + 0.5, -0.5)
				1:
					start = Vector2(size - 0.5, i - 0.5); finish = Vector2(size - 0.5, i + 0.5)
				2:
					start = Vector2(size - 1 - i + 0.5, size - 0.5); finish = Vector2(size - 1 - i - 0.5, size - 0.5)
				_:
					start = Vector2(-0.5, size - 1 - i + 0.5); finish = Vector2(-0.5, size - 1 - i - 0.5)
			var section := side * 4 + mini(3, floori(i / 7.0))
			var state := _fence_state(sim.state.fence[section])
			var frame := ""
			if state == "gap":
				var in_gap := i % 7 > 1 and i % 7 < 6
				if not in_gap:
					frame = "fence_%d_broken" % side
				elif i % 2 == 1:
					frame = "fence_%d_gap_post" % side
			elif state == "new":
				frame = "fence_%d_new" % side
			else:
				frame = "fence_%d_%s_lean%d" % [side, state, i % 3]
			if frame == "":
				continue
			var middle := (start + finish) / 2.0
			var depth_key := (start.x + start.y + finish.x + finish.y) / 2.0 - (0.6 if side == 0 or side == 3 else -0.6)
			var piece := object_sheet.make_sprite(frame)
			_add_sorted(piece, LakeGeometry.grid_to_world_on_land(middle.x, middle.y), depth_key, true)


func _add_aerators(sim: Simulation) -> void:
	var running := sim.state.aerators.is_running
	for position in sim.state.aerators.positions:
		var aerator: Node2D
		if running:
			var frame_names: Array = []
			for k in 8:
				frame_names.append("aerator_on_%d" % k)
			aerator = object_sheet.make_animated_sprite(frame_names, 6.4)
		else:
			aerator = object_sheet.make_sprite("aerator_off")
		aerator.position = LakeGeometry.grid_to_world(position.x, position.y)
		aerator_layer.add_child(aerator)
		dynamic_objects.append(aerator)


func _add_security(sim: Simulation, look: LakeLook) -> void:
	var size := LakeGeometry.MAP_SIZE
	if sim.state.security.cctv:
		var camera := object_sheet.make_sprite("cctv")
		camera.position = LakeGeometry.grid_to_world_on_land(0, size - 6)
		_add_security_sprite(camera)
		if look.is_night:
			var light := effects_sheet.make_sprite("light_core")
			light.position = camera.position + Vector2(2, -36)
			light.scale *= 2.0
			light.modulate = Color("#ff3b30")
			_add_security_sprite(light)
	if sim.state.security.gate:
		var gate := object_sheet.make_sprite("gate")
		gate.position = LakeGeometry.grid_to_world_on_land(4.5, size - 4)
		_add_security_sprite(gate)


func _add_security_sprite(sprite: Sprite2D) -> void:
	security_layer.add_child(sprite)
	dynamic_objects.append(sprite)


## Each angler's vehicle, chosen from their id so they always bring the same one (carFor()).
func _add_car(angler: Angler) -> void:
	var hashed := (angler.id * 2654435761) & 0xFFFFFFFF
	var spot := CAR_PARKING_SPOTS[(maxi(angler.peg, 1) - 1) % CAR_PARKING_SPOTS.size()]
	var frame := "%s_%s_%s" % [CAR_KINDS[hashed % 4], CAR_COLOURS[(hashed >> 3) % 4], "front" if (hashed >> 6) % 2 == 1 else "back"]
	_add_sorted(car_sheet.make_sprite(frame), LakeGeometry.grid_to_world(spot.x, spot.y), spot.x + spot.y + 0.45, true)


func _add_swim(sim: Simulation, swim: Swim, look: LakeLook) -> void:
	var direction_index := LakeGeometry.nearest_direction_index(LakeGeometry.water_direction(sim, swim.tile))
	var direction := LakeGeometry.direction_vector(direction_index)
	var direction_name := LakeGeometry.DIRECTION_NAMES[direction_index]
	var angler := sim.angler_rules.angler_at_peg(swim.peg)
	var frame := "swim_%s%s" % [direction_name, "_snow" if look.is_snowy() else ""]
	var stays_overnight := angler != null and angler.ticket_type != "day"
	if angler != null:
		if stays_overnight and look.is_night:
			frame = "angler_carp_%s_in_bivvy" % direction_name
		else:
			frame = "angler_%s_%s_%s_%d" % [angler.style, direction_name, "winter" if look.is_hat_season() else "summer", _angler_look_index(angler.colour_hue)]
	var swim_position := LakeGeometry.grid_to_world(swim.tile.x, swim.tile.y)
	var swim_node := _add_sorted(swim_sheet.make_sprite(frame), swim_position, swim.tile.x + swim.tile.y + (direction.x + direction.y) * 0.32, true)
	swim_node.add_child(_make_peg_number(swim, direction, swim_position - swim_node.position))
	if angler != null and angler.style != "float":
		_add_bite_lights(angler, frame, swim_node, swim_position - swim_node.position)
	if stays_overnight:
		var bivvy_look := ("snow_" if look.is_snowy() else "") + ("night" if look.is_night else "day")
		if bivvy_look == "snow_day":
			bivvy_look = "snow"
		var bivvy_frame := "bivvy_%s_%s" % [direction_name, bivvy_look]
		var offset: Array = bivvy_sheet.frames[bivvy_frame].grid_offset
		_add_sorted(bivvy_sheet.make_sprite(bivvy_frame), swim_position, swim.tile.x + offset[0] + swim.tile.y + offset[1], true)
		if look.is_night:
			bivvy_glow_positions.append(LakeGeometry.grid_to_world_on_land(swim.tile.x + offset[0], swim.tile.y + offset[1]))


# --- Bite alarms --------------------------------------------------------------------------

## A small light on each rod's alarm, hidden until there's a bite.
func _add_bite_lights(angler: Angler, frame: String, swim_node: Node2D, swim_offset: Vector2) -> void:
	var lights: Array[Node2D] = []
	var spots := swim_sheet.frame_points(frame, "bite_alarm_lights")
	for rod in spots.size():
		var light := Node2D.new()
		light.position = swim_offset + spots[rod]
		light.visible = false
		var glow := effects_sheet.make_sprite("glow")
		glow.scale *= BITE_GLOW_RADIUS / GLOW_SPRITE_RADIUS
		glow.modulate = Color(BITE_LIGHT_COLOURS[rod], 0.85)
		light.add_child(glow)
		light.add_child(effects_sheet.make_sprite("light_core"))
		swim_node.add_child(light)
		lights.append(light)
	_bite_lights[angler.id] = lights


## Carp anglers' alarms sound on a bite. Float anglers just watch the float.
func _on_fish_caught(_record: CatchRecord, angler: Angler, _fish: Fish, _is_species_record: bool, _is_first_catch: bool) -> void:
	if angler.style != "float":
		_bites[angler.id] = {"started": Time.get_ticks_msec(), "rod": randi() % 2}


func _flash_bite_lights() -> void:
	for angler_id: int in _bites.keys():
		var bite: Dictionary = _bites[angler_id]
		var elapsed: int = Time.get_ticks_msec() - bite.started
		var is_over := elapsed >= BITE_MILLISECONDS
		var lights: Array = _bite_lights.get(angler_id, [])
		for rod in lights.size():
			(lights[rod] as Node2D).visible = not is_over and rod == bite.rod and elapsed / BITE_FLASH_MILLISECONDS % 2 == 0
		if is_over:
			_bites.erase(angler_id)


## The peg number on the swim's board. The board is part of the sprite; the number is a Label.
func _make_peg_number(swim: Swim, direction: Vector2, swim_offset: Vector2) -> Label:
	# Same spot as the web game: along the platform's back corner, 21px up.
	var platform_length := 0.4
	var platform_width := 0.3
	var across := Vector2(-direction.y, direction.x)
	var board_grid := direction * 0.32 + direction * (-platform_length * 0.95) + across * (-platform_width - 0.16)
	var board := LakeGeometry.grid_to_world_on_land(board_grid.x, board_grid.y) + Vector2(0, -21) + swim_offset
	var label := Label.new()
	label.text = str(swim.peg)
	label.add_theme_font_size_override("font_size", 9)
	label.add_theme_color_override("font_color", Color("#1f3a2a"))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size = Vector2(14, 11)
	label.position = board - label.size / 2.0
	return label


func _angler_look_index(hue: int) -> int:
	var best := 0
	var best_distance := 999
	for i in ANGLER_LOOK_HUES.size():
		var distance := absi(hue - ANGLER_LOOK_HUES[i])
		distance = mini(distance, 360 - distance)
		if distance < best_distance:
			best_distance = distance
			best = i
	return best


## Puts a sprite in the Y-sorted object layer. The sprite is drawn at its anchor, but
## sorted by depth_key (grid x + y), using a parent node placed at that depth.
func _add_sorted(sprite: Node2D, anchor_position: Vector2, depth_key: float, is_dynamic: bool) -> Node2D:
	var holder := Node2D.new()
	holder.position = Vector2(anchor_position.x, LakeGeometry.depth_key_to_y(depth_key))
	sprite.position = anchor_position - holder.position
	holder.add_child(sprite)
	object_layer.add_child(holder)
	if is_dynamic:
		dynamic_objects.append(holder)
	return holder
