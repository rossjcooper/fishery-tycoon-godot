class_name LakeRules
extends RefCounted
## The lake itself: weather, heatwaves, oxygen, algae, the fence, aerators,
## security kit, and the player closing and reopening the lake.

## The Simulation this belongs to. Held as a weak reference so the two don't keep
## each other alive forever (RefCounted objects are freed when nothing points at them).
var sim: Simulation:
	get:
		return _simulation_ref.get_ref()
var _simulation_ref: WeakRef


func _init(owner: Simulation) -> void:
	_simulation_ref = weakref(owner)


# --- Weather ---------------------------------------------------------------------------

## Extra °C on a summer heatwave day. Summer is split into 6-day blocks and about a
## third of them are heatwaves, peaking in the middle.
func heatwave_boost(day: int) -> float:
	if sim.date(day).season_index != 1:
		return 0.0
	var block := floori(day / 6.0)
	var random := SeededRandom.new(sim.state.map_seed + block * 131)
	if random.next_float() > 0.32:
		return 0.0
	var peak := 4.0 + random.next_float() * 3.5
	var position_in_block := (day % 6) / 5.0
	return peak * sin(PI * minf(1.0, position_in_block * 1.15))


## The weather right now. The day's weather comes from a seed, so asking twice in
## the same day gives the same answer; the hour changes air temperature and showers.
func weather() -> WeatherReport:
	var state := sim.state
	var today := sim.date()
	var random := SeededRandom.new(state.map_seed + state.day * 977)
	var hour := state.minute_of_day / 60.0
	var heat := heatwave_boost(state.day)
	var water := 12.0 - 8.0 * cos(2.0 * PI * (today.calendar_day - 45) / 365.0) + (random.next_float() - 0.5) + heat
	var air := water + 1.5 + (random.next_float() - 0.5) * (10.0 if today.season_name == "Winter" else 6.0) + 4.0 * sin(2.0 * PI * (hour - 9.0) / 24.0) + heat * 0.6
	var odds: Array = GameDefs.WEATHER_ODDS[today.season_name]
	var roll := random.next_float()
	var type: String = odds[-1][0]
	for option in odds:
		if roll < option[1]:
			type = option[0]
			break
		roll -= option[1]
	if heat > 2.0:
		type = "Sunny" if roll < 0.85 else "Cloudy"
	var shower_phase := random.next_float() * 6.28
	var wetness := 0.0
	if type == "Rain":
		wetness = 0.8
	elif type == "Showers":
		wetness = minf(1.0, maxf(0.0, sin(hour * 1.1 + shower_phase) - 0.35) * 1.6)
	var wind := 0.12
	if heat > 2.0:
		wind = 0.04
	elif type == "Windy":
		wind = 0.9
	elif type == "Rain":
		wind = 0.5
	elif type == "Showers":
		wind = 0.35
	var is_snowing := wetness > 0.0 and air <= 1.0
	var frost := minf(1.0, (1.5 - air) / 3.0) if wetness == 0.0 and air < 1.5 else 0.0
	var fog := maxf(0.0, minf(1.0, (12.0 - hour) / 4.0)) * 0.55 if type == "Fog" else 0.0
	var label := type
	if is_snowing:
		label = "Snow"
	elif type == "Showers" and wetness == 0.0:
		label = "Sunny spells"
	elif type == "Fog" and fog == 0.0:
		label = "Overcast"
	if frost > 0.15 and not is_snowing and fog == 0.0:
		label = "Frosty, " + label.to_lower()
	if heat > 2.0 and type == "Sunny":
		label = "Heatwave"
	var report := WeatherReport.new()
	report.heatwave_boost = heat
	report.type = type
	report.label = label
	report.air_temp = JsCompat.round_to_int(air)
	report.water_temp = JsCompat.round_to_int(water)
	report.wetness = wetness
	report.is_snowing = is_snowing
	report.wind = wind
	report.frost = frost
	report.fog = fog
	return report


# --- Daily upkeep -----------------------------------------------------------------------

## Algae, fence wear, falling trees and the bailiff's wages, once a day.
func daily_upkeep(events: Array[Dictionary]) -> void:
	var state := sim.state
	var today_weather := weather()
	var water := state.water
	var random := SeededRandom.new(state.map_seed + state.day * 389)
	var sunshine := 1.6 if today_weather.type == "Sunny" else (0.7 if today_weather.type == "Cloudy" else 0.5)
	var algae_change := 0.035 * sunshine * (1.4 if state.feed_level == 2 else 1.0) if today_weather.water_temp > 17 else -0.04
	water.algae = maxf(0.08, minf(1.0, water.algae + algae_change - (0.02 if today_weather.wetness > 0.0 else 0.0)))
	water.daily_low = water.oxygen
	for i in GameDefs.FENCE_SECTIONS:
		var before := state.fence[i]
		var wear := 0.25 + random.next_float() * 0.5
		var storm_damage := random.next_float() * 2.0 if today_weather.wind > 0.4 and today_weather.wetness > 0.0 else 0.0
		state.fence[i] = maxf(0.0, state.fence[i] - wear - storm_damage)
		if before >= GameDefs.FENCE_GAP_BELOW and state.fence[i] < GameDefs.FENCE_GAP_BELOW:
			sim.log_incident("The fence at %s has worn through and there's now a gap. Otters can get in." % fence_section_name(i), "fence")
			events.append({"type": "fence_gap", "section": i})
	if random.next_float() < 0.012:
		var section := random.next_index(GameDefs.FENCE_SECTIONS)
		state.fence[section] = maxf(0.0, state.fence[section] - 45.0)
		sim.log_incident("A tree came down on the fence at %s." % fence_section_name(section), "fence")
		events.append({"type": "tree_fell", "section": section})
	if state.security.bailiff:
		sim.pay(-GameDefs.BAILIFF_DAILY_WAGE, "staff")


# --- Oxygen -----------------------------------------------------------------------------

## Oxygen the fish use each hour at 20°C (mg/L): breathing scales with lb per acre,
## and leftover pellets rot on the bottom.
func oxygen_use(conditions: LakeConditions = null) -> float:
	var lake := conditions if conditions != null else sim.conditions()
	return lake.lb_per_acre / 400.0 * 0.35 + sim.state.feed_level * 0.025


## Hourly dissolved oxygen: algae make it in daylight, everything uses it, wind and
## aerators mix it back in. Below 4 mg/L fish stop feeding; below 2.5 they die.
func update_oxygen(hour: int, current_weather: WeatherReport, events: Array[Dictionary]) -> void:
	var state := sim.state
	var water := state.water
	var water_temp := float(current_weather.water_temp)
	var saturation := GameDefs.saturated_oxygen(water_temp)
	var algae := water.algae
	var conditions := sim.conditions()
	var temperature_effect := pow(1.07, water_temp - 20.0)
	var auto_should_run := water.oxygen < 6.0 or ((hour < 8 or hour >= 20) and water_temp > 18.0)
	var aerator_count := state.aerators.count()
	state.aerators.is_running = aerator_count > 0 and (state.aerators.mode == "on" or (state.aerators.mode == "auto" and auto_should_run))
	if state.aerators.is_running:
		sim.pay(-GameDefs.AERATOR_RUNNING_COST_PER_HOUR * aerator_count, "power")
	var light := 0.0
	if hour >= 7 and hour <= 19:
		var cloud_cover := 1.0 if current_weather.type == "Sunny" else (0.45 if current_weather.type == "Cloudy" or current_weather.type == "Fog" else 0.3)
		light = sin(PI * (hour - 6) / 14.0) * cloud_cover
	var mixing := 0.06 + current_weather.wind * 0.25 + (0.12 * aerator_count if state.aerators.is_running else 0.0)
	water.oxygen = maxf(0.3, minf(saturation * 1.5, water.oxygen + algae * 1.1 * light - ((0.12 + algae * 0.55) * temperature_effect + oxygen_use(conditions) * temperature_effect) + (saturation - water.oxygen) * mixing))
	water.daily_low = minf(water.daily_low, water.oxygen)
	water.oxygen_history.append(JsCompat.round_to_places(water.oxygen, 2))
	if water.oxygen_history.size() > 48:
		water.oxygen_history.pop_front()
	if water.oxygen < 5.0 and water.alert_level < 1 and water_temp > 16.0:
		water.alert_level = 1
		sim.log_incident("Oxygen is falling overnight (%s mg/L). Hot, still weather and algae use it up. Aerators will help." % JsCompat.to_fixed(water.oxygen, 1), "oxygen")
		events.append({"type": "oxygen_alert", "level": 1})
	if water.oxygen < 4.0 and water.alert_level < 2:
		water.alert_level = 2
		sim.log_incident("Oxygen is low (%s mg/L). The fish are gasping at the surface and have stopped feeding." % JsCompat.to_fixed(water.oxygen, 1), "oxygen")
		events.append({"type": "oxygen_alert", "level": 2})
	if water.oxygen < 2.5:
		var random := SeededRandom.new(state.map_seed + state.day * 24 + hour)
		var died: Array[Fish] = []
		var survivors: Array[Fish] = []
		for fish in state.fish:
			if random.next_float() < (2.5 - water.oxygen) * 0.02 * (0.5 + fish.weight_lb / 30.0):
				died.append(fish)
			else:
				survivors.append(fish)
		state.fish = survivors
		for shoal in state.shoals:
			var deaths := 0
			for i in shoal.count:
				if random.next_float() < (2.5 - water.oxygen) * 0.02 * (0.5 + shoal.weight_lb / 30.0):
					deaths += 1
			shoal.count -= deaths
		state.shoals.assign(state.shoals.filter(func(shoal: FishShoal) -> bool: return shoal.count > 0))
		if not died.is_empty():
			for fish in died:
				water.died_overnight.append({"name": TextFormat.fish_name(fish), "weight_lb": fish.weight_lb})
			events.append({"type": "oxygen_deaths", "count": died.size()})
	if hour == 9:
		if not water.died_overnight.is_empty():
			var biggest: Dictionary = water.died_overnight[0]
			for loss in water.died_overnight:
				if loss.weight_lb > biggest.weight_lb:
					biggest = loss
			sim.log_incident("%d fish died overnight from lack of oxygen, including %s (%s)." % [water.died_overnight.size(), biggest.name, TextFormat.weight(biggest.weight_lb)], "oxygen")
			state.reputation = maxf(0.0, state.reputation - minf(8.0, water.died_overnight.size() * 0.8))
			water.died_overnight.clear()
		if water.oxygen > 6.0:
			water.alert_level = 0


# --- Aerators ---------------------------------------------------------------------------

## Puts aerators at the deepest spots, at least 4 tiles apart (new games and old saves).
func place_starting_aerators(how_many: int) -> void:
	var water_tiles := _water_tiles_deepest_first()
	var positions := sim.state.aerators.positions
	for water_tile in water_tiles:
		if positions.size() >= how_many:
			break
		var far_enough := true
		for spot in positions:
			if JsCompat.hypot(spot.x - water_tile.x, spot.y - water_tile.y) < 4.0:
				far_enough = false
		if far_enough:
			positions.append(water_tile.cell())


func aerator_at(cell: Vector2i) -> bool:
	return sim.state.aerators.positions.has(cell)


func can_place_aerator(cell: Vector2i) -> Dictionary:
	var target := sim.tile(cell.x, cell.y)
	if target == null or target.terrain != "water":
		return {"ok": false, "why": "Aerators have to go in the water"}
	if aerator_at(cell):
		return {"ok": false, "why": "There is already an aerator here"}
	for spot in sim.state.aerators.positions:
		if JsCompat.hypot(spot.x - cell.x, spot.y - cell.y) < 2.0:
			return {"ok": false, "why": "Too close to another aerator"}
	if sim.state.money < GameDefs.AERATOR_COST:
		return {"ok": false, "why": "Not enough money"}
	return {"ok": true}


## Builds an aerator. The caller plays Sound.build().
func place_aerator(cell: Vector2i) -> Dictionary:
	var check := can_place_aerator(cell)
	if not check.ok:
		return check
	sim.state.aerators.positions.append(cell)
	sim.pay(-GameDefs.AERATOR_COST, "equipment")
	return {"ok": true}


## Removes an aerator for half its cost back. The caller plays Sound.demolish().
func remove_aerator(cell: Vector2i) -> Dictionary:
	if not aerator_at(cell):
		return {"ok": false, "why": "Tap a swim or an aerator to remove it"}
	sim.state.aerators.positions.erase(cell)
	sim.pay(GameDefs.AERATOR_COST / 2.0, "equipment")
	return {"ok": true}


## Buys an aerator for the deepest free spot (the Lake screen's quick buy).
func buy_aerator() -> Dictionary:
	for water_tile in _water_tiles_deepest_first():
		if can_place_aerator(water_tile.cell()).ok:
			return place_aerator(water_tile.cell())
	return {"ok": false, "why": "Not enough money" if sim.state.money < GameDefs.AERATOR_COST else "No room left for another aerator"}


func _water_tiles_deepest_first() -> Array[MapTile]:
	var water_tiles: Array[MapTile] = []
	water_tiles.assign(sim.map_tiles.filter(func(map_tile: MapTile) -> bool: return map_tile.terrain == "water"))
	JsCompat.stable_sort(water_tiles, func(first: MapTile, second: MapTile) -> float: return second.depth - first.depth)
	return water_tiles


# --- Security and the fence ---------------------------------------------------------------

## item is "gate" or "cctv" (the bailiff is hired, not bought).
func buy_security(item: String) -> Dictionary:
	var state := sim.state
	if state.security[item]:
		return {"ok": false, "why": "Already fitted"}
	var cost: int = GameDefs.SECURITY_ITEMS[item].cost
	if state.money < cost:
		return {"ok": false, "why": "Not enough money"}
	sim.pay(-cost, "equipment")
	state.security[item] = true
	return {"ok": true}


func fence_section_name(section: int) -> String:
	return "%s %d" % [GameDefs.FENCE_SIDES[section >> 2], (section & 3) + 1]


func fence_has_gap() -> bool:
	for condition in sim.state.fence:
		if condition < GameDefs.FENCE_GAP_BELOW:
			return true
	return false


func repair_cost(section: int) -> int:
	return ceili((100.0 - sim.state.fence[section]) * 1.2)


func repair_fence(section: int) -> Dictionary:
	var state := sim.state
	var cost := repair_cost(section)
	if cost <= 0:
		return {"ok": false, "why": "Already in good shape"}
	if state.money < cost:
		return {"ok": false, "why": "Not enough money"}
	var had_gap := fence_has_gap()
	sim.pay(-cost, "repairs")
	state.fence[section] = 100.0
	if had_gap and not fence_has_gap() and state.otter.stage != "none":
		sim.log_incident("The fence has no gaps now, so the otter can no longer get in. It should give up after a few quiet nights.", "otter")
	return {"ok": true, "cost": cost}


## The otter can only be in the lake while there's a gap in the fence.
func is_otter_in() -> bool:
	return sim.state.otter.stage == "visiting" and fence_has_gap()


# --- Closing the lake ----------------------------------------------------------------------

## Who closing now would affect: anglers on the bank, their refund, and bookings in the next 10 days.
func closing_plan() -> Dictionary:
	var state := sim.state
	var refund := 0
	for angler in state.anglers:
		refund += angler.fee
	return {
		"anglers": state.anglers.duplicate(),
		"refund": refund,
		"bookings": state.bookings.filter(func(booking: Booking) -> bool: return booking.day <= state.day + 10),
	}


## The player closes the lake until they reopen it. Anglers are sent home with a refund.
func close_lake() -> Dictionary:
	var state := sim.state
	if state.closed_by_owner_since >= 0:
		return {"ok": false, "why": "The lake is already closed"}
	var plan := closing_plan()
	for angler: Angler in plan.anglers:
		sim.pay(-angler.fee, "tickets")
		state.reputation = maxf(0.0, state.reputation - 1.0)
	state.anglers.clear()
	state.closed_by_owner_since = sim.now_hour()
	var sent_home: int = plan.anglers.size()
	var text := "You closed the lake."
	if sent_home > 0:
		text += " %d angler%s sent home and refunded %s." % [sent_home, "s were" if sent_home > 1 else " was", TextFormat.money(plan.refund)]
	text += " Bookings that fall while it's closed will be cancelled."
	sim.send_message(text, "staff")
	return {"ok": true, "sent_home": sent_home}


func reopen_lake() -> Dictionary:
	if sim.state.closed_by_owner_since < 0:
		return {"ok": false}
	sim.state.closed_by_owner_since = -1
	sim.send_message("You reopened the lake. Anglers can book and turn up again.", "staff")
	return {"ok": true}
