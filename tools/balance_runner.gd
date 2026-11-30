class_name BalanceRunner
extends RefCounted
## Plays the game headlessly with a fixed policy. Used by balance_sim.gd and the
## parity test (which also wants a snapshot of the lake after every day).

const SEASON_SHORT_NAMES: Array[String] = ["Sp", "Su", "Au", "Wi"]


## Returns the season-by-season report as text, or (with daily_snapshots) one JSON
## line per day for the parity test. reload_daily saves and reloads the game after
## every day, to check that a save loses nothing.
static func run(policy: String, years: int, stock_seed: int, daily_snapshots: bool, reload_daily: bool = false) -> String:
	var sim := Simulation.new()
	sim.new_game(stock_seed)
	var state := sim.state
	# Build 6 swims at the first valid spots, scanning the map in order.
	for map_tile in sim.map_tiles:
		if state.swims.size() >= 6:
			break
		if sim.can_place_swim(map_tile.cell()).ok:
			sim.place_swim(map_tile.cell())
	var tends := policy in ["tend", "tendAer", "stock", "mixed"]
	if policy == "stock" or policy == "mixed":
		sim.fish_rules.net_the_lake()
		for pack in ["singles", "singles", "doubles", "doubles"]:
			sim.fish_rules.buy_pack(pack)
	if policy == "mixed":
		# Every other species too, to exercise shoals, predators and float anglers.
		state.money += 5000.0
		for pack in ["silvers100", "perch", "pike", "barbel"]:
			sim.fish_rules.buy_pack(pack)
	var lines: PackedStringArray = []
	var oxygen_deaths := 0
	var otter_kills := 0
	var poached := 0
	for day in years * GameDefs.DAYS_PER_YEAR:
		for hour in 24:
			var events := sim.advance(60.0)
			for event in events:
				match event.type:
					"oxygen_deaths": oxygen_deaths += event.count
					"otter_kill": otter_kills += 1
					"fish_poached": poached += event.taken.size()
					"raid_started":
						if tends:
							sim.threat_rules.chase_poacher()
			if tends or policy == "accept":
				for request in state.requests.duplicate():
					sim.angler_rules.accept_request(request.id)
		if tends:
			for section in GameDefs.FENCE_SECTIONS:
				if state.fence[section] < 40.0:
					sim.lake_rules.repair_fence(section)
			if policy == "tendAer" and state.aerators.count() < 1 and state.money > 600.0:
				sim.lake_rules.buy_aerator()
		if policy == "neglect" and day == 0:
			state.feed_level = 0
		if reload_daily:
			sim.load_state(SaveGame.from_text(SaveGame.to_text(state)).state)
			state = sim.state
		if daily_snapshots:
			lines.append(JSON.stringify(snapshot(sim), "", false, true))
		elif (day + 1) % 30 == 0:
			var today := sim.date()
			var biggest := 0.0
			for fish in state.fish:
				biggest = maxf(biggest, fish.weight_lb)
			lines.append("Y%d %s £%d rep %s fish %d known %d big %s o2dead %d" % [today.year, SEASON_SHORT_NAMES[(today.season_index + 3) % 4], JsCompat.round_to_int(state.money), JsCompat.to_fixed(JsCompat.round_to_places(state.reputation, 0), 0), state.fish.size(), sim.fish_rules.known_fish().size(), JsCompat.to_fixed(JsCompat.round_to_places(biggest, 1), 1), oxygen_deaths])
	if not daily_snapshots:
		lines.append("otter %d poached %d stats %s" % [otter_kills, poached, JSON.stringify(stats_summary(state))])
	return "\n".join(lines)


static func stats_summary(state: GameState) -> Dictionary:
	var summary := {}
	for year in state.year_stats:
		var stats: YearStats = state.year_stats[year]
		summary[str(year)] = {"catches": stats.catches, "sessions": stats.sessions, "blanks": stats.blanks, "income": stats.income, "noshows": stats.no_shows, "cancels": stats.cancellations, "missed": stats.missed_requests, "bySp": stats.catches_by_species}
	return summary


## The numbers the parity test compares, day by day.
static func snapshot(sim: Simulation) -> Dictionary:
	var state := sim.state
	var fish_list := []
	for fish in state.fish:
		fish_list.append([fish.id, fish.species, fish.weight_lb, fish.health, fish.wariness, fish.name])
	var shoal_list := []
	for shoal in state.shoals:
		shoal_list.append([shoal.id, shoal.species, shoal.count, shoal.weight_lb])
	var fence_total := 0.0
	for condition in state.fence:
		fence_total += condition
	return {
		"day": state.day, "money": state.money, "rep": state.reputation,
		"fish": fish_list, "shoals": shoal_list,
		"anglers": state.anglers.size(), "bookings": state.bookings.size(), "requests": state.requests.size(),
		"inbox": state.inbox.size(), "reviews": state.reviews.size(),
		"oxygen": state.water.oxygen, "algae": state.water.algae, "fence": fence_total,
		"record": state.records.biggest.weight_lb if state.records.biggest != null else 0.0,
		"otter": state.otter.stage, "nextAngler": state.next_angler_id,
	}
