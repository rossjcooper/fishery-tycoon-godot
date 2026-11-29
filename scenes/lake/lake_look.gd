class_name LakeLook
extends RefCounted
## How the lake should look right now: season, snow, frost and time of day.
## Ported from makeEnv() in the web game, then turned into sprite frame choices.

var calendar_day: int          ## 0-364
var snow: float                ## 0-1 lying snow
var frost: float
var dry: float                 ## late summer and winter grass
var fresh: float               ## bright spring grass
var leaf_litter: float         ## autumn leaves on the grass
var hour: float
var is_night: bool             ## for bivvies and anglers (9pm to 6am)


static func from_simulation(sim: Simulation) -> LakeLook:
	var look := LakeLook.new()
	var weather := sim.lake_rules.weather()
	var day := sim.date().calendar_day
	look.calendar_day = day
	look.snow = sim.state.snow_cover
	look.frost = weather.frost * (1.0 - look.snow)
	if day >= 330 or day < 60:
		look.dry = 0.32
	elif day >= 250:
		look.dry = 0.16 * minf(1.0, (day - 250) / 60.0)
	look.fresh = 1.0 - absf(day - 105) / 30.0 if day >= 75 and day < 130 else 0.0
	if day >= 280 and day < 350:
		look.leaf_litter = minf(1.0, (day - 280) / 25.0) * ((350 - day) / 15.0 if day > 335 else 1.0)
	look.hour = sim.state.minute_of_day / 60.0
	look.is_night = look.hour < 6.0 or look.hour >= 21.0
	return look


## Which of the terrain sheet's looks to use for grass, gravel and paths.
func ground_look() -> String:
	if snow >= 0.4:
		return "snow"
	if frost >= 0.3:
		return "frost"
	if leaf_litter > 0.5:
		return "autumn_leaves"
	if fresh > 0.5:
		return "fresh"
	if dry >= 0.2:
		return "dry"
	return "normal"


## Which of the trees sheet's season looks to use. Each tree runs a little behind or
## ahead of the others (by up to 14 days, from its tile's shade), like leafState() in the web game.
func tree_look(tree_shade: float = 0.0) -> String:
	var leaf_day := calendar_day - tree_shade * 14.0
	if leaf_day < 75.0 or leaf_day >= 348.0:
		return "winter_snow" if snow > 0.25 else "winter"
	if leaf_day < 110.0:
		return "spring_buds"
	if leaf_day < 160.0:
		return "spring"
	if leaf_day < 265.0:
		return "summer"
	if leaf_day < 305.0:
		return "early_autumn"
	if leaf_day < 330.0:
		return "autumn"
	return "late_autumn"


func is_snowy() -> bool:
	return snow > 0.25


## Anglers wear a bobble hat from late autumn to early spring.
func is_hat_season() -> bool:
	return calendar_day >= 300 or calendar_day < 75
