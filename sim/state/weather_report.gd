class_name WeatherReport
extends RefCounted
## The weather right now. Made fresh by LakeRules.weather() whenever it's needed.

var heatwave_boost := 0.0             ## Extra °C during a summer heatwave.
var type: String                      ## Sunny, Cloudy, Showers, Rain, Windy, Fog
var label: String                     ## What the player sees, e.g. "Frosty, cloudy".
var air_temp: int
var water_temp: int
var wetness := 0.0                    ## 0 dry to 1 pouring.
var is_snowing := false
var wind := 0.0
var frost := 0.0
var fog := 0.0
