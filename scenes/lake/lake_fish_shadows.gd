class_name LakeFishShadows
extends Node2D
## The fish you can see in the water: a share of the bigger fish (up to 14), and a few from
## the shoals (up to 12) in proportion to their numbers. Every species is included.
##
## Shadows are kept by name ("fish 12", "shoal 3 #0"), so when the stock changes only the
## fish that came or went change and the rest swim on.

const SHADOW_SCENE := preload("res://scenes/lake/fish_shadow.tscn")
const MOST_FISH := 14
const MOST_FROM_SHOALS := 12
const SMALLEST_SHOAL_FISH_LB := 0.15      ## Tiny fry are left out.
const ROAMING_TILES := 6
const DEEP_FEET := 6.0
const LOW_OXYGEN := 4.0
const GASPS_PER_SECOND := 1.3

## Rings where fish gasp at the surface. LakeView draws it above the bank.
var gasp_layer := Node2D.new()

var _shadows: Dictionary = {}             ## name -> FishShadow
var _gasps: Dictionary = {}               ## name -> Sprite2D
var _water_tiles: Array[MapTile] = []
var _deep_tiles: Array[MapTile] = []
var _stock_key := ""
var _gasp_time := 0.0
var _effects_sheet := SpriteSheet.load_sheet("effects")


func _ready() -> void:
	gasp_layer.name = "Gasps"


## Called when a lake is loaded or a new game starts.
func start_lake() -> void:
	for shadow: FishShadow in _shadows.values():
		shadow.queue_free()
	for gasp: Sprite2D in _gasps.values():
		gasp.queue_free()
	_shadows.clear()
	_gasps.clear()
	_water_tiles.assign(Game.simulation.map_tiles.filter(func(map_tile: MapTile) -> bool: return map_tile.terrain == "water"))
	_deep_tiles.assign(_water_tiles.filter(func(map_tile: MapTile) -> bool: return map_tile.depth > DEEP_FEET))
	_stock_key = ""


func _process(delta: float) -> void:
	var stock_key := _describe_stock()
	if stock_key != _stock_key:
		_stock_key = stock_key
		_match_stock()
	if Game.is_running():
		_swim(minf(0.1, delta))
	_gasp_time += delta
	_show_gasps()


## A random visible fish, for a leap. Null if there are none.
func random_shadow() -> FishShadow:
	return null if _shadows.is_empty() else _shadows.values().pick_random()


# --- Which fish to show ----------------------------------------------------------------------

func _describe_stock() -> String:
	var state := Game.simulation.state
	var shoal_fish := 0
	for shoal in state.shoals:
		shoal_fish += shoal.count
	return "%d|%d|%d|%d" % [state.day, state.fish.size(), state.shoals.size(), shoal_fish]


## Adds and removes shadows to match the stock, and grows the rest.
func _match_stock() -> void:
	var wanted := _choose_fish()
	for shadow_name: String in _shadows.keys():
		if not wanted.has(shadow_name):
			(_shadows[shadow_name] as FishShadow).queue_free()
			_shadows.erase(shadow_name)
			(_gasps[shadow_name] as Sprite2D).queue_free()
			_gasps.erase(shadow_name)
	for shadow_name: String in wanted:
		if not _shadows.has(shadow_name):
			_add_shadow(shadow_name, wanted[shadow_name])
		(_shadows[shadow_name] as FishShadow).set_weight(wanted[shadow_name].weight_lb)


## name -> {"species", "weight_lb", "slowest"}, as initShadows() in the web game.
func _choose_fish() -> Dictionary:
	var state := Game.simulation.state
	var wanted := {}
	# Shuffled, but always the same way for the same fish, so the same ones stay in view.
	var fish_list: Array = state.fish.duplicate()
	fish_list.sort_custom(func(first: Fish, second: Fish) -> bool: return hash(first.id) < hash(second.id))
	for fish: Fish in fish_list.slice(0, mini(MOST_FISH, ceili(fish_list.size() * 0.6))):
		wanted["fish %d" % fish.id] = {"species": fish.species, "weight_lb": fish.weight_lb, "slowest": 0.25 if fish.species == "pike" else 0.35}
	var shoals: Array = state.shoals.filter(func(shoal: FishShoal) -> bool: return shoal.weight_lb >= SMALLEST_SHOAL_FISH_LB and shoal.count > 0)
	var total := 0
	for shoal: FishShoal in shoals:
		total += shoal.count
	shoals.sort_custom(func(first: FishShoal, second: FishShoal) -> bool: return first.weight_lb > second.weight_lb)
	var room := MOST_FROM_SHOALS
	for shoal: FishShoal in shoals:
		var share := shoal.count if shoal.species in ["pike", "barbel"] else maxi(1, roundi(float(shoal.count) / total * 10.0))
		share = mini(room, share)
		room -= share
		for index in share:
			wanted["shoal %d #%d" % [shoal.id, index]] = {"species": shoal.species, "weight_lb": shoal.weight_lb, "slowest": 0.25 if shoal.species == "pike" else 0.45}
	return wanted


func _add_shadow(shadow_name: String, details: Dictionary) -> void:
	var start: MapTile = _water_tiles.pick_random()
	var shadow: FishShadow = SHADOW_SCENE.instantiate()
	shadow.species = details.species
	shadow.grid_position = Vector2(start.x, start.y)
	shadow.target = shadow.grid_position
	shadow.cruising_speed = details.slowest + randf() * 0.4
	shadow.heading = randf() * TAU
	shadow.tail_phase = randf() * TAU
	add_child(shadow)
	_shadows[shadow_name] = shadow
	var gasp := _effects_sheet.make_sprite("ripple_0")
	gasp.visible = false
	gasp_layer.add_child(gasp)
	_gasps[shadow_name] = gasp
	shadow.set_weight(details.weight_lb)
	shadow.show_in_water(start.depth)


# --- Swimming ----------------------------------------------------------------------------------

func _swim(delta: float) -> void:
	var temperature_factor := GameDefs.temperature_growth_factor(Game.simulation.lake_rules.weather().water_temp)
	for shadow: FishShadow in _shadows.values():
		if shadow.has_arrived():
			shadow.target = _pick_target(shadow.grid_position, temperature_factor)
			shadow.speed = 0.0
		shadow.swim(delta, temperature_factor)
		var under := Game.simulation.tile(roundi(shadow.grid_position.x), roundi(shadow.grid_position.y))
		shadow.show_in_water(under.depth if under != null and under.terrain == "water" else 3.0)


## Somewhere near by; only in deep water when it's cold.
func _pick_target(from: Vector2, temperature_factor: float) -> Vector2:
	var choices := _deep_tiles if temperature_factor < 0.05 and not _deep_tiles.is_empty() else _water_tiles
	var near_by := choices.filter(func(map_tile: MapTile) -> bool: return absf(map_tile.x - from.x) + absf(map_tile.y - from.y) < ROAMING_TILES)
	var chosen: MapTile = near_by.pick_random() if not near_by.is_empty() else _water_tiles[0]
	return Vector2(chosen.x + (randf() - 0.5) * 0.6, chosen.y + (randf() - 0.5) * 0.6)


# --- Gasping -----------------------------------------------------------------------------------

## When oxygen is low, rings at the surface by each fish's mouth.
func _show_gasps() -> void:
	var is_gasping := Game.simulation.state.water.oxygen < LOW_OXYGEN
	for shadow_name: String in _gasps:
		var gasp: Sprite2D = _gasps[shadow_name]
		gasp.visible = is_gasping
		if not is_gasping:
			continue
		var shadow: FishShadow = _shadows[shadow_name]
		var phase := fmod(_gasp_time * GASPS_PER_SECOND + absf(hash(shadow_name) % 100) / 100.0, 1.0)
		gasp.position = LakeGeometry.grid_to_world(shadow.grid_position.x, shadow.grid_position.y) + Vector2(cos(shadow.heading) * 6.0, 2.0)
		# The ring grows from 2 to 8 game pixels; the ripple frames run from 2 to 11.
		_effects_sheet.set_frame(gasp, "ripple_%d" % roundi(phase * 6.0 / 9.0 * 8.0))
		gasp.modulate.a = 0.7 * (1.0 - phase)
