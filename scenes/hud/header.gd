class_name HudHeader
extends PanelContainer
## The strip along the top: lake name, Open/Closed pill, weather, money, speed and clock.
## It only reads the sim and reports taps through its signals; main.gd decides what opens.

signal rename_requested
signal lake_screen_requested

const OK_COLOUR := Color("#8be07a")
const PAUSED_COLOUR := Color("#ff7b39")
const IN_DEBT_COLOUR := Color("#ff6b5b")
const NARROW_SCREEN_WIDTH := 600.0      ## Below this the lake name is a little smaller.
const SMALLEST_NAME_WIDTH := 60.0

const SPEED_ICONS: Dictionary = {
	0: preload("res://assets/ui/icons/pause.svg"),
	1: preload("res://assets/ui/icons/play.svg"),
	10: preload("res://assets/ui/icons/fast_forward.svg"),
	50: preload("res://assets/ui/icons/fast_forward_50.svg"),
}
const WEATHER_ICONS: Dictionary = {
	"sunny": preload("res://assets/ui/weather/sunny.svg"),
	"clear_night": preload("res://assets/ui/weather/clear_night.svg"),
	"heatwave": preload("res://assets/ui/weather/heatwave.svg"),
	"cloudy": preload("res://assets/ui/weather/cloudy.svg"),
	"fog": preload("res://assets/ui/weather/fog.svg"),
	"windy": preload("res://assets/ui/weather/windy.svg"),
	"sunny_spells": preload("res://assets/ui/weather/sunny_spells.svg"),
	"sunny_spells_night": preload("res://assets/ui/weather/sunny_spells_night.svg"),
	"showers": preload("res://assets/ui/weather/showers.svg"),
	"showers_night": preload("res://assets/ui/weather/showers_night.svg"),
	"rain": preload("res://assets/ui/weather/rain.svg"),
	"snow": preload("res://assets/ui/weather/snow.svg"),
}

# %Name finds a node marked "Access as Unique Name" anywhere in this scene.
@onready var lake_name_button: Button = %LakeNameButton
@onready var open_pill: Button = %OpenPill
@onready var weather_row: HBoxContainer = %WeatherRow
@onready var weather_icon: TextureRect = %WeatherIcon
@onready var frost_icon: TextureRect = %FrostIcon
@onready var lying_snow_icon: TextureRect = %LyingSnowIcon
@onready var air_temperature_label: Label = %AirTemperature
@onready var water_temperature_label: Label = %WaterTemperature
@onready var money_label: Label = %Money
@onready var speed_icon: TextureRect = %SpeedIcon
@onready var clock_label: Label = %Clock
@onready var date_label: Label = %Date


func _ready() -> void:
	lake_name_button.pressed.connect(rename_requested.emit)
	open_pill.pressed.connect(lake_screen_requested.emit)
	Game.speed_changed.connect(_refresh_speed_icon.unbind(1))
	Game.menu_pause_changed.connect(_refresh_speed_icon.unbind(1))
	_refresh_speed_icon()


## Read every frame rather than on Game.time_advanced, because money and the lake's name
## and status can change while the game is paused. Labels ignore text that hasn't changed.
func _process(_delta: float) -> void:
	refresh()


func refresh() -> void:
	var simulation := Game.simulation
	var state := simulation.state
	clock_label.text = clock_text(state.minute_of_day)
	date_label.text = date_text(simulation.date())
	money_label.text = TextFormat.money(state.money)
	money_label.modulate = IN_DEBT_COLOUR if state.money <= 0.0 else OK_COLOUR
	_refresh_open_pill()
	_refresh_weather()
	_refresh_lake_name()


func _refresh_speed_icon() -> void:
	speed_icon.texture = SPEED_ICONS[Game.speed if Game.is_running() else 0]
	speed_icon.modulate = OK_COLOUR if Game.is_running() else PAUSED_COLOUR


func _refresh_open_pill() -> void:
	var is_open := Game.simulation.is_open()
	open_pill.text = "OPEN" if is_open else "CLOSED"
	open_pill.theme_type_variation = &"OpenPill" if is_open else &"ClosedPill"
	if is_open:
		open_pill.tooltip_text = "Open to anglers"
	else:
		open_pill.tooltip_text = "Closed for netting" if Game.simulation.is_closed_for_netting() else "Closed by you"


func _refresh_weather() -> void:
	var state := Game.simulation.state
	var weather := Game.simulation.lake_rules.weather()
	var is_snow_lying := state.snow_cover > 0.3
	weather_icon.texture = WEATHER_ICONS[weather_icon_name(weather, state.minute_of_day)]
	frost_icon.visible = weather.frost > 0.15 and not weather.is_snowing
	lying_snow_icon.visible = is_snow_lying
	air_temperature_label.text = "%d°" % weather.air_temp
	water_temperature_label.text = "Water %d°" % weather.water_temp
	weather_row.tooltip_text = "%s%s. Air %d°, water %d°" % [weather.label, ", snow lying" if is_snow_lying else "", weather.air_temp, weather.water_temp]


## A long name is cut short with "…" so it never pushes the money off the screen.
func _refresh_lake_name() -> void:
	var lake_name := Game.simulation.lake_name()
	var screen_width := get_viewport_rect().size.x
	var font_size := 19 if screen_width <= NARROW_SCREEN_WIDTH else 22
	lake_name_button.text = lake_name
	lake_name_button.add_theme_font_size_override("font_size", font_size)
	var font := lake_name_button.get_theme_font("font")
	var text_width := font.get_string_size(lake_name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var pencil_width := lake_name_button.icon.get_width() + lake_name_button.get_theme_constant("h_separation")
	var gaps := 28.0 + 3 * 8.0   # the header's side margins and the gaps along the row
	var room := screen_width - gaps - money_label.get_combined_minimum_size().x - open_pill.get_combined_minimum_size().x
	lake_name_button.custom_minimum_size.x = clampf(ceilf(text_width) + pencil_width + 2.0, SMALLEST_NAME_WIDTH, maxf(room, SMALLEST_NAME_WIDTH))


# --- Wording and icons (static, so they can be tested without the screen) ------------------

## 24-hour clock in ten-minute steps, so it can be read at 50x.
static func clock_text(minute_of_day: float) -> String:
	var minutes := floori(minute_of_day)
	return "%02d:%02d" % [minutes / 60, minutes % 60 / 10 * 10]


static func date_text(date: GameDate) -> String:
	return "%s · %s · day %d · Year %d" % [date.weekday_name, date.season_name, date.day_of_season, date.year]


## wxIcon() in the web game. Night is 9pm to 6am.
static func weather_icon_name(weather: WeatherReport, minute_of_day: float) -> String:
	var is_night := minute_of_day < 360.0 or minute_of_day >= 1260.0
	if weather.is_snowing:
		return "snow"
	match weather.type:
		"Rain":
			return "rain"
		"Showers":
			return ("showers" if weather.wetness > 0.0 else "sunny_spells") + ("_night" if is_night else "")
		"Cloudy":
			return "cloudy"
		"Fog":
			return "fog"
		"Windy":
			return "windy"
	if is_night:
		return "clear_night"
	return "heatwave" if weather.label == "Heatwave" else "sunny"
