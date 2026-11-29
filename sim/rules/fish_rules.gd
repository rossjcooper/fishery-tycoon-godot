class_name FishRules
extends RefCounted
## Fish and shoals: the starting stock, daily growth, predators, spawning, deaths,
## what the player has seen, naming, stocking from the fish farm, netting and selling.

## The Simulation this belongs to. Held as a weak reference so the two don't keep
## each other alive forever (RefCounted objects are freed when nothing points at them).
var sim: Simulation:
	get:
		return _simulation_ref.get_ref()
var _simulation_ref: WeakRef


func _init(owner: Simulation) -> void:
	_simulation_ref = weakref(owner)


# --- Creating fish ---------------------------------------------------------------------

## A new lake comes with 7 to 10 carp the player hasn't seen. At most one is
## big enough to get a name.
func add_starting_stock() -> void:
	var state := sim.state
	var random := SeededRandom.new(state.stock_seed + 5)
	state.fish.clear()
	state.next_fish_id = 1
	state.feed_level = 1
	state.spawn_year = 0
	state.last_netted_day = -1
	state.netting_closure = null
	var how_many := 7 + random.next_index(4)
	var biggest := GameDefs.STARTING_STOCK_NAMED_LB + random.next_float() * 5.0 if random.next_float() < 0.6 else 16.0 + random.next_float() * 5.5
	var sizes: Array[float] = [biggest, 13.0 + random.next_float() * 6.0, 11.0 + random.next_float() * 7.0, 8.0 + random.next_float() * 6.0,
		7.0 + random.next_float() * 6.0, 6.0 + random.next_float() * 5.0, 4.0 + random.next_float() * 5.0, 3.0 + random.next_float() * 4.0,
		2.0 + random.next_float() * 3.0, 2.0 + random.next_float() * 3.0]
	for i in how_many:
		var weight := sizes[i]
		var potential := maxf(weight * 1.12, 20.0 + random.next_float() * 12.0)
		make_fish(random, weight, potential, "Came with the lake")


## Adds one individual fish to the lake. age_years < 0 means "work it out from the weight".
func make_fish(random: SeededRandom, weight_lb: float, potential_lb: float, source: String, age_years: float = -1.0, species: String = "carp") -> Fish:
	var state := sim.state
	var info: Dictionary = GameDefs.SPECIES[species]
	var fish := Fish.new()
	fish.id = state.next_fish_id
	state.next_fish_id += 1
	fish.species = species
	fish.sex = "F" if random.next_float() < 0.5 else "M"
	if age_years >= 0.0:
		fish.age_years = age_years
	elif species == "carp":
		fish.age_years = maxf(1.0, 1.5 + weight_lb / 2.4 + (random.next_float() - 0.5) * 3.0)
	else:
		fish.age_years = maxf(1.0, weight_lb / info.adult_lb)
	fish.weight_lb = weight_lb
	fish.potential_lb = potential_lb
	fish.stocked_day = state.day
	fish.source = source
	fish.weight_history = [[state.day, JsCompat.round_to_places(weight_lb, 2)]]
	if species == "carp":
		fish.variety = GameDefs.CARP_VARIETY_ODDS[random.next_index(GameDefs.CARP_VARIETY_ODDS.size())]
	state.fish.append(fish)
	return fish


## Adds a shoal of small fish. seen_by_player is true for fish from the farm.
func add_shoal(species: String, count: int, weight_lb: float, random: SeededRandom, seen_by_player: bool) -> FishShoal:
	var state := sim.state
	var info: Dictionary = GameDefs.SPECIES[species]
	var shoal := FishShoal.new()
	shoal.id = state.next_shoal_id
	state.next_shoal_id += 1
	shoal.species = species
	shoal.count = count
	shoal.weight_lb = weight_lb
	shoal.source = "Fish farm" if seen_by_player else "Born in the lake"
	shoal.potential_lb = info.potential_lb[0] + random.next_float() * (info.potential_lb[1] - info.potential_lb[0])
	shoal.age_years = 0.0 if weight_lb < 0.1 else maxf(1.0, weight_lb / info.adult_lb)
	if seen_by_player:
		shoal.sighting = {"day": state.day, "count": count, "weight_lb": JsCompat.round_to_places(weight_lb, 2)}
	state.shoals.append(shoal)
	merge_shoals()
	return shoal


## Shoals of the same species within 35% of each other's weight become one shoal
## (with weighted averages), so stocking twice gives one group.
func merge_shoals() -> void:
	var state := sim.state
	var sorted_shoals: Array[FishShoal] = state.shoals.duplicate()
	JsCompat.stable_sort(sorted_shoals, func(first: FishShoal, second: FishShoal) -> float:
		if first.species != second.species:
			return -1.0 if first.species < second.species else 1.0
		return first.weight_lb - second.weight_lb)
	var merged: Array[FishShoal] = []
	for shoal in sorted_shoals:
		var match_found: FishShoal = null
		for kept in merged:
			if kept.species == shoal.species and absf(kept.weight_lb - shoal.weight_lb) <= 0.35 * maxf(kept.weight_lb, shoal.weight_lb):
				match_found = kept
				break
		if match_found == null:
			merged.append(shoal)
			continue
		var kept := match_found
		var total_count := kept.count + shoal.count
		var weighted := func(kept_value: float, other_value: float) -> float:
			return (kept_value * kept.count + other_value * shoal.count) / total_count
		if kept.is_seen() or shoal.is_seen():
			var kept_seen: Dictionary = kept.sighting if kept.is_seen() else {"count": 0, "weight_lb": shoal.weight_lb, "day": shoal.sighting.day}
			var other_seen: Dictionary = shoal.sighting if shoal.is_seen() else {"count": 0, "weight_lb": kept.weight_lb, "day": kept.sighting.day}
			var seen_count: int = kept_seen.count + other_seen.count
			var seen_weight: float = (kept_seen.weight_lb * kept_seen.count + other_seen.weight_lb * other_seen.count) / seen_count if seen_count > 0 else kept.weight_lb
			kept.sighting = {"day": maxi(kept_seen.day, other_seen.day), "count": seen_count, "weight_lb": JsCompat.round_to_places(seen_weight, 2)}
		kept.weight_lb = weighted.call(kept.weight_lb, shoal.weight_lb)
		kept.potential_lb = weighted.call(kept.potential_lb, shoal.potential_lb)
		kept.age_years = weighted.call(kept.age_years, shoal.age_years)
		kept.has_prey = kept.has_prey or shoal.has_prey
		kept.count = total_count
	state.shoals = merged


## Shoal fish that have grown past their species' track weight become individuals.
func promote_grown_shoals(random: SeededRandom) -> void:
	var state := sim.state
	for shoal in state.shoals:
		var info: Dictionary = GameDefs.SPECIES[shoal.species]
		if shoal.weight_lb < info.track_lb:
			continue
		var source := shoal.source if shoal.source != "" else "Born in the lake"
		for i in shoal.count:
			var weight := shoal.weight_lb * (0.85 + random.next_float() * 0.3)
			var potential := shoal.potential_lb * (0.9 + random.next_float() * 0.2)
			var fish := make_fish(random, weight, potential, source, shoal.age_years, shoal.species)
			if shoal.is_seen():
				record_sighting(fish, shoal.sighting.weight_lb * (weight / shoal.weight_lb), "net")
		shoal.count = 0
	_remove_empty_shoals()


func _remove_empty_shoals() -> void:
	sim.state.shoals.assign(sim.state.shoals.filter(func(shoal: FishShoal) -> bool: return shoal.count > 0))


# --- What the player knows --------------------------------------------------------------

## The player sees a fish at a weight (caught, netted or stocked).
## Returns true if this gave the fish a name.
func record_sighting(fish: Fish, weight_lb: float, method: String) -> bool:
	var state := sim.state
	fish.sighting_day = state.day
	fish.sighting_lb = JsCompat.round_to_places(weight_lb, 2)
	fish.sighting_method = method
	fish.sighting_health = fish.health
	if not fish.sightings.is_empty() and fish.sightings[-1][0] == state.day:
		fish.sightings[-1][1] = fish.sighting_lb
	else:
		fish.sightings.append([state.day, fish.sighting_lb])
	if fish.sightings.size() > 40:
		fish.sightings.pop_front()
	return give_name_if_big_enough(fish, weight_lb)


func known_fish() -> Array[Fish]:
	var known: Array[Fish] = []
	known.assign(sim.state.fish.filter(func(fish: Fish) -> bool: return fish.is_seen()))
	return known


## A fish seen at its species' naming weight gets an unused name from the list.
func give_name_if_big_enough(fish: Fish, seen_weight_lb: float) -> bool:
	if fish.name != "" or seen_weight_lb < GameDefs.SPECIES[fish.species].name_at_lb:
		return false
	var used_names := {}
	for other in sim.state.fish:
		used_names[other.name] = true
	var free_names: Array[String] = []
	for candidate in GameDefs.FISH_NAMES:
		if not used_names.has(candidate):
			free_names.append(candidate)
	if not free_names.is_empty():
		fish.name = free_names[(fish.id * 7) % free_names.size()]
	else:
		var kind: String = GameDefs.CARP_VARIETIES[fish.variety].name if fish.species == "carp" else GameDefs.SPECIES[fish.species].name
		fish.name = "Big %s %d" % [kind, fish.id]
	return true


func rename_fish(fish_id: int, raw_name: String) -> Dictionary:
	var fish := find_fish(fish_id)
	if fish == null:
		return {"ok": false, "why": "That fish is gone"}
	if not fish.is_seen():
		return {"ok": false, "why": "You haven't seen that fish yet"}
	var info: Dictionary = GameDefs.SPECIES[fish.species]
	if fish.name == "" and fish.sighting_lb < info.name_at_lb:
		return {"ok": false, "why": "%s can be named once they reach %s" % [info.name, TextFormat.weight(info.name_at_lb)]}
	var cleaned := Simulation._collapse_spaces(raw_name).left(24)
	if cleaned == "":
		return {"ok": false, "why": "Type a name first"}
	for other in sim.state.fish:
		if other != fish and other.name != "" and other.name.to_lower() == cleaned.to_lower():
			return {"ok": false, "why": "Another fish already has that name"}
	fish.name = cleaned
	fish.has_custom_name = true
	return {"ok": true, "name": cleaned}


func find_fish(fish_id: int) -> Fish:
	for fish in sim.state.fish:
		if fish.id == fish_id:
			return fish
	return null


func find_shoal(shoal_id: int) -> FishShoal:
	for shoal in sim.state.shoals:
		if shoal.id == shoal_id:
			return shoal
	return null


# --- The daily update ------------------------------------------------------------------

## Growth, ageing, predators, shoals, deaths and summer spawning, once a day.
func daily_update(conditions: LakeConditions, random: SeededRandom, today: GameDate, is_starving: bool, events: Array[Dictionary]) -> void:
	var state := sim.state
	var feed: Dictionary = GameDefs.FEED_LEVELS[state.feed_level]
	for fish in state.fish:
		fish.age_years += 1.0 / GameDefs.DAYS_PER_YEAR
		if is_starving:
			fish.weight_lb *= 1.0 - 0.004
			fish.health = maxf(0.0, fish.health - 0.02)
		var info: Dictionary = GameDefs.SPECIES[fish.species]
		var food: float
		if info.get("is_predator", false):
			food = 1.1 if fish.has_prey else 0.3
		elif fish.species == "carp":
			food = feed.growth
		else:
			food = 0.7 + 0.3 * feed.growth
		if conditions.temp_growth_factor > 0.0 and state.water.daily_low >= 4.0:
			fish.weight_lb += 0.0125 * info.growth_rate * pow(fish.weight_lb, 2.0 / 3.0) * maxf(0.0, 1.0 - pow(fish.weight_lb / (fish.potential_lb * GameDefs.LAKE_GROWTH_CAP), 1.5)) * conditions.temp_growth_factor * food * minf(1.0, conditions.density_factor) * fish.health * GameDefs.YEAR_SCALE
		else:
			fish.weight_lb *= 1.0 - 0.0003 * GameDefs.YEAR_SCALE
		if fish.age_years > info.lifespan_years - 2.0:
			fish.weight_lb *= 1.0 - 0.0002 * GameDefs.YEAR_SCALE * (fish.age_years - info.lifespan_years + 2.0)
		fish.health = maxf(0.0, minf(1.0, fish.health + (-0.004 if conditions.density_factor < 0.45 else 0.003) * GameDefs.YEAR_SCALE))
		fish.wariness = maxf(0.0, fish.wariness - 0.004 * GameDefs.YEAR_SCALE)
		if today.day_of_year % GameDefs.WEIGH_EVERY_DAYS == 0:
			fish.weight_history.append([state.day, JsCompat.round_to_places(fish.weight_lb, 2)])
			if fish.weight_history.size() > 60:
				fish.weight_history.pop_front()

	_predators_hunt(conditions, random)
	_update_shoals(conditions, random, feed)
	promote_grown_shoals(random)

	var survivors: Array[Fish] = []
	for fish in state.fish:
		var info: Dictionary = GameDefs.SPECIES[fish.species]
		var old_age_risk: float = 0.0006 * (fish.age_years - info.lifespan_years) if fish.age_years > info.lifespan_years else 0.0
		var death_chance: float = (old_age_risk + info.mortality + (0.05 if fish.health < 0.1 else 0.0)) * GameDefs.YEAR_SCALE
		if is_starving:
			death_chance += minf(0.12, 0.01 * (state.days_unfed - GameDefs.DAYS_UNTIL_STARVING + 1))
		if random.next_float() < death_chance:
			events.append({"type": "fish_died", "fish": fish})
		else:
			survivors.append(fish)
	state.fish = survivors

	# Spawning: once each summer, when the water reaches 17°.
	if today.season_index == 1 and state.spawn_year != today.year and conditions.water_temp >= 17.0:
		state.spawn_year = today.year
		for fish in state.fish:
			if fish.age_years >= 4.0:
				fish.weight_lb *= 0.92 + random.next_float() * 0.03
		var carp_fry := JsCompat.round_to_int(random.next_float() * 5.0 * maxf(0.0, conditions.density_factor - 0.3) * feed.spawn)
		if carp_fry > 0 and state.fish.filter(func(fish: Fish) -> bool: return fish.species == "carp" and fish.age_years >= 4.0).size() >= 2:
			add_shoal("carp", carp_fry, 0.15 + random.next_float() * 0.1, random, false)
		_other_species_spawn(conditions, random, feed)
		events.append({"type": "spawned", "carp_fry": carp_fry})


## Grow, age and thin out the shoals. Predators only grow well when there is prey.
func _update_shoals(conditions: LakeConditions, random: SeededRandom, feed: Dictionary) -> void:
	var state := sim.state
	for shoal in state.shoals:
		var info: Dictionary = GameDefs.SPECIES[shoal.species]
		shoal.age_years += 1.0 / GameDefs.DAYS_PER_YEAR
		var food: float
		if info.get("is_predator", false):
			food = 1.1 if shoal.has_prey else 0.3
		else:
			food = 0.7 + 0.3 * feed.growth
		if conditions.temp_growth_factor > 0.0 and state.water.daily_low >= 4.0:
			shoal.weight_lb += 0.0125 * info.growth_rate * pow(shoal.weight_lb, 2.0 / 3.0) * maxf(0.0, 1.0 - pow(shoal.weight_lb / shoal.potential_lb, 1.5)) * conditions.temp_growth_factor * food * minf(1.0, conditions.density_factor) * GameDefs.YEAR_SCALE
		var death_chance: float = (0.0004 + (0.0015 if shoal.weight_lb < 0.1 else 0.0) + (0.004 * (shoal.age_years - info.lifespan_years) if shoal.age_years > info.lifespan_years else 0.0)) * GameDefs.YEAR_SCALE
		var deaths := 0
		for i in shoal.count:
			if random.next_float() < death_chance:
				deaths += 1
		shoal.count -= deaths
	_remove_empty_shoals()
	merge_shoals()


## Pike eat fish under a fifth of their weight (small carp too); perch eat fish
## under 8oz. No messages: numbers just fall.
func _predators_hunt(conditions: LakeConditions, random: SeededRandom) -> void:
	var state := sim.state
	var activity := 0.3 + 0.7 * conditions.temp_growth_factor
	var eaten := {}   # Fish -> true

	var hunt := func(hunter: Object, hunters: int, hunter_weight: float, info: Dictionary) -> void:
		var prey_limit: float = hunter_weight * info.prey_size_ratio if info.has("prey_size_ratio") else info.prey_limit_lb
		hunter.has_prey = false
		for i in hunters:
			var prey_shoals: Array = state.shoals.filter(func(shoal: FishShoal) -> bool: return shoal.count > 0 and shoal.weight_lb < prey_limit and shoal != hunter)
			var prey_fish: Array = state.fish.filter(func(fish: Fish) -> bool: return fish.weight_lb < prey_limit and fish != hunter and not eaten.has(fish))
			var prey_count := prey_fish.size()
			for shoal in prey_shoals:
				prey_count += shoal.count
			if prey_count == 0:
				break
			hunter.has_prey = true
			if random.next_float() > info.hunt_rate * activity:
				continue
			var roll := random.next_float() * prey_count
			var caught_from: FishShoal = null
			for shoal in prey_shoals:
				if roll < shoal.count:
					caught_from = shoal
					break
				roll -= shoal.count
			if caught_from != null:
				caught_from.count -= 1
			else:
				eaten[prey_fish[mini(prey_fish.size() - 1, int(roll))]] = true

	for shoal in state.shoals:
		var info: Dictionary = GameDefs.SPECIES[shoal.species]
		if info.get("is_predator", false) and shoal.count > 0:
			hunt.call(shoal, shoal.count, shoal.weight_lb, info)
	for fish in state.fish:
		var info: Dictionary = GameDefs.SPECIES[fish.species]
		if info.get("is_predator", false) and not eaten.has(fish):
			hunt.call(fish, 1, fish.weight_lb, info)
	if not eaten.is_empty():
		state.fish.assign(state.fish.filter(func(fish: Fish) -> bool: return not eaten.has(fish)))
	_remove_empty_shoals()


func _other_species_spawn(conditions: LakeConditions, random: SeededRandom, feed: Dictionary) -> void:
	var state := sim.state
	for species in GameDefs.SPECIES:
		var info: Dictionary = GameDefs.SPECIES[species]
		if info.fecundity == 0.0:
			continue
		var adults := 0
		for shoal in state.shoals:
			if shoal.species == species and shoal.weight_lb >= info.adult_lb:
				adults += shoal.count
		for fish in state.fish:
			if fish.species == species and fish.weight_lb >= info.adult_lb:
				adults += 1
		if adults < 2:
			continue
		var spawn_multiplier: float = 1.0 if info.get("is_predator", false) else feed.spawn
		var young := mini(150, JsCompat.round_to_int(adults * info.fecundity * (0.5 + random.next_float()) * maxf(0.0, conditions.density_factor - 0.3) * spawn_multiplier))
		if young > 0:
			add_shoal(species, young, 0.03 + random.next_float() * 0.03, random, false)


# --- Feeding ---------------------------------------------------------------------------

## Weight of fish that eat pellets (pike and perch hunt instead).
func pellet_eating_weight() -> float:
	var total := 0.0
	for fish in sim.state.fish:
		total += fish.weight_lb
	var shoal_total := 0.0
	for shoal in sim.state.shoals:
		shoal_total += 0.0 if GameDefs.SPECIES[shoal.species].get("is_predator", false) else shoal.count * shoal.weight_lb
	return total + shoal_total


## Daily feed bill. A feed level's cost is the price for 150lb of fish, with a floor of 40%.
func feed_cost(level: int = -1) -> float:
	var feed_level := sim.state.feed_level if level < 0 else level
	var base_cost: float = GameDefs.FEED_LEVELS[feed_level].cost
	if base_cost == 0.0:
		return 0.0
	return JsCompat.round_half_up(maxf(base_cost * 0.4, base_cost * pellet_eating_weight() / 150.0) * 2.0) / 2.0


# --- Totals for screens -----------------------------------------------------------------

## Per species: {"count", "total_lb", "biggest_lb"}, individuals and shoals together.
## only_seen = true counts only what the player knows, at last-seen weights.
func species_totals(only_seen: bool = false) -> Dictionary:
	var totals := {}
	var add := func(species: String, count: int, weight_lb: float) -> void:
		if not totals.has(species):
			totals[species] = {"count": 0, "total_lb": 0.0, "biggest_lb": 0.0}
		var entry: Dictionary = totals[species]
		entry.count += count
		entry.total_lb += count * weight_lb
		entry.biggest_lb = maxf(entry.biggest_lb, weight_lb)
	for fish in sim.state.fish:
		if only_seen and not fish.is_seen():
			continue
		add.call(fish.species, 1, fish.sighting_lb if only_seen else fish.weight_lb)
	for shoal in sim.state.shoals:
		if only_seen:
			if shoal.is_seen():
				add.call(shoal.species, shoal.sighting.count, shoal.sighting.weight_lb)
		else:
			add.call(shoal.species, shoal.count, shoal.weight_lb)
	return totals


# --- Stocking ---------------------------------------------------------------------------

## Buys a pack from the fish farm. Fish at or above track weight arrive as
## individuals, smaller ones as a shoal. The player sees everything they stock.
func buy_pack(pack_id: String) -> Dictionary:
	var state := sim.state
	var pack: Dictionary = {}
	for candidate in GameDefs.STOCK_PACKS:
		if candidate.id == pack_id:
			pack = candidate
	if pack.is_empty():
		return {"ok": false, "why": "Unknown pack"}
	if state.money < pack.cost:
		return {"ok": false, "why": "Not enough money"}
	var random := SeededRandom.new(state.map_seed + state.day * 13 + state.next_fish_id * 101 + state.next_shoal_id * 7)
	sim.pay(-pack.cost, "stocking")
	var total := 0
	for entry in pack.mix:
		var species: String = entry[0]
		var how_many: int = entry[1]
		var min_lb: float = entry[2][0]
		var max_lb: float = entry[2][1]
		var info: Dictionary = GameDefs.SPECIES[species]
		var potential_range: Array = entry[3] if entry.size() > 3 else info.potential_lb
		total += how_many
		if max_lb < info.track_lb:
			add_shoal(species, how_many, min_lb + random.next_float() * (max_lb - min_lb), random, true)
			continue
		for i in how_many:
			var weight := min_lb + random.next_float() * (max_lb - min_lb)
			var potential := maxf(weight * 1.1, potential_range[0] + random.next_float() * (potential_range[1] - potential_range[0]))
			var fish := make_fish(random, weight, potential, "Fish farm (%s)" % pack.name, -1.0, species)
			record_sighting(fish, fish.weight_lb, "stocked")
	return {"ok": true, "count": total, "label": pack.name}


# --- Netting and selling -------------------------------------------------------------------

## Who netting now would affect: the closure, bookings and requests it overlaps, and anglers on the bank.
func netting_plan() -> Dictionary:
	var state := sim.state
	var now := sim.now_hour()
	var closure := HourSpan.new(now, now + GameDefs.NETTING_CLOSURE_HOURS)
	return {
		"closure": closure,
		"bookings": state.bookings.filter(func(booking: Booking) -> bool: return sim.angler_rules.overlaps_closure(booking, closure)),
		"anglers": state.anglers.duplicate(),
		"requests": state.requests.filter(func(request: Booking) -> bool: return sim.angler_rules.overlaps_closure(request, closure)),
	}


## Nets the lake: £200, closed for 24 hours, every fish seen. Anglers are sent
## home with a refund and overlapping bookings are cancelled.
func net_the_lake() -> Dictionary:
	var state := sim.state
	if sim.is_closed_for_netting():
		return {"ok": false, "why": "The lake is already closed for netting"}
	if state.money < GameDefs.NETTING_COST:
		return {"ok": false, "why": "Not enough money"}
	var plan := netting_plan()
	sim.pay(-GameDefs.NETTING_COST, "netting")
	state.netting_closure = plan.closure
	state.last_netted_day = state.day
	for angler: Angler in plan.anglers:
		sim.pay(-angler.fee, "tickets")
		state.reputation = maxf(0.0, state.reputation - 1.0)
	state.anglers.clear()
	state.bookings.assign(state.bookings.filter(func(booking: Booking) -> bool: return not plan.bookings.has(booking)))
	state.reputation = maxf(0.0, state.reputation - 0.5 * plan.bookings.size())
	state.requests.assign(state.requests.filter(func(request: Booking) -> bool: return not plan.requests.has(request)))
	var newly_named: Array[Fish] = []
	for fish in state.fish:
		if record_sighting(fish, fish.weight_lb, "net"):
			newly_named.append(fish)
		fish.wariness = minf(0.85, fish.wariness + 0.25)
		fish.health = maxf(0.0, fish.health - 0.01)
	for shoal in state.shoals:
		shoal.sighting = {"day": state.day, "count": shoal.count, "weight_lb": JsCompat.round_to_places(shoal.weight_lb, 2)}

	var totals := species_totals()
	var species_counts: Array[String] = []
	for species in GameDefs.SPECIES:
		if totals.has(species):
			species_counts.append("%d %s" % [totals[species].count, GameDefs.SPECIES[species].name.to_lower()])
	var fish_count := 0
	var total_lb := 0.0
	for species in totals:
		fish_count += totals[species].count
		total_lb += totals[species].total_lb
	var biggest: Fish = null
	for fish in state.fish:
		if biggest == null or fish.weight_lb > biggest.weight_lb:
			biggest = fish
	var sent_home: int = plan.anglers.size()
	var cancelled: int = plan.bookings.size()
	var text := "Netting survey: "
	if fish_count > 0:
		text += "%d fish, %dlb in all: %s." % [fish_count, JsCompat.round_to_int(total_lb), ", ".join(species_counts)]
		if biggest != null:
			text += " The biggest was %s, a %s %s." % [TextFormat.fish_name(biggest), TextFormat.weight(biggest.weight_lb), TextFormat.kind_name(biggest)]
	else:
		text += "the nets came back empty. There are no fish in the lake."
	if not newly_named.is_empty():
		text += " Big enough to name: %s." % ", ".join(newly_named.map(func(fish: Fish) -> String: return fish.name))
	if sent_home > 0:
		text += " %d angler%s sent home with a refund." % [sent_home, "s were" if sent_home > 1 else " was"]
	if cancelled > 0:
		text += " %d booking%s cancelled." % [cancelled, "s were" if cancelled > 1 else " was"]
	sim.send_message(text, "net")
	return {"ok": true, "count": fish_count, "total_lb": total_lb, "named": newly_named, "sent_home": sent_home, "cancelled": cancelled, "declined": plan.requests.size()}


## Fish can only be sold while they're in the nets (during the netting closure).
func can_sell_netted_fish() -> bool:
	return sim.is_closed_for_netting()


func fish_price(fish: Fish) -> int:
	return JsCompat.round_to_int(fish.weight_lb * GameDefs.SPECIES[fish.species].price_per_lb)


## A specimen: named, or at or over its species' specimen weight.
func is_specimen(fish: Fish, weight_lb: float = -1.0) -> bool:
	var weight := fish.weight_lb if weight_lb < 0.0 else weight_lb
	return fish.name != "" or weight >= GameDefs.SPECIES[fish.species].specimen_lb


func shoal_price(shoal: FishShoal, how_many: int = 1) -> int:
	return maxi(1, JsCompat.round_to_int(how_many * shoal.weight_lb * GameDefs.SPECIES[shoal.species].price_per_lb))


func sell_fish(fish_id: int) -> int:
	var fish := find_fish(fish_id)
	if fish == null:
		return 0
	var price := fish_price(fish)
	sim.state.fish.erase(fish)
	sim.pay(price, "fish_sales")
	return price


func sell_from_shoal(shoal_id: int, how_many: int) -> int:
	var shoal := find_shoal(shoal_id)
	if shoal == null:
		return 0
	var selling := mini(shoal.count, maxi(1, how_many))
	var price := shoal_price(shoal, selling)
	shoal.count -= selling
	if shoal.is_seen():
		shoal.sighting.count = maxi(0, shoal.sighting.count - selling)
	_remove_empty_shoals()
	sim.pay(price, "fish_sales")
	return price
