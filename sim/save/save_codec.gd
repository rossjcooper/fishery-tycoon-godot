class_name SaveCodec
extends RefCounted
## Turns a GameState into plain data that can be written as JSON, and back.
##
## The plain data uses the web game's field names and shape, so a web save and a Godot
## save read the same way. decode() expects the newest version: run SaveMigrations first.
## JSON has one number type, so decode() turns whole numbers back into ints.
## encode_x() and decode_x() for each class sit together: change both when a field changes.


static func encode(state: GameState) -> Dictionary:
	var ledger := {}
	for season_number: int in state.ledger:
		ledger[str(season_number)] = state.ledger[season_number].duplicate()
	var year_stats := {}
	for year: int in state.year_stats:
		year_stats[str(year)] = _encode_year_stats(state.year_stats[year])
	return {
		"v": GameState.SAVE_VERSION,
		"seed": state.map_seed,
		"stockSeed": state.stock_seed,
		"day": state.day,
		"min": state.minute_of_day,
		"money": state.money,
		"speed": state.speed,
		"ledger": ledger,
		"stats": year_stats,
		"lakeName": state.lake_name,
		"swims": state.swims.map(_encode_swim),
		"aer": _encode_aerators(state.aerators),
		"fish": state.fish.map(_encode_fish),
		"shoals": state.shoals.map(_encode_shoal),
		"nextFish": state.next_fish_id,
		"nextShoal": state.next_shoal_id,
		"feed": state.feed_level,
		"unfed": state.days_unfed,
		"spawnYr": state.spawn_year,
		"lastNet": null if state.last_netted_day < 0 else state.last_netted_day,
		"closed": null if state.netting_closure == null else {"from": state.netting_closure.from_hour, "until": state.netting_closure.until_hour},
		"shut": null if state.closed_by_owner_since < 0 else {"from": state.closed_by_owner_since},
		"rep": state.reputation,
		"anglers": state.anglers.map(_encode_angler),
		"nextAngler": state.next_angler_id,
		"records": _encode_records(state.records),
		"prices": state.ticket_prices.duplicate(),
		"peakPct": state.peak_percent,
		"bookings": state.bookings.map(_encode_booking),
		"requests": state.requests.map(_encode_booking),
		"reviews": state.reviews.map(_encode_review),
		"inbox": state.inbox.map(_encode_message),
		"nextMsg": state.next_message_id,
		"autoAccept": state.has_receptionist,
		"water": _encode_water(state.water),
		"fence": state.fence.duplicate(),
		"otter": {"state": state.otter.stage, "seg": state.otter.fence_section, "quiet": state.otter.quiet_nights},
		"sec": state.security.duplicate(),
		"poachWarn": state.poach_warning_day,
		"incidents": state.incidents.map(_encode_incident),
		"raid": null if state.raid == null else {"x": state.raid.tile.x, "y": state.raid.tile.y, "start": state.raid.start_hour, "until": state.raid.until_hour},
		"snow": state.snow_cover,
	}


static func decode(save: Dictionary) -> GameState:
	var state := GameState.new()
	state.map_seed = int(save.seed)
	state.stock_seed = int(_value(save, "stockSeed", save.seed))
	state.day = int(save.day)
	state.minute_of_day = float(save.min)
	state.money = float(save.money)
	state.speed = int(_value(save, "speed", 1))
	for season_number: String in save.ledger:
		state.ledger[int(season_number)] = save.ledger[season_number].duplicate()
	for year: String in _value(save, "stats", {}):
		state.year_stats[int(year)] = _decode_year_stats(save.stats[year])
	state.lake_name = _value(save, "lakeName", "")
	# assign() copies an ordinary array into a typed one (Array[Swim] and so on).
	state.swims.assign(save.swims.map(_decode_swim))
	state.aerators = _decode_aerators(save.aer)
	state.fish.assign(save.fish.map(_decode_fish))
	state.shoals.assign(save.shoals.map(_decode_shoal))
	state.next_fish_id = int(save.nextFish)
	state.next_shoal_id = int(save.nextShoal)
	state.feed_level = int(_value(save, "feed", 1))
	state.days_unfed = int(_value(save, "unfed", 0))
	state.spawn_year = int(_value(save, "spawnYr", 0))
	state.last_netted_day = int(_value(save, "lastNet", -1))
	if save.get("closed") != null:
		state.netting_closure = HourSpan.new(int(save.closed.from), int(save.closed.until))
	if save.get("shut") != null:
		state.closed_by_owner_since = int(save.shut.from)
	state.reputation = float(_value(save, "rep", 30.0))
	state.anglers.assign(_value(save, "anglers", []).map(_decode_angler))
	state.next_angler_id = int(_value(save, "nextAngler", 1))
	state.records = _decode_records(save.records)
	for ticket_type: String in save.prices:
		state.ticket_prices[ticket_type] = int(save.prices[ticket_type])
	state.peak_percent = float(save.peakPct)
	state.bookings.assign(save.bookings.map(_decode_booking))
	state.requests.assign(save.requests.map(_decode_booking))
	state.reviews.assign(save.reviews.map(_decode_review))
	state.inbox.assign(save.inbox.map(_decode_message))
	state.next_message_id = int(save.nextMsg)
	state.has_receptionist = save.autoAccept
	state.water = _decode_water(save.water)
	for condition: float in save.fence:
		state.fence.append(condition)
	state.otter.stage = save.otter.state
	state.otter.fence_section = int(save.otter.seg)
	state.otter.quiet_nights = int(save.otter.quiet)
	for item: String in save.sec:
		state.security[item] = save.sec[item]
	state.poach_warning_day = int(save.poachWarn)
	state.incidents.assign(save.incidents.map(_decode_incident))
	if save.get("raid") != null:
		state.raid = PoachingRaid.new()
		state.raid.tile = _decode_cell(save.raid)
		state.raid.start_hour = int(save.raid.start)
		state.raid.until_hour = int(save.raid.until)
	state.snow_cover = float(_value(save, "snow", 0.0))
	return state


# --- Building ----------------------------------------------------------------------------

static func _encode_swim(swim: Swim) -> Dictionary:
	return {"x": swim.tile.x, "y": swim.tile.y, "peg": swim.peg}


static func _decode_swim(data: Dictionary) -> Swim:
	return Swim.new(_decode_cell(data), int(data.peg))


static func _encode_aerators(aerators: AeratorState) -> Dictionary:
	return {"mode": aerators.mode, "on": aerators.is_running, "pos": aerators.positions.map(_encode_cell)}


static func _decode_aerators(data: Dictionary) -> AeratorState:
	var aerators := AeratorState.new()
	aerators.mode = data.mode
	aerators.is_running = data.on
	aerators.positions.assign(data.pos.map(_decode_cell))
	return aerators


# --- Fish --------------------------------------------------------------------------------

static func _encode_fish(fish: Fish) -> Dictionary:
	var data := {
		"id": fish.id, "sp": fish.species, "name": fish.name, "custom": fish.has_custom_name,
		"sex": fish.sex, "age": fish.age_years, "lb": fish.weight_lb, "pot": fish.potential_lb,
		"health": fish.health, "wary": fish.wariness, "prey": fish.has_prey,
		"stocked": fish.stocked_day, "src": fish.source,
		"hist": fish.weight_history.duplicate(true),
		"caps": fish.captures.map(_encode_capture),
	}
	if fish.variety != "":
		data["var"] = fish.variety
	if fish.is_seen():
		data.seen = [fish.sighting_day, fish.sighting_lb]
		data.how = fish.sighting_method
		data.seenHp = fish.sighting_health
		data.obs = fish.sightings.duplicate(true)
	return data


static func _decode_fish(data: Dictionary) -> Fish:
	var fish := Fish.new()
	fish.id = int(data.id)
	fish.species = data.sp
	fish.variety = _value(data, "var", "")
	fish.name = _value(data, "name", "")
	fish.has_custom_name = _value(data, "custom", false)
	fish.sex = data.sex
	fish.age_years = float(data.age)
	fish.weight_lb = float(data.lb)
	fish.potential_lb = float(data.pot)
	fish.health = float(data.health)
	fish.wariness = float(_value(data, "wary", 0.0))
	fish.has_prey = _value(data, "prey", false)
	fish.stocked_day = int(data.stocked)
	fish.source = _value(data, "src", "")
	fish.weight_history = _value(data, "hist", []).map(_decode_weighing)
	fish.captures = _value(data, "caps", []).map(_decode_capture)
	if data.get("seen") != null:
		fish.sighting_day = int(data.seen[0])
		fish.sighting_lb = float(data.seen[1])
		fish.sighting_method = _value(data, "how", "net")
		fish.sighting_health = float(_value(data, "seenHp", fish.health))
		fish.sightings = _value(data, "obs", []).map(_decode_weighing)
	return fish


## A [day, lb] pair.
static func _decode_weighing(data: Array) -> Array:
	return [int(data[0]), float(data[1])]


static func _encode_capture(capture: Dictionary) -> Dictionary:
	return {"day": capture.day, "lb": capture.weight_lb, "angler": capture.angler_name, "peg": capture.peg}


static func _decode_capture(data: Dictionary) -> Dictionary:
	return {"day": int(data.day), "weight_lb": float(data.lb), "angler_name": data.angler, "peg": int(data.peg)}


static func _encode_shoal(shoal: FishShoal) -> Dictionary:
	var seen: Variant = null
	if shoal.is_seen():
		seen = {"day": shoal.sighting.day, "n": shoal.sighting.count, "lb": shoal.sighting.weight_lb}
	return {
		"id": shoal.id, "sp": shoal.species, "n": shoal.count, "lb": shoal.weight_lb, "pot": shoal.potential_lb,
		"age": shoal.age_years, "src": shoal.source, "prey": shoal.has_prey, "seen": seen,
	}


static func _decode_shoal(data: Dictionary) -> FishShoal:
	var shoal := FishShoal.new()
	shoal.id = int(data.id)
	shoal.species = data.sp
	shoal.count = int(data.n)
	shoal.weight_lb = float(data.lb)
	shoal.potential_lb = float(data.pot)
	shoal.age_years = float(data.age)
	shoal.source = _value(data, "src", "")
	shoal.has_prey = _value(data, "prey", false)
	if data.get("seen") != null:
		shoal.sighting = {"day": int(data.seen.day), "count": int(data.seen.n), "weight_lb": float(data.seen.lb)}
	return shoal


# --- Anglers and records -------------------------------------------------------------------

static func _encode_angler(angler: Angler) -> Dictionary:
	return {
		"id": angler.id, "name": angler.name, "peg": angler.peg, "type": angler.ticket_type, "st": angler.style,
		"skill": angler.skill, "col": angler.colour_hue, "fee": angler.fee, "value": angler.value_for_money,
		"arrive": angler.arrive_hour, "leave": angler.leave_hour,
		"catches": angler.catches.map(_encode_catch),
	}


static func _decode_angler(data: Dictionary) -> Angler:
	var angler := Angler.new()
	angler.id = int(data.id)
	angler.name = data.name
	angler.peg = int(data.peg)
	angler.ticket_type = data.type
	angler.style = _value(data, "st", "carp")
	angler.skill = float(data.skill)
	angler.colour_hue = int(data.col)
	angler.fee = int(data.fee)
	angler.value_for_money = float(_value(data, "value", 1.0))
	angler.arrive_hour = int(data.arrive)
	angler.leave_hour = int(data.leave)
	angler.catches = _value(data, "catches", []).map(_decode_catch)
	return angler


static func _encode_catch(caught: Dictionary) -> Dictionary:
	return {"fid": _encode_fish_id(caught.fish_id), "sp": caught.species, "lb": caught.weight_lb}


static func _decode_catch(data: Dictionary) -> Dictionary:
	return {"fish_id": int(_value(data, "fid", -1)), "species": _value(data, "sp", "carp"), "weight_lb": float(data.lb)}


static func _encode_records(records: LakeRecords) -> Dictionary:
	var by_species := {}
	for species: String in records.by_species:
		by_species[species] = _encode_record(records.by_species[species])
	var by_variety := {}
	for variety: String in records.by_variety:
		by_variety[variety] = _encode_record(records.by_variety[variety])
	return {
		"big": null if records.biggest == null else _encode_record(records.biggest),
		"sp": by_species, "vars": by_variety,
		"top": records.top_catches.map(_encode_record),
		"log": records.catch_log.map(_encode_record),
	}


static func _decode_records(data: Dictionary) -> LakeRecords:
	var records := LakeRecords.new()
	if data.get("big") != null:
		records.biggest = _decode_record(data.big)
	for species: String in _value(data, "sp", {}):
		records.by_species[species] = _decode_record(data.sp[species])
	for variety: String in _value(data, "vars", {}):
		records.by_variety[variety] = _decode_record(data.vars[variety])
	records.top_catches.assign(_value(data, "top", []).map(_decode_record))
	records.catch_log.assign(_value(data, "log", []).map(_decode_record))
	return records


static func _encode_record(record: CatchRecord) -> Dictionary:
	return {
		"fid": _encode_fish_id(record.fish_id), "sp": record.species, "name": record.fish_name,
		"var": null if record.variety == "" else record.variety, "lb": record.weight_lb,
		"angler": record.angler_name, "day": record.day, "peg": record.peg, "n": record.capture_count,
	}


static func _decode_record(data: Dictionary) -> CatchRecord:
	var record := CatchRecord.new()
	record.fish_id = int(_value(data, "fid", -1))
	record.species = _value(data, "sp", "carp")
	record.fish_name = _value(data, "name", "")
	record.variety = _value(data, "var", "")
	record.weight_lb = float(data.lb)
	record.angler_name = data.angler
	record.day = int(data.day)
	record.peg = int(data.peg)
	record.capture_count = int(_value(data, "n", 1))
	return record


## Shoal fish have no id: -1 in the sim, null in saves.
static func _encode_fish_id(fish_id: int) -> Variant:
	return null if fish_id < 0 else fish_id


# --- Business --------------------------------------------------------------------------------

static func _encode_booking(booking: Booking) -> Dictionary:
	var data := {
		"id": booking.id, "name": booking.angler_name, "skill": booking.skill, "col": booking.colour_hue,
		"st": booking.style, "peg": booking.peg, "day": booking.day, "type": booking.ticket_type,
		"fee": booking.fee, "hour": booking.arrival_hour, "value": booking.value_for_money,
	}
	if booking.expires_hour >= 0:
		data.expires = booking.expires_hour
	if booking.is_walk_in:
		data.walkin = true
	return data


static func _decode_booking(data: Dictionary) -> Booking:
	var booking := Booking.new()
	booking.id = int(data.id)
	booking.angler_name = data.name
	booking.skill = float(data.skill)
	booking.colour_hue = int(data.col)
	booking.style = _value(data, "st", "carp")
	booking.peg = int(data.peg)
	booking.day = int(data.day)
	booking.ticket_type = data.type
	booking.fee = int(data.fee)
	booking.arrival_hour = int(_value(data, "hour", 8))
	booking.value_for_money = float(_value(data, "value", 1.0))
	booking.expires_hour = int(_value(data, "expires", -1))
	booking.is_walk_in = _value(data, "walkin", false)
	return booking


static func _encode_review(review: Review) -> Dictionary:
	return {"name": review.angler_name, "stars": review.stars, "text": review.text, "day": review.day, "peg": review.peg, "missed": review.was_missed_request}


static func _decode_review(data: Dictionary) -> Review:
	var review := Review.new()
	review.angler_name = data.name
	review.stars = int(data.stars)
	review.text = data.text
	review.day = int(data.day)
	review.peg = int(data.peg)
	review.was_missed_request = _value(data, "missed", false)
	return review


static func _encode_message(message: InboxMessage) -> Dictionary:
	return {"id": message.id, "text": message.text, "kind": message.kind, "day": message.day, "min": message.minute, "read": message.is_read}


static func _decode_message(data: Dictionary) -> InboxMessage:
	var message := InboxMessage.new()
	message.id = int(data.id)
	message.text = data.text
	message.kind = _value(data, "kind", "info")
	message.day = int(data.day)
	message.minute = float(_value(data, "min", 0.0))
	message.is_read = _value(data, "read", false)
	return message


static func _encode_year_stats(stats: YearStats) -> Dictionary:
	return {
		"catches": stats.catches, "sessions": stats.sessions, "blanks": stats.blanks, "income": stats.income,
		"noshows": stats.no_shows, "cancels": stats.cancellations, "missed": stats.missed_requests,
		"bySp": stats.catches_by_species.duplicate(),
	}


static func _decode_year_stats(data: Dictionary) -> YearStats:
	var stats := YearStats.new()
	stats.catches = int(_value(data, "catches", 0))
	stats.sessions = int(_value(data, "sessions", 0))
	stats.blanks = int(_value(data, "blanks", 0))
	stats.income = float(_value(data, "income", 0.0))
	stats.no_shows = int(_value(data, "noshows", 0))
	stats.cancellations = int(_value(data, "cancels", 0))
	stats.missed_requests = int(_value(data, "missed", 0))
	for species: String in _value(data, "bySp", {}):
		stats.catches_by_species[species] = int(data.bySp[species])
	return stats


# --- The lake ----------------------------------------------------------------------------------

static func _encode_water(water: WaterState) -> Dictionary:
	return {
		"do": water.oxygen, "algae": water.algae, "hist": water.oxygen_history.duplicate(),
		"low": water.daily_low, "alert": water.alert_level,
		"dead": water.died_overnight.map(func(loss: Dictionary) -> Dictionary: return {"name": loss.name, "lb": loss.weight_lb}),
	}


static func _decode_water(data: Dictionary) -> WaterState:
	var water := WaterState.new()
	water.oxygen = float(data.do)
	water.algae = float(data.algae)
	for reading: float in _value(data, "hist", []):
		water.oxygen_history.append(reading)
	water.daily_low = float(data.low)
	water.alert_level = int(_value(data, "alert", 0))
	for loss: Dictionary in _value(data, "dead", []):
		water.died_overnight.append({"name": loss.name, "weight_lb": float(loss.lb)})
	return water


static func _encode_incident(incident: Incident) -> Dictionary:
	return {"text": incident.text, "kind": incident.kind, "day": incident.day}


static func _decode_incident(data: Dictionary) -> Incident:
	var incident := Incident.new()
	incident.text = data.text
	incident.kind = data.kind
	incident.day = int(data.day)
	return incident


static func _encode_cell(cell: Vector2i) -> Dictionary:
	return {"x": cell.x, "y": cell.y}


static func _decode_cell(data: Dictionary) -> Vector2i:
	return Vector2i(int(data.x), int(data.y))


## A field that may be missing or null in older saves.
static func _value(data: Dictionary, key: String, default_value: Variant) -> Variant:
	var value: Variant = data.get(key)
	return default_value if value == null else value
