class_name ThreatRules
extends RefCounted
## Otters (through gaps in the fence) and poachers (live raids the player can chase off).

## The Simulation this belongs to. Held as a weak reference so the two don't keep
## each other alive forever (RefCounted objects are freed when nothing points at them).
var sim: Simulation:
	get:
		return _simulation_ref.get_ref()
var _simulation_ref: WeakRef


func _init(owner: Simulation) -> void:
	_simulation_ref = weakref(owner)


# --- Otters ---------------------------------------------------------------------------

## Runs at 2am. Otters come in stages: prints by a gap first, then night visits,
## then kills. With no gaps for 3 nights, they give up.
func otter_night(events: Array[Dictionary], random: SeededRandom) -> void:
	var state := sim.state
	var otter := state.otter
	var gaps: Array[int] = []
	for section in GameDefs.FENCE_SECTIONS:
		if state.fence[section] < GameDefs.FENCE_GAP_BELOW:
			gaps.append(section)
	var is_winter := sim.date().season_index == 3
	if gaps.is_empty():
		if otter.stage != "none":
			otter.quiet_nights += 1
			if otter.quiet_nights >= 3:
				otter.stage = "none"
				sim.log_incident("No sign of the otter for a few nights. The fence repairs worked.", "otter")
		return
	otter.quiet_nights = 0
	if otter.stage == "none":
		if random.next_float() < (0.3 if is_winter else 0.15):
			otter.stage = "signs"
			otter.fence_section = gaps[random.next_index(gaps.size())]
			sim.log_incident("Otter prints found by the gap in the fence at %s. Repair it before it comes back." % sim.lake_rules.fence_section_name(otter.fence_section), "otter")
			events.append({"type": "otter_signs"})
		return
	if otter.stage == "signs":
		if random.next_float() < 0.6:
			otter.stage = "visiting"
			sim.log_incident("An otter is getting into the lake at night through a gap in the fence.", "otter")
			events.append({"type": "otter_in"})
		return
	if random.next_float() < 0.1:
		otter.stage = "none"
		return
	if random.next_float() < 0.18:
		# Otters take fish of 3lb or more, preferring ones around 18lb.
		var targets: Array[Fish] = []
		targets.assign(state.fish.filter(func(fish: Fish) -> bool: return fish.weight_lb >= 3.0))
		if targets.is_empty():
			return
		var total_weight := 0.0
		var weights: Array[float] = []
		for fish in targets:
			var preference := maxf(0.2, 1.0 - absf(fish.weight_lb - 18.0) / 18.0)
			total_weight += preference
			weights.append(preference)
		var roll := random.next_float() * total_weight
		var index := 0
		while roll > weights[index] and index < weights.size() - 1:
			roll -= weights[index]
			index += 1
		var victim := targets[index]
		state.fish.erase(victim)
		state.reputation = maxf(0.0, state.reputation - (3.0 if victim.name != "" else 1.5))
		sim.log_incident("%s (%s) was found dead on the bank, killed by an otter." % [TextFormat.fish_name(victim), TextFormat.weight(victim.weight_lb)], "otter")
		events.append({"type": "otter_kill", "fish": victim})


# --- Poachers --------------------------------------------------------------------------

## Nightly chance of poachers. Named fish and a big lake record attract them;
## security, night anglers and winter put them off.
func poaching_risk() -> float:
	var state := sim.state
	var named := 0
	for fish in state.fish:
		if fish.name != "":
			named += 1
	var record_lb := state.records.biggest.weight_lb if state.records.biggest != null else 0.0
	var risk := 0.004 + 0.003 * named + (0.006 if record_lb > 25.0 else 0.0)
	if state.security.gate:
		risk *= GameDefs.SECURITY_ITEMS.gate.risk_multiplier
	if state.security.cctv:
		risk *= GameDefs.SECURITY_ITEMS.cctv.risk_multiplier
	if state.security.bailiff:
		risk *= 0.4
	for angler in state.anglers:
		if angler.ticket_type != "day":
			risk *= 0.7
			break
	if sim.date().season_index == 3:
		risk *= 0.6
	return risk


## Runs at 1am: maybe a tip-off, maybe a raid (which a bailiff stops half the time).
func check_for_poachers(events: Array[Dictionary], random: SeededRandom) -> void:
	var state := sim.state
	var risk := poaching_risk()
	if state.raid != null:
		return
	if state.day - state.poach_warning_day > 6 and random.next_float() < risk * 1.5:
		state.poach_warning_day = state.day
		sim.log_incident("Someone reported a car with its lights off in the car park tonight. Keep an eye on the bank.", "poach")
		events.append({"type": "poacher_tip_off"})
	if random.next_float() < risk * (2.0 if state.day - state.poach_warning_day <= 6 else 1.0):
		if state.security.bailiff and random.next_float() < 0.5:
			state.reputation = minf(100.0, state.reputation + 2.0)
			sim.log_incident("Your bailiff caught poachers on the bank overnight and chased them off. Nothing was taken.", "poach")
			events.append({"type": "poachers_caught"})
			return
		var bank_tiles: Array = sim.map_tiles.filter(func(map_tile: MapTile) -> bool: return map_tile.is_bank)
		var quiet_spots: Array = bank_tiles.filter(func(map_tile: MapTile) -> bool:
			if sim.swim_at(map_tile.cell()) != null:
				return false
			for swim in state.swims:
				if absi(swim.tile.x - map_tile.x) + absi(swim.tile.y - map_tile.y) < 3:
					return false
			return true)
		# Same as the web game: the index is picked from the quiet spots even when
		# falling back to any bank tile.
		var index := random.next_index(quiet_spots.size())
		var choices: Array = quiet_spots if not quiet_spots.is_empty() else bank_tiles
		var spot: MapTile = choices[index] if index < choices.size() else bank_tiles[0]
		_start_raid(spot, events)


func _start_raid(spot: MapTile, events: Array[Dictionary]) -> void:
	var state := sim.state
	var now := state.day * 24 + JsCompat.round_to_int(state.minute_of_day / 60.0)
	var raid := PoachingRaid.new()
	raid.tile = spot.cell()
	raid.start_hour = now
	raid.until_hour = now + 4
	state.raid = raid
	events.append({"type": "raid_started", "raid": raid})


## The player tapped the poacher in time.
func chase_poacher() -> bool:
	var state := sim.state
	if state.raid == null:
		return false
	state.raid = null
	state.reputation = minf(100.0, state.reputation + 1.0)
	sim.log_incident("You spotted poachers on the bank and chased them off before they took anything.", "poach")
	return true


## Nobody stopped them: one or two of the biggest fish go missing.
func end_raid(events: Array[Dictionary], random: SeededRandom) -> void:
	var state := sim.state
	state.raid = null
	var biggest_first: Array[Fish] = state.fish.duplicate()
	JsCompat.stable_sort(biggest_first, func(first: Fish, second: Fish) -> float: return second.weight_lb - first.weight_lb)
	var targets := biggest_first.slice(0, 8)
	var how_many := 1 + (1 if random.next_float() < 0.4 else 0)
	var taken: Array[Fish] = []
	for i in how_many:
		if targets.is_empty():
			break
		var index := mini(targets.size() - 1, floori(random.next_float() * random.next_float() * targets.size()))
		taken.append(targets.pop_at(index))
	state.fish.assign(state.fish.filter(func(fish: Fish) -> bool: return not taken.has(fish)))
	state.reputation = maxf(0.0, state.reputation - 2.0 * taken.size())
	var names: Array[String] = []
	for fish in taken:
		names.append("%s (%s)" % [TextFormat.fish_name(fish), TextFormat.weight(fish.weight_lb)])
	sim.log_incident("Poachers struck overnight. Missing: %s." % " and ".join(names), "poach")
	events.append({"type": "fish_poached", "taken": taken})


# --- Debug menu -----------------------------------------------------------------------

## Forces a threat event (from the debug menu). Events go into queued_events and
## are delivered by the next Simulation.advance().
func debug_event(kind: String, queued_events: Array[Dictionary]) -> void:
	var state := sim.state
	var otter := state.otter
	var make_gap := func() -> int:
		for section in GameDefs.FENCE_SECTIONS:
			if state.fence[section] < GameDefs.FENCE_GAP_BELOW:
				return section
		var new_gap := randi() % GameDefs.FENCE_SECTIONS
		state.fence[new_gap] = 10.0
		sim.log_incident("The fence at %s has worn through and there's now a gap. Otters can get in." % sim.lake_rules.fence_section_name(new_gap), "fence")
		queued_events.append({"type": "fence_gap", "section": new_gap})
		return new_gap
	match kind:
		"otter_signs":
			otter.fence_section = make_gap.call()
			otter.stage = "signs"
			otter.quiet_nights = 0
			sim.log_incident("Otter prints found by the gap in the fence at %s. Repair it before it comes back." % sim.lake_rules.fence_section_name(otter.fence_section), "otter")
			queued_events.append({"type": "otter_signs"})
		"otter_in":
			otter.fence_section = make_gap.call()
			otter.stage = "visiting"
			otter.quiet_nights = 0
			sim.log_incident("An otter is getting into the lake at night through a gap in the fence.", "otter")
			queued_events.append({"type": "otter_in"})
		"otter_kill":
			otter.fence_section = make_gap.call()
			otter.stage = "visiting"
			var forced: Array[float] = [0.5, 0.0]   # not scared off, then a kill
			otter_night(queued_events, ScriptedRandom.new(forced))
		"raid":
			var spots: Array = sim.map_tiles.filter(func(map_tile: MapTile) -> bool: return map_tile.is_bank and sim.swim_at(map_tile.cell()) == null)
			var spot: MapTile = spots[randi() % spots.size()] if not spots.is_empty() else null
			if spot != null:
				_start_raid(spot, queued_events)
		"tip_off":
			state.poach_warning_day = state.day
			sim.log_incident("Someone reported a car with its lights off in the car park tonight. Keep an eye on the bank.", "poach")
			queued_events.append({"type": "poacher_tip_off"})
		"tree":
			var section := randi() % GameDefs.FENCE_SECTIONS
			state.fence[section] = maxf(0.0, state.fence[section] - 45.0)
			sim.log_incident("A tree came down on the fence at %s." % sim.lake_rules.fence_section_name(section), "fence")
			queued_events.append({"type": "tree_fell", "section": section})
