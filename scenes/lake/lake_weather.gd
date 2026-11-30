class_name LakeWeather
extends CanvasLayer
## Rain, snow and falling leaves, drawn over the map but under the night and the HUD. They're
## in screen space, so they don't move with the camera. weatherFx() in the web game.
## Rain also makes rings on the water.

enum Kind { RAIN, SNOW, LEAF }

const MOST: Dictionary = {Kind.RAIN: 170, Kind.SNOW: 130, Kind.LEAF: 26}
const LEAF_COLOURS: Array[Color] = [Color("#c8692a"), Color("#e0a83a"), Color("#a8461e"), Color("#d6b84a")]
const RAIN_COLOUR := Color(0.843, 0.902, 0.98, 0.7)
const SNOW_COLOUR := Color(1, 1, 1, 0.9)
const SIDE_MARGIN := 120.0
const RAIN_SPRITE_LENGTH := 18.0
const DROP_SPRITE_RADIUS := 2.0


## One raindrop, snowflake or leaf.
class Particle:
	var kind: Kind
	var sprite: Sprite2D
	var position := Vector2.ZERO
	var phase := randf() * TAU
	var quickness := 0.6 + randf() * 0.6


## Set in main.tscn.
@export var lake_view: LakeView

var particles: Array[Particle] = []
var _water_tiles: Array[MapTile] = []
var _effects_sheet := SpriteSheet.load_sheet("effects")


func _ready() -> void:
	Game.game_started.connect(_find_water)
	_find_water()


func _process(delta: float) -> void:
	var weather := Game.simulation.lake_rules.weather()
	move_particles(minf(0.1, delta), weather, wanted_counts(weather, Game.simulation.date().calendar_day))


## How many of each there should be.
static func wanted_counts(weather: WeatherReport, calendar_day: int) -> Dictionary:
	return {
		Kind.RAIN: 0 if weather.is_snowing else roundi(weather.wetness * MOST[Kind.RAIN]),
		Kind.SNOW: roundi(weather.wetness * MOST[Kind.SNOW]) if weather.is_snowing else 0,
		Kind.LEAF: roundi(leaf_fall(calendar_day) * (0.3 + weather.wind) * MOST[Kind.LEAF]),
	}


## 0 to 1, from late September to early December.
static func leaf_fall(calendar_day: int) -> float:
	if calendar_day < 262 or calendar_day >= 340:
		return 0.0
	return minf(1.0, minf((calendar_day - 262) / 20.0, (340 - calendar_day) / 15.0))


func move_particles(delta: float, weather: WeatherReport, wanted: Dictionary) -> void:
	var screen := lake_view.get_viewport_rect().size
	var counts := {Kind.RAIN: 0, Kind.SNOW: 0, Kind.LEAF: 0}
	for particle in particles:
		counts[particle.kind] += 1
	for kind: Kind in wanted:
		for extra in wanted[kind] - counts[kind]:
			_add_particle(kind, screen)
			counts[kind] += 1
	for particle: Particle in particles.duplicate():
		_move(particle, delta, weather.wind)
		var kind := particle.kind
		var has_left := particle.position.y > screen.y + 10.0 or particle.position.x < -SIDE_MARGIN or particle.position.x > screen.x + SIDE_MARGIN
		if counts[kind] > wanted[kind] and (has_left or randf() < delta * 1.5):
			# Easing off: some go now and the rest when they reach the edge.
			counts[kind] -= 1
			particle.sprite.queue_free()
			particles.erase(particle)
			continue
		if has_left:
			particle.position = Vector2(_random_x(screen), -20.0 if kind == Kind.RAIN else -10.0)
		_show(particle, weather.wind)
	if not weather.is_snowing:
		_ring_the_water(delta, weather.wetness)


func _find_water() -> void:
	_water_tiles.assign(Game.simulation.map_tiles.filter(func(map_tile: MapTile) -> bool: return map_tile.terrain == "water"))


func _add_particle(kind: Kind, screen: Vector2) -> void:
	var particle := Particle.new()
	particle.kind = kind
	# Rain starts all over the screen; snow and leaves drift in from above it.
	particle.position = Vector2(_random_x(screen), randf() * screen.y if kind == Kind.RAIN else -10.0 - randf() * screen.y * 0.6)
	match kind:
		Kind.RAIN:
			particle.sprite = _effects_sheet.make_sprite("rain")
			particle.sprite.modulate = RAIN_COLOUR
		Kind.SNOW:
			particle.sprite = _effects_sheet.make_sprite("drop")
			particle.sprite.scale *= (1.4 + particle.quickness * 1.4) / DROP_SPRITE_RADIUS
			particle.sprite.modulate = SNOW_COLOUR
		Kind.LEAF:
			particle.sprite = _effects_sheet.make_sprite("leaf")
			particle.sprite.modulate = LEAF_COLOURS.pick_random()
	add_child(particle.sprite)
	particles.append(particle)


func _random_x(screen: Vector2) -> float:
	return randf() * (screen.x + 200.0) - 100.0


func _move(particle: Particle, delta: float, wind: float) -> void:
	match particle.kind:
		Kind.RAIN:
			particle.position += Vector2(-wind * 260.0, 900.0 * particle.quickness) * delta
		Kind.SNOW:
			particle.position.y += 45.0 * particle.quickness * delta
			particle.position.x += (sin(particle.position.y * 0.03 + particle.phase) * 20.0 - wind * 50.0) * delta
		Kind.LEAF:
			particle.position.y += 40.0 * particle.quickness * delta
			particle.position.x += (30.0 + wind * 140.0 + sin(particle.position.y * 0.04 + particle.phase) * 40.0) * delta
			particle.phase += delta * 3.0


func _show(particle: Particle, wind: float) -> void:
	particle.sprite.position = particle.position
	if particle.kind == Kind.RAIN:
		# A streak up from the drop, leaning into the wind.
		var streak := Vector2(wind * 8.0, -RAIN_SPRITE_LENGTH * particle.quickness)
		particle.sprite.position += streak / 2.0
		particle.sprite.rotation = streak.angle() + PI / 2.0
		particle.sprite.scale.y = 0.5 * streak.length() / RAIN_SPRITE_LENGTH
	elif particle.kind == Kind.LEAF:
		particle.sprite.rotation = particle.phase


func _ring_the_water(delta: float, wetness: float) -> void:
	if wetness <= 0.0 or randf() >= wetness * delta * 40.0:
		return
	for ring in 1 + int(randf() * wetness * 3.0):
		var map_tile: MapTile = _water_tiles.pick_random()
		lake_view.ripples.add_ripple(Vector2(map_tile.x + randf() - 0.5, map_tile.y + randf() - 0.5))
