class_name AnglerRules
extends RefCounted
## Anglers and the business: demand and prices, booking requests and bookings,
## arrivals and walk-ins, bites and catches, records, and reviews when they leave.

## The Simulation this belongs to. Held as a weak reference so the two don't keep
## each other alive forever (RefCounted objects are freed when nothing points at them).
var sim: Simulation:
	get:
		return _simulation_ref.get_ref()
var _simulation_ref: WeakRef


func _init(owner: Simulation) -> void:
	_simulation_ref = weakref(owner)


# --- Lookups ---------------------------------------------------------------------------

func angler_at_peg(peg: int) -> Angler:
	for angler in sim.state.anglers:
		if angler.peg == peg:
			return angler
	return null


func find_request(request_id: int) -> Booking:
	for request in sim.state.requests:
		if request.id == request_id:
			return request
	return null


# --- Prices and demand -------------------------------------------------------------------

## Peak days: all of summer, and weekends.
func is_peak_day(day: int) -> bool:
	var on_day := sim.date(day)
	return on_day.season_index == 1 or on_day.is_weekend


## What the player charges for a ticket on a day, including peak pricing.
func price_on(ticket_type: String, day: int) -> int:
	var multiplier := 1.0 + sim.state.peak_percent / 100.0 if is_peak_day(day) else 1.0
	return JsCompat.round_to_int(sim.state.ticket_prices[ticket_type] * multiplier)


## What anglers think a ticket is worth: better reputation and bigger fish raise it.
func fair_price(ticket_type: String, day: int) -> float:
	var state := sim.state
	var biggest := 0.0
	for fish in state.fish:
		biggest = maxf(biggest, fish.weight_lb)
	return GameDefs.ticket_price(ticket_type) * (0.7 + state.reputation / 150.0) * (1.0 + maxf(0.0, biggest - 20.0) / 40.0) * (1.25 if is_peak_day(day) else 1.0)


## Cheap tickets bring in more anglers, dear ones fewer (0.04 to 2.6).
func price_factor(ticket_type: String, day: int) -> float:
	return maxf(0.04, minf(2.6, pow(fair_price(ticket_type, day) / maxf(1.0, price_on(ticket_type, day)), 1.8)))


## How much anglers want to come: enough stock (10 fish) and some reputation.
func lake_appeal() -> float:
	var state := sim.state
	var stock := float(state.fish.size())
	var shoal_stock := 0.0
	for shoal in state.shoals:
		shoal_stock += shoal.count * (0.1 if shoal.weight_lb >= 0.15 else 0.0)
	stock += shoal_stock
	return minf(1.0, stock / 10.0) * minf(1.0, 0.15 + state.reputation / 25.0)


func base_demand(day: int) -> float:
	var on_day := sim.date(day)
	return GameDefs.SEASON_DEMAND[on_day.season_index] * (0.55 + sim.state.reputation / 100.0) * (1.4 if on_day.is_weekend else 0.85) * lake_appeal()


## Share of day-ticket anglers who fish the float: more with plenty of silvers and perch.
func float_angler_share() -> float:
	var state := sim.state
	var silvers := 0
	for shoal in state.shoals:
		if shoal.species != "carp" and shoal.weight_lb >= 0.1:
			silvers += shoal.count
	for fish in state.fish:
		if fish.species in ["perch", "bream", "roach", "rudd"]:
			silvers += 1
	return 0.08 + 0.5 * minf(1.0, silvers / 150.0)


func _pick_ticket_type(random: SeededRandom, day: int) -> String:
	var season := sim.date(day).season_index
	var roll := random.next_float()
	if season == 3:
		return "day" if roll < 0.7 else "h24"
	if season == 1:
		return "day" if roll < 0.3 else ("h24" if roll < 0.65 else "h48")
	return "day" if roll < 0.45 else ("h24" if roll < 0.8 else "h48")


## Fills in a new angler's name, skill and colour.
func _new_angler_details(booking: Booking, random: SeededRandom) -> void:
	var first_name: String = GameDefs.ANGLER_FIRST_NAMES[random.next_index(GameDefs.ANGLER_FIRST_NAMES.size())]
	var initial := char(65 + random.next_index(26))
	booking.angler_name = "%s %s." % [first_name, initial]
	booking.skill = JsCompat.round_to_places(0.5 + random.next_float(), 2)
	booking.colour_hue = random.next_index(360)


# --- Calendar -------------------------------------------------------------------------

## Whether a booking that starts on start_day covers a given day.
func covers(start_day: int, ticket_type: String, day: int) -> bool:
	return day >= start_day and day < start_day + GameDefs.ticket_nights(ticket_type)


## Whether a peg is already booked, requested or occupied for the nights a ticket needs.
func is_peg_taken(peg: int, day: int, ticket_type: String = "day", ignore_request_id: int = -1) -> bool:
	var state := sim.state
	for night in GameDefs.ticket_nights(ticket_type):
		var check_day := day + night
		for booking in state.bookings:
			if booking.peg == peg and covers(booking.day, booking.ticket_type, check_day):
				return true
		for request in state.requests:
			if request.id != ignore_request_id and request.peg == peg and covers(request.day, request.ticket_type, check_day):
				return true
		for angler in state.anglers:
			if angler.peg == peg and covers(floori(angler.arrive_hour / 24.0), angler.ticket_type, check_day):
				return true
	return false


## The absolute hours a booking spans: [arrive, leave).
func booking_span(booking: Booking) -> Array:
	var start := booking.day * 24 + booking.arrival_hour
	var finish := booking.day * 24 + 18 if booking.ticket_type == "day" else (booking.day + GameDefs.ticket_nights(booking.ticket_type)) * 24 + 9
	return [start, finish]


func overlaps_closure(booking: Booking, closure: HourSpan = null) -> bool:
	var span := closure if closure != null else sim.state.netting_closure
	if span == null:
		return false
	var hours := booking_span(booking)
	return hours[0] < span.until_hour and hours[1] > span.from_hour


## The peg a request asked for if it's still free, otherwise any free one.
func free_peg_for(request: Booking) -> int:
	var state := sim.state
	var pegs: Array[int] = [request.peg]
	for swim in state.swims:
		if swim.peg != request.peg:
			pegs.append(swim.peg)
	for peg in pegs:
		if sim.swim_for_peg(peg) != null and not is_peg_taken(peg, request.day, request.ticket_type, request.id):
			return peg
	return -1


# --- Answering requests -----------------------------------------------------------------

## Accepts a booking request (moving it to another peg if its own is now taken).
func accept_request(request_id: int) -> Dictionary:
	var state := sim.state
	var request := find_request(request_id)
	if request == null:
		return {"ok": false, "why": "That request has gone"}
	if overlaps_closure(request):
		return {"ok": false, "why": "The lake is closed for netting then"}
	var peg := free_peg_for(request)
	if peg < 0:
		return {"ok": false, "why": "No swim is free for those dates"}
	state.requests.erase(request)
	var booking := request.duplicate_booking()
	booking.peg = peg
	booking.expires_hour = -1
	state.bookings.append(booking)
	return {"ok": true, "booking": booking, "moved": peg != request.peg}


func decline_request(request_id: int) -> void:
	var request := find_request(request_id)
	if request != null:
		sim.state.requests.erase(request)


# --- The hourly business ------------------------------------------------------------------

## Anglers whose session is over pack up and leave a review.
func send_home_finished_anglers(now: int, today: GameDate, events: Array[Dictionary]) -> void:
	var staying: Array[Angler] = []
	for angler in sim.state.anglers:
		if now < angler.leave_hour:
			staying.append(angler)
		else:
			_depart(angler, today, events)
	sim.state.anglers = staying


## Cancellations, lapsed requests, new requests, arrivals and walk-ins.
func hourly_bookings(hour: int, now: int, current_weather: WeatherReport, random: SeededRandom, events: Array[Dictionary]) -> void:
	var state := sim.state
	var is_wet := current_weather.type == "Rain" or current_weather.is_snowing

	# A few future bookings get cancelled at midday.
	if hour == 12:
		var kept_bookings: Array[Booking] = []
		for booking in state.bookings:
			if booking.day > state.day and random.next_float() < 0.02:
				events.append({"type": "booking_cancelled", "booking": booking})
				sim.current_year_stats().cancellations += 1
				var booking_date := sim.date(booking.day)
				sim.send_message("%s cancelled peg %d on %s, %s %d." % [booking.angler_name, booking.peg, GameDefs.WEEKDAY_NAMES[booking.day % 7], booking_date.season_name, booking_date.day_of_season], "cancel")
			else:
				kept_bookings.append(booking)
		state.bookings = kept_bookings

	# Requests nobody answered in time lapse, and most of those anglers leave a bad review.
	var open_requests: Array[Booking] = []
	for request in state.requests:
		if now < request.expires_hour and request.day > state.day:
			open_requests.append(request)
			continue
		var left_bad_review := random.next_float() < 0.7
		sim.send_message("%s's booking request wasn't answered in time and was cancelled.%s" % [request.angler_name, " They left a bad review." if left_bad_review else ""], "expired")
		if left_bad_review:
			var review := Review.new()
			review.angler_name = request.angler_name
			review.stars = 1 if random.next_float() < 0.6 else 2
			review.text = random.pick(["Asked to book and never heard back. Went elsewhere.", "Sent a booking request days ago. No reply. Poor.", "Couldn't get an answer about a swim. Won't bother again.", "Nobody replied to my booking. Shocking service."])
			review.day = state.day
			review.peg = request.peg
			review.was_missed_request = true
			_add_review(review)
		state.reputation = maxf(0.0, state.reputation - (1.2 if left_bad_review else 0.2))
		sim.current_year_stats().missed_requests += 1
		events.append({"type": "request_expired", "request": request, "bad_review": left_bad_review})
	state.requests = open_requests

	# New booking requests for the next 10 days, during the working day.
	if hour >= 8 and hour <= 20 and state.closed_by_owner_since < 0:
		for day in range(state.day + 1, state.day + 11):
			for swim in state.swims:
				var is_float := random.next_float() < float_angler_share() * 0.6
				var ticket_type := "day" if is_float else _pick_ticket_type(random, day)
				if is_peg_taken(swim.peg, day, ticket_type):
					continue
				if state.netting_closure != null:
					var probe := Booking.new()
					probe.day = day
					probe.ticket_type = ticket_type
					probe.arrival_hour = 8
					if overlaps_closure(probe):
						continue
				if random.next_float() < base_demand(day) * price_factor(ticket_type, day) * 0.12 / 13.0:
					var request := Booking.new()
					request.id = state.next_angler_id
					state.next_angler_id += 1
					_new_angler_details(request, random)
					request.style = "float" if is_float else "carp"
					request.peg = swim.peg
					request.day = day
					request.ticket_type = ticket_type
					request.fee = price_on(ticket_type, day)
					request.arrival_hour = 8 + random.next_index(4)
					request.value_for_money = fair_price(ticket_type, day) / maxf(1.0, price_on(ticket_type, day))
					request.expires_hour = mini(now + 36, day * 24)
					if state.has_receptionist:
						request.expires_hour = -1
						state.bookings.append(request)
						events.append({"type": "booked", "booking": request})
					else:
						state.requests.append(request)
						events.append({"type": "request", "request": request})

	# Today's bookings arrive at their hour (later if the peg is still occupied).
	var arriving: Array[Booking] = []
	for booking in state.bookings:
		if booking.day == state.day and booking.arrival_hour == hour:
			arriving.append(booking)
	for booking in arriving:
		if angler_at_peg(booking.peg) != null and hour < 16:
			booking.arrival_hour += 1
			continue
		state.bookings.erase(booking)
		if state.closed_by_owner_since >= 0:
			state.reputation = maxf(0.0, state.reputation - 0.5)
			sim.send_message("%s's booking on peg %d was cancelled because the lake is closed." % [booking.angler_name, booking.peg], "cancel")
			events.append({"type": "closed_cancellation", "booking": booking})
			continue
		if angler_at_peg(booking.peg) != null or random.next_float() < (0.15 if is_wet else 0.05):
			events.append({"type": "no_show", "booking": booking})
			sim.current_year_stats().no_shows += 1
			sim.send_message("%s didn't turn up for peg %d." % [booking.angler_name, booking.peg], "noshow")
			continue
		_arrive(booking, now, events)

	# Walk-ins in the morning, at free swims.
	if hour >= 7 and hour <= 11 and not sim.is_closed_for_netting(now) and state.closed_by_owner_since < 0:
		for swim in state.swims:
			if angler_at_peg(swim.peg) != null:
				continue
			var booked_today := false
			for booking in state.bookings:
				if booking.peg == swim.peg and booking.day == state.day:
					booked_today = true
					break
			if booked_today:
				continue
			var ticket_type := "day" if random.next_float() < 0.7 else "h24"
			var style := "float" if ticket_type == "day" and random.next_float() < float_angler_share() * 1.3 else "carp"
			if ticket_type == "h24" and is_peg_taken(swim.peg, state.day + 1):
				continue
			if random.next_float() < base_demand(state.day) * price_factor(ticket_type, state.day) * 0.06 * (0.4 if is_wet else 1.0):
				var walk_in := Booking.new()
				walk_in.id = state.next_angler_id
				state.next_angler_id += 1
				_new_angler_details(walk_in, random)
				walk_in.style = style
				walk_in.peg = swim.peg
				walk_in.day = state.day
				walk_in.ticket_type = ticket_type
				walk_in.fee = price_on(ticket_type, state.day)
				walk_in.value_for_money = fair_price(ticket_type, state.day) / maxf(1.0, price_on(ticket_type, state.day))
				walk_in.is_walk_in = true
				_arrive(walk_in, now, events)


func _arrive(booking: Booking, now: int, events: Array[Dictionary]) -> void:
	var state := sim.state
	var angler := Angler.new()
	angler.id = booking.id
	angler.name = booking.angler_name
	angler.peg = booking.peg
	angler.ticket_type = booking.ticket_type
	angler.style = booking.style
	angler.skill = booking.skill
	angler.colour_hue = booking.colour_hue
	angler.fee = booking.fee
	angler.value_for_money = booking.value_for_money
	angler.arrive_hour = now
	angler.leave_hour = state.day * 24 + 18 if booking.ticket_type == "day" else (state.day + GameDefs.ticket_nights(booking.ticket_type)) * 24 + 9
	state.anglers.append(angler)
	sim.pay(booking.fee, "tickets")
	var stats := sim.current_year_stats()
	stats.sessions += 1
	stats.income += booking.fee
	events.append({"type": "angler_arrived", "angler": angler, "fee": booking.fee})


# --- Bites and catches -----------------------------------------------------------------

## Each angler's chance of a bite this hour: temperature, time of day, weather, how
## many fish there are, skill, feeding and oxygen all count.
func hourly_bites(hour: int, now: int, current_weather: WeatherReport, events: Array[Dictionary]) -> void:
	var state := sim.state
	var conditions := sim.conditions()
	var random := SeededRandom.new(state.map_seed + now * 104729 + 3)
	var weather_factor: float = 0.7 if current_weather.is_snowing else GameDefs.WEATHER_BITE_FACTOR.get(current_weather.type, 1.0)
	var float_preference: Dictionary = GameDefs.ANGLER_STYLES.float.species_preference
	var fish_bites := 0.0
	var float_fish_bites := 0.0
	for fish in state.fish:
		fish_bites += GameDefs.SPECIES[fish.species].bite_rate
		float_fish_bites += float_preference.get(fish.species, 1.0) * GameDefs.SPECIES[fish.species].bite_rate
	var shoal_bites := 0.0
	var float_shoal_bites := 0.0
	for shoal in state.shoals:
		shoal_bites += shoal.count * GameDefs.SPECIES[shoal.species].bite_rate
		float_shoal_bites += shoal.count * GameDefs.SPECIES[shoal.species].bite_rate * float_preference.get(shoal.species, 1.0) if shoal.weight_lb >= 0.05 else 0.0
	var density := minf(1.2, sqrt((fish_bites + shoal_bites) / 25.0))
	# Float anglers get far more bites, from whatever their tackle suits (silvers and perch above all).
	var float_density := minf(4.0, sqrt((float_fish_bites + float_shoal_bites) / 25.0))
	for angler in state.anglers:
		var is_float := angler.style == "float"
		var chance: float = 0.075 * maxf(conditions.temp_growth_factor, 0.15) * GameDefs.time_of_day_bite_factor(hour) * weather_factor * (float_density * 9.0 if is_float else density) * angler.skill * GameDefs.FEED_LEVELS[state.feed_level].bite * (0.3 if state.water.oxygen < 4.0 else 1.0)
		while chance > 0.0:
			if random.next_float() < minf(1.0, chance):
				_hook_fish(angler, random, events)
			chance -= 1.0


## An angler hooks a fish: an individual or one from a shoal, weighted by how readily
## each takes their bait. Updates records, the catch log and the fish's history.
func _hook_fish(angler: Angler, random: SeededRandom, events: Array[Dictionary]) -> void:
	var state := sim.state
	var preference: Dictionary = GameDefs.ANGLER_STYLES[angler.style].species_preference
	var is_float := angler.style == "float"
	var fish_total := 0.0
	var fish_weights: Array[float] = []
	for fish in state.fish:
		var info: Dictionary = GameDefs.SPECIES[fish.species]
		var weight: float = preference.get(fish.species, 1.0) * info.bite_rate * (1.0 - fish.wariness) * (1.25 - minf(1.0, fish.weight_lb / (info.potential_lb[1] * 1.15))) * maxf(0.2, fish.health)
		fish_total += weight
		fish_weights.append(weight)
	var shoal_weights: Array[float] = []
	var shoal_total := 0.0
	for shoal in state.shoals:
		var weight: float = 0.0 if shoal.weight_lb < (0.05 if is_float else 0.12) else shoal.count * GameDefs.SPECIES[shoal.species].bite_rate * preference.get(shoal.species, 1.0)
		shoal_weights.append(weight)
		shoal_total += weight
	if fish_total == 0.0 and shoal_total == 0.0:
		return

	var hooked: Fish = null
	var species: String
	var weight_lb: float
	if random.next_float() * (fish_total + shoal_total) >= fish_total:
		var roll := random.next_float() * shoal_total
		var index := 0
		while roll > shoal_weights[index] and index < shoal_weights.size() - 1:
			roll -= shoal_weights[index]
			index += 1
		var shoal := state.shoals[index]
		species = shoal.species
		weight_lb = JsCompat.round_to_places(maxf(0.06, shoal.weight_lb * (0.75 + random.next_float() * 0.5)), 3)
	else:
		var roll := random.next_float() * fish_total
		var index := 0
		while roll > fish_weights[index] and index < fish_weights.size() - 1:
			roll -= fish_weights[index]
			index += 1
		hooked = state.fish[index]
		species = hooked.species
		weight_lb = JsCompat.round_to_places(maxf(0.2, hooked.weight_lb + (random.next_float() - 0.5) * 0.25 * minf(1.0, hooked.weight_lb / 4.0)), 3)
		hooked.captures.append({"day": state.day, "weight_lb": weight_lb, "angler_name": angler.name, "peg": angler.peg})
		if hooked.captures.size() > 30:
			hooked.captures.pop_front()
		hooked.wariness = minf(0.85, hooked.wariness + 0.18)
		hooked.health = maxf(0.0, hooked.health - 0.015)

	var info: Dictionary = GameDefs.SPECIES[species]
	angler.catches.append({"fish_id": hooked.id if hooked != null else -1, "species": species, "weight_lb": weight_lb})
	var records := state.records
	var record := CatchRecord.new()
	record.fish_id = hooked.id if hooked != null else -1
	record.species = species
	record.fish_name = hooked.name if hooked != null else ""
	record.variety = hooked.variety if hooked != null else ""
	record.weight_lb = weight_lb
	record.angler_name = angler.name
	record.day = state.day
	record.peg = angler.peg
	record.capture_count = hooked.captures.size() if hooked != null else 1
	var previous: CatchRecord = records.by_species.get(species, null)
	var is_species_record := previous == null or weight_lb > previous.weight_lb
	var is_notable: bool = weight_lb >= info.specimen_lb * 0.5
	var is_variety_record: bool = hooked != null and species == "carp" and (not records.by_variety.has(hooked.variety) or weight_lb > records.by_variety[hooked.variety].weight_lb)
	var is_first_catch := records.catch_log.is_empty()
	if is_species_record:
		records.by_species[species] = record
		state.reputation = minf(100.0, state.reputation + (3.0 if is_notable else 0.3))
	if records.biggest == null or weight_lb > records.biggest.weight_lb:
		records.biggest = record
	if is_variety_record:
		records.by_variety[hooked.variety] = record
	records.top_catches.append(record)
	JsCompat.stable_sort(records.top_catches, func(first: CatchRecord, second: CatchRecord) -> float: return second.weight_lb - first.weight_lb)
	if records.top_catches.size() > 30:
		records.top_catches.resize(30)
	records.catch_log.push_front(record)
	if records.catch_log.size() > 40:
		records.catch_log.pop_back()
	var stats := sim.current_year_stats()
	stats.catches += 1
	stats.catches_by_species[species] = stats.catches_by_species.get(species, 0) + 1
	events.append({"type": "catch", "angler": angler, "fish": hooked, "record": record, "is_species_record": is_species_record, "previous_record": previous, "is_notable": is_notable, "is_first_catch": is_first_catch})
	if hooked != null and sim.fish_rules.record_sighting(hooked, weight_lb, "catch"):
		events.append({"type": "fish_named", "fish": hooked})


# --- Leaving and reviews ---------------------------------------------------------------

func _add_review(review: Review) -> void:
	sim.state.reviews.push_front(review)
	if sim.state.reviews.size() > 30:
		sim.state.reviews.pop_back()


## The angler packs up: reputation moves with how they got on and the value of
## their ticket, and they leave a review.
func _depart(angler: Angler, today: GameDate, events: Array[Dictionary]) -> void:
	var state := sim.state
	var catch_count := angler.catches.size()
	var best_catch: Dictionary = {}
	var caught_specimen := false
	for caught in angler.catches:
		if best_catch.is_empty() or caught.weight_lb > best_catch.weight_lb:
			best_catch = caught
		if caught.weight_lb >= GameDefs.SPECIES[caught.species].specimen_lb:
			caught_specimen = true
	var best_lb: float = best_catch.weight_lb if catch_count > 0 else 0.0
	var value := angler.value_for_money
	var value_effect := 0.0
	if value < 0.7: value_effect = -0.14
	elif value < 0.85: value_effect = -0.08
	elif value < 0.95: value_effect = -0.03
	elif value >= 1.5: value_effect = 0.18
	elif value >= 1.25: value_effect = 0.13
	elif value >= 1.1: value_effect = 0.07
	var is_float := angler.style == "float"
	var effective_catches := catch_count / 5.0 if is_float else float(catch_count)
	var score: float
	if catch_count > 0:
		score = 0.66 + 0.08 * minf(3.0, effective_catches) + (0.12 if caught_specimen else 0.0)
	else:
		score = 0.5 if today.season_index == 3 else 0.44
	score += value_effect
	state.reputation = maxf(0.0, minf(100.0, state.reputation + (score - 0.44 - state.reputation / 250.0) * 1.5))
	if catch_count == 0:
		sim.current_year_stats().blanks += 1
	var best_fish: Fish = sim.fish_rules.find_fish(best_catch.fish_id) if catch_count > 0 and best_catch.fish_id >= 0 else null
	var best_species: String = GameDefs.SPECIES[best_catch.species].name.to_lower() if catch_count > 0 else ""
	var stars := maxi(1 if catch_count > 0 else 2, mini(5, JsCompat.round_to_int(1.0 + (score - 0.2) * 5.5)))
	var random := SeededRandom.new(state.map_seed + angler.id * 31)
	var best_weight := TextFormat.weight(best_lb)
	var first_line: String
	if is_float:
		if catch_count > 0:
			if caught_specimen:
				first_line = random.pick(["A specimen %s on the float, %s! Made my year." % [best_species, best_weight], "Specimen %s at %s on the stick float. Magic." % [best_species, best_weight]])
			elif catch_count >= 15:
				first_line = random.pick(["%d fish on the float, best a %s %s. Never stopped." % [catch_count, best_weight, best_species], "Bagged up. %d fish, the float kept going under all day." % catch_count])
			elif catch_count >= 5:
				first_line = random.pick(["%d fish on the float, best a %s %s. Nice day." % [catch_count, best_weight, best_species], "Steady day on the stick float, %d fish." % catch_count])
			else:
				first_line = random.pick(["Only %d on the float, best a %s %s. Slow going." % [catch_count, best_weight, best_species], "Hard work. %d fish all day." % catch_count])
		else:
			first_line = random.pick(["Never saw the float go under.", "Fed all day and not a single bite.", "Blanked on the float. Where are the silvers?"])
	elif catch_count > 0:
		if best_fish != null and best_fish.name != "":
			first_line = random.pick(["Had %s at %s! What a fish." % [best_fish.name, best_weight], "Banked %s, a %s %s. Buzzing." % [best_fish.name, best_weight, best_species]])
		elif caught_specimen:
			first_line = random.pick(["A %s %s! Specimen of a lifetime." % [best_weight, best_species], "Specimen %s at %s. Made my year." % [best_species, best_weight]])
		elif catch_count >= 3:
			first_line = random.pick(["%d fish, best a %s %s. Brilliant session." % [catch_count, best_weight, best_species], "Kept the alarms going. %d fish." % catch_count])
		else:
			first_line = random.pick(["%s fish, best a %s %s. Lovely few days." % ["One" if catch_count == 1 else "Two", best_weight, best_species], "Banked a %s %s. Happy with that." % [best_weight, best_species]])
	elif today.season_index == 3:
		first_line = random.pick(["Blanked, but it is winter. Nice quiet spot.", "Tough going in the cold."])
	else:
		first_line = random.pick(["Blanked. The fish just were not having it.", "Not a bleep all session.", "Nothing for me this time."])
	var second_line := ""
	if value < 0.85:
		second_line = random.pick(["Bit pricey for what it is.", "Tickets are steep."])
	elif value >= 1.5:
		second_line = random.pick(["Bargain ticket, will be back.", "Can't believe how cheap it is."])
	elif value >= 1.1:
		second_line = random.pick(["Great value ticket.", "Cheap for the quality."])
	var review := Review.new()
	review.angler_name = angler.name
	review.stars = stars
	review.text = (first_line + " " + second_line).strip_edges()
	review.day = state.day
	review.peg = angler.peg
	_add_review(review)
	events.append({"type": "angler_left", "angler": angler, "catch_count": catch_count, "best_lb": best_lb})
