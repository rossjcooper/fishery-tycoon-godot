class_name Simulation
extends RefCounted
## The game rules, with no drawing, sound or nodes. Ported from the web game's Sim.
##
## Simulation owns the GameState and the map, runs time forward with advance(),
## and handles the things every area needs (dates, money, messages). The rules for
## each area live in their own class under sim/rules/, reached through:
##   fish_rules    growth, shoals, predators, spawning, stocking, netting, selling
##   angler_rules  demand, prices, requests, bookings, bites, catches, reviews
##   lake_rules    weather, oxygen, fence, aerators, security, closing the lake
##   threat_rules  otters and poachers
##
## advance() returns a list of events (Dictionaries with a "type"), such as
## {"type": "catch", ...}. The game turns those into toasts, sounds and pop-ups.
##
## One Simulation lives for the whole session (the Game autoload owns it); a new
## game just swaps in a new GameState.

const SIZE := GameDefs.MAP_SIZE

var state: GameState
var map_tiles: Array[MapTile] = []
var fish_rules: FishRules
var angler_rules: AnglerRules
var lake_rules: LakeRules
var threat_rules: ThreatRules
var _queued_events: Array[Dictionary] = []   ## From the debug menu; delivered by the next advance().


func _init() -> void:
	fish_rules = FishRules.new(self)
	angler_rules = AnglerRules.new(self)
	lake_rules = LakeRules.new(self)
	threat_rules = ThreatRules.new(self)


# --- Starting a game -----------------------------------------------------------------

## A brand new lake. stock_seed picks the starting fish; leave it out for a random one.
func new_game(stock_seed: int = -1) -> void:
	state = GameState.new()
	state.stock_seed = stock_seed if stock_seed >= 0 else randi() % 2147483648
	fish_rules.add_starting_stock()
	state.fence = starting_fence(state.map_seed)
	generate_map()
	lake_rules.place_starting_aerators(1)


## Carries on from a saved game (see SaveGame).
func load_state(saved_state: GameState) -> void:
	state = saved_state
	_queued_events.clear()
	generate_map()
	for swim in state.swims:
		var swim_tile := tile(swim.tile.x, swim.tile.y)
		if swim_tile != null:
			swim_tile.tree = ""


## How worn each fence section is when a lake is new.
static func starting_fence(map_seed: int) -> Array[float]:
	var random := SeededRandom.new(map_seed + 77)
	var fence: Array[float] = []
	for i in GameDefs.FENCE_SECTIONS:
		fence.append(float(JsCompat.round_to_int(40.0 + random.next_float() * 55.0)))
	return fence


func generate_map() -> void:
	map_tiles = MapGenerator.generate(state.map_seed)


# --- Time --------------------------------------------------------------------------

## Runs the game forward by a number of game minutes. Every hour on the hour runs
## the hourly rules; every midnight runs the daily rules first. Returns the events.
func advance(minutes: float) -> Array[Dictionary]:
	var events: Array[Dictionary] = _queued_events.duplicate()
	_queued_events.clear()
	var weather := lake_rules.weather()
	if weather.is_snowing:
		state.snow_cover = minf(1.0, state.snow_cover + minutes / 420.0 * weather.wetness)
	elif state.snow_cover > 0.0:
		state.snow_cover = maxf(0.0, state.snow_cover - minutes / 1440.0 * (maxf(0.0, weather.air_temp) * 0.5 + (1.2 if weather.wetness > 0.0 else 0.08)))
	var minutes_left := minutes
	while minutes_left > 1e-9:
		var next_hour_mark := (floorf(state.minute_of_day / 60.0 + 1e-9) + 1.0) * 60.0
		var step := minf(minutes_left, next_hour_mark - state.minute_of_day)
		state.minute_of_day += step
		minutes_left -= step
		if state.minute_of_day >= next_hour_mark - 1e-9:
			state.minute_of_day = next_hour_mark
			if state.minute_of_day >= 1440.0:
				state.minute_of_day -= 1440.0
				var season_before := date().season_index
				state.day += 1
				_run_day(events)
				events.append({"type": "day"})
				if date().season_index != season_before:
					events.append({"type": "season"})
			_run_hour(events)
	return events


## Absolute hour: day * 24 + hour of day.
func now_hour() -> int:
	return state.day * 24 + floori(state.minute_of_day / 60.0 + 1e-9)


func hour_of_day() -> int:
	return JsCompat.round_to_int(state.minute_of_day / 60.0) % 24


## The calendar for a day (today if left out).
func date(for_day: int = -2147483648) -> GameDate:
	var day_number := state.day if for_day == -2147483648 else for_day
	var result := GameDate.new()
	result.day_of_year = posmod(day_number, GameDefs.DAYS_PER_YEAR)
	result.season_index = result.day_of_year / GameDefs.DAYS_PER_SEASON
	result.year = 1 + floori(float(day_number) / GameDefs.DAYS_PER_YEAR)
	result.weekday_index = posmod(day_number, 7)
	result.weekday_name = GameDefs.WEEKDAY_NAMES[result.weekday_index]
	result.is_weekend = result.weekday_index >= 5
	result.season_name = GameDefs.SEASON_NAMES[result.season_index]
	result.day_of_season = result.day_of_year % GameDefs.DAYS_PER_SEASON + 1
	result.calendar_day = floori(59.0 + result.day_of_year * GameDefs.YEAR_SCALE) % 365
	return result


func _run_day(events: Array[Dictionary]) -> void:
	var conditions_today := conditions()
	var random := SeededRandom.new(state.map_seed + state.day * 31 + 7)
	var today := date()
	pay(-fish_rules.feed_cost(), "feed")
	if state.has_receptionist:
		pay(-GameDefs.RECEPTIONIST_DAILY_WAGE, "staff")
	if state.has_receptionist and state.money <= 0.0:
		state.has_receptionist = false
		send_message("Your receptionist has quit because the fishery couldn't pay their wages. Booking requests need answering yourself again.", "staff")
		events.append({"type": "receptionist_quit"})
	lake_rules.daily_upkeep(events)

	state.days_unfed = state.days_unfed + 1 if state.feed_level == 0 else 0
	var is_starving := state.days_unfed >= GameDefs.DAYS_UNTIL_STARVING
	if state.days_unfed == GameDefs.DAYS_UNTIL_STARVING - 10:
		send_message("Your fish haven't been fed for %d days. If they go %d days without food they'll start to die." % [state.days_unfed, GameDefs.DAYS_UNTIL_STARVING], "hunger")
	if state.days_unfed == GameDefs.DAYS_UNTIL_STARVING - 3:
		send_message("Urgent: 3 days until your fish start starving. Set a feeding programme in Stock.", "hunger")
		events.append({"type": "hungry", "days_left": 3})
	if state.days_unfed == GameDefs.DAYS_UNTIL_STARVING:
		send_message("Your fish are starving. They are losing weight and some will die until you feed them again.", "hunger")
		events.append({"type": "starving"})

	fish_rules.daily_update(conditions_today, random, today, is_starving, events)


func _run_hour(events: Array[Dictionary]) -> void:
	var hour := hour_of_day()
	var now := state.day * 24 + hour
	var weather := lake_rules.weather()
	var today := date()
	angler_rules.send_home_finished_anglers(now, today, events)
	var random := SeededRandom.new(state.map_seed + now * 7919)
	if state.netting_closure != null and now >= state.netting_closure.until_hour:
		state.netting_closure = null
		events.append({"type": "reopened"})
	angler_rules.hourly_bookings(hour, now, weather, random, events)
	lake_rules.update_oxygen(hour, weather, events)
	if state.raid != null and now >= state.raid.until_hour:
		threat_rules.end_raid(events, random)
	if hour == 1:
		threat_rules.check_for_poachers(events, random)
	if hour == 2:
		threat_rules.otter_night(events, random)
	angler_rules.hourly_bites(hour, now, weather, events)


## Today's growing conditions: water temperature, biomass and crowding.
func conditions() -> LakeConditions:
	var result := LakeConditions.new()
	result.water_temp = lake_rules.weather().water_temp
	result.temp_growth_factor = GameDefs.temperature_growth_factor(result.water_temp)
	var biomass := 0.0
	for fish in state.fish:
		biomass += fish.weight_lb
	var shoal_biomass := 0.0
	for shoal in state.shoals:
		shoal_biomass += shoal.count * shoal.weight_lb
	result.biomass_lb = biomass + shoal_biomass
	result.lb_per_acre = result.biomass_lb / GameDefs.LAKE_ACRES
	var capacity := GameDefs.LAKE_CARRYING_LB_PER_ACRE * (1.0 + 0.3 * state.feed_level)
	result.stocking_ratio = result.lb_per_acre / capacity
	result.density_factor = maxf(0.15, minf(1.15, 1.3 - result.lb_per_acre / capacity))
	return result


# --- Money, messages and stats ----------------------------------------------------------

## Every change to money goes through here, so the ledger can show where it went.
## Positive amounts are income. category is a key of GameDefs.LEDGER_CATEGORIES.
func pay(amount: float, category: String) -> void:
	var season_number := floori(float(state.day) / GameDefs.DAYS_PER_SEASON)
	if not state.ledger.has(season_number):
		state.ledger[season_number] = {}
	var season_ledger: Dictionary = state.ledger[season_number]
	season_ledger[category] = season_ledger.get(category, 0.0) + amount
	state.money += amount
	var seasons: Array = state.ledger.keys()
	seasons.sort()
	while seasons.size() > 12:
		state.ledger.erase(seasons.pop_front())


func send_message(text: String, kind: String = "info") -> void:
	var message := InboxMessage.new()
	message.id = state.next_message_id
	state.next_message_id += 1
	message.text = text
	message.kind = kind
	message.day = state.day
	message.minute = state.minute_of_day
	state.inbox.push_front(message)
	if state.inbox.size() > 40:
		state.inbox.pop_back()


## A message that also goes in the lake's incident history.
func log_incident(text: String, kind: String) -> void:
	send_message(text, kind)
	var incident := Incident.new()
	incident.text = text
	incident.kind = kind
	incident.day = state.day
	state.incidents.push_front(incident)
	if state.incidents.size() > 30:
		state.incidents.pop_back()


func current_year_stats() -> YearStats:
	var year := date().year
	if not state.year_stats.has(year):
		state.year_stats[year] = YearStats.new()
	return state.year_stats[year]


func change_reputation(amount: float) -> void:
	state.reputation = clampf(state.reputation + amount, 0.0, 100.0)


# --- Map and swims ---------------------------------------------------------------------

func tile(x: int, y: int) -> MapTile:
	return MapGenerator.tile_at(map_tiles, x, y)


func swim_at(cell: Vector2i) -> Swim:
	for swim in state.swims:
		if swim.tile == cell:
			return swim
	return null


func swim_for_peg(peg: int) -> Swim:
	for swim in state.swims:
		if swim.peg == peg:
			return swim
	return null


## Whether a swim can go here, and why not. Returns {"ok": bool, "why": String}.
func can_place_swim(cell: Vector2i) -> Dictionary:
	var target := tile(cell.x, cell.y)
	if target == null or not target.is_bank:
		return {"ok": false, "why": "Swims go on the open bank, right by the water"}
	if swim_at(cell) != null:
		return {"ok": false, "why": "There is already a swim here"}
	for swim in state.swims:
		if maxi(absi(swim.tile.x - cell.x), absi(swim.tile.y - cell.y)) < 2:
			return {"ok": false, "why": "Too close to another swim"}
	if state.money < GameDefs.SWIM_COST:
		return {"ok": false, "why": "Not enough money"}
	return {"ok": true}


## Builds a swim with the lowest free peg number. The caller plays Sound.build().
func place_swim(cell: Vector2i) -> Dictionary:
	var check := can_place_swim(cell)
	if not check.ok:
		return check
	var peg := 1
	while swim_for_peg(peg) != null:
		peg += 1
	state.swims.append(Swim.new(cell, peg))
	pay(-GameDefs.SWIM_COST, "building")
	return {"ok": true, "peg": peg}


## Removes a swim for half its cost back. The caller plays Sound.demolish().
func remove_swim(cell: Vector2i) -> Dictionary:
	var swim := swim_at(cell)
	if swim == null:
		return {"ok": false, "why": "Tap a swim to remove it"}
	if angler_rules.angler_at_peg(swim.peg) != null:
		return {"ok": false, "why": "Someone is fishing there. Wait until they leave"}
	for booking in state.bookings:
		if booking.peg == swim.peg:
			return {"ok": false, "why": "This swim has bookings. Remove it once they have been fished"}
	state.swims.erase(swim)
	pay(GameDefs.SWIM_COST / 2.0, "building")
	return {"ok": true, "swim": swim}


## Average depth of the water within two tiles of a spot.
func fishing_depth(cell: Vector2i) -> float:
	var total := 0.0
	var water_tiles := 0
	for offset_y in range(-2, 3):
		for offset_x in range(-2, 3):
			var nearby := tile(cell.x + offset_x, cell.y + offset_y)
			if nearby != null and nearby.terrain == "water":
				total += nearby.depth
				water_tiles += 1
	return total / water_tiles if water_tiles > 0 else 0.0


## {"water_tiles": int, "max_depth": float}
func water_totals() -> Dictionary:
	var water_tiles := 0
	var deepest := 0.0
	for map_tile in map_tiles:
		if map_tile.terrain == "water":
			water_tiles += 1
			deepest = maxf(deepest, map_tile.depth)
	return {"water_tiles": water_tiles, "max_depth": deepest}


func lake_name() -> String:
	return state.lake_name if state.lake_name != "" else "Willow Pond"


func rename_lake(raw_name: String) -> Dictionary:
	var cleaned := _collapse_spaces(raw_name).left(28)
	if cleaned == "":
		return {"ok": false, "why": "Type a name first"}
	state.lake_name = cleaned
	return {"ok": true, "name": cleaned}


# --- Open and closed -----------------------------------------------------------------

## Closed for netting at an absolute hour (now if left out).
func is_closed_for_netting(at_hour: int = -1) -> bool:
	var hour := now_hour() if at_hour < 0 else at_hour
	var closure := state.netting_closure
	return closure != null and hour >= closure.from_hour and hour < closure.until_hour


func is_open() -> bool:
	return not is_closed_for_netting() and state.closed_by_owner_since < 0


# --- Debug menu -----------------------------------------------------------------------

## Forces an event from the debug menu; its toast and sound play on the next advance().
func debug_event(kind: String) -> void:
	threat_rules.debug_event(kind, _queued_events)


## Jumps the calendar. season_index 0-3, day_of_season 1-30, hour 0-23.
func set_date(year: int, season_index: int, day_of_season: int, hour: int) -> void:
	state.day = maxi(0, (year - 1) * GameDefs.DAYS_PER_YEAR + season_index * GameDefs.DAYS_PER_SEASON + (day_of_season - 1))
	state.minute_of_day = hour * 60.0
	state.bookings.assign(state.bookings.filter(func(booking: Booking) -> bool: return booking.day >= state.day))
	state.requests.assign(state.requests.filter(func(request: Booking) -> bool: return request.day >= state.day))
	state.raid = null


static func _collapse_spaces(text: String) -> String:
	var regex := RegEx.create_from_string("\\s+")
	return regex.sub(text, " ", true).strip_edges()
