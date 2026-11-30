class_name LakeLight
extends CanvasLayer
## Daylight over the map: night, the warm light of dawn and dusk, grey weather and fog, as
## tinted sheets over the whole screen, then the bivvies' glow on top so it shines through.
## A CanvasLayer is drawn over the map and, having a lower layer number, under the HUD.

const BIVVY_GLOW_COLOUR := Color("#ffbe5a")

@onready var gloom: ColorRect = %Gloom
@onready var fog: TextureRect = %Fog
@onready var warm: ColorRect = %Warm
@onready var night: ColorRect = %Night
@onready var glow_layer: CanvasLayer = %GlowLayer
@onready var glows: Node2D = %Glows

## Set in main.tscn.
@export var lake_view: LakeView

var _effects_sheet := SpriteSheet.load_sheet("effects")
var _glow_material := CanvasItemMaterial.new()


func _ready() -> void:
	_glow_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	lake_view.bivvy_glows_changed.connect(_place_glows)
	_place_glows()


func _process(_delta: float) -> void:
	var hour := Game.simulation.state.minute_of_day / 60.0
	var weather := Game.simulation.lake_rules.weather()
	gloom.color.a = gloom_strength(weather)
	fog.modulate.a = weather.fog
	warm.color.a = warm_strength(hour)
	night.color.a = night_strength(hour)
	glows.modulate = Color(BIVVY_GLOW_COLOUR, night_strength(hour) * 0.9)


func _place_glows() -> void:
	for glow in glows.get_children():
		glow.queue_free()
	for glow_position in lake_view.bivvy_glow_positions:
		var glow := _effects_sheet.make_sprite("glow")
		glow.position = glow_position
		glow.material = _glow_material
		glows.add_child(glow)


# --- light() in the web game ---------------------------------------------------------------

static func night_strength(hour: float) -> float:
	if hour < 5.0 or hour > 21.0:
		return 0.5
	if hour < 7.0:
		return 0.5 * (7.0 - hour) / 2.0
	if hour > 19.0:
		return 0.5 * (hour - 19.0) / 2.0
	return 0.0


## Peaks at 6:30 and 19:30.
static func warm_strength(hour: float) -> float:
	return 0.16 * maxf(0.0, 1.0 - absf(hour - 6.5) / 1.3) + 0.16 * maxf(0.0, 1.0 - absf(hour - 19.5) / 1.3)


static func gloom_strength(weather: WeatherReport) -> float:
	match weather.type:
		"Cloudy":
			return 0.08
		"Rain":
			return 0.16
		"Showers":
			return 0.12 if weather.wetness > 0.0 else 0.03
		"Fog":
			return 0.05
	return 0.0
