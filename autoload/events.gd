extends Node
## Everything that happens in the game, as signals, available everywhere as `Events`
## (an autoload). A signal is Godot's version of an event: one place emits it and any
## number of others connect a function to it, for example
##   Events.fish_caught.connect(_on_fish_caught)
##
## The sim knows nothing about this. Simulation.advance() returns plain Dictionaries and
## Game passes each one to emit_event(), which turns it into the matching signal.

# Nothing in this file uses its own signals, so tell Godot not to warn about that.
@warning_ignore_start("unused_signal")

# --- The calendar ---
signal day_started
signal season_changed

# --- Fish ---
## fish is null when it came from a shoal.
signal fish_caught(record: CatchRecord, angler: Angler, fish: Fish, is_species_record: bool, is_first_catch: bool)
## A new species record of a notable size, which gets the full-screen celebration.
## Always follows a fish_caught. previous_record is null for the first of its species.
signal record_broken(record: CatchRecord, previous_record: CatchRecord, fish: Fish)
signal fish_named(fish: Fish)
signal fish_died(fish: Fish)
signal fish_spawned(carp_fry: int)
signal fish_going_hungry(days_left: int)
signal fish_starving

# --- Anglers and bookings ---
signal angler_arrived(angler: Angler, fee: int)
signal angler_left(angler: Angler, catch_count: int, best_lb: float)
signal booking_requested(request: Booking)
signal booking_accepted_by_receptionist(booking: Booking)
signal booking_request_expired(request: Booking, left_bad_review: bool)
signal booking_cancelled(booking: Booking)
signal booking_cancelled_by_closure(booking: Booking)
signal booking_not_shown_up(booking: Booking)
signal receptionist_quit

# --- The lake ---
signal lake_reopened
signal oxygen_alert(level: int)               ## 1 falling, 2 low
signal fish_died_from_low_oxygen(count: int)
signal fence_gap_opened(section: int)
signal tree_fell_on_fence(section: int)

# --- Otters and poachers ---
signal otter_prints_found
signal otter_got_in
signal otter_killed_fish(fish: Fish)
signal poacher_tip_off
signal raid_started(raid: PoachingRaid)
signal poachers_caught_by_bailiff
signal fish_poached(stolen_fish: Array)

@warning_ignore_restore("unused_signal")


## Turns one event from Simulation.advance() into its signal. Returns false if it's a
## type we don't know, which means someone added one to the sim but not here.
func emit_event(event: Dictionary) -> bool:
	match event.type:
		"day": day_started.emit()
		"season": season_changed.emit()
		"catch":
			fish_caught.emit(event.record, event.angler, event.fish, event.is_species_record, event.is_first_catch)
			if event.is_species_record and event.is_notable:
				record_broken.emit(event.record, event.previous_record, event.fish)
		"fish_named": fish_named.emit(event.fish)
		"fish_died": fish_died.emit(event.fish)
		"spawned": fish_spawned.emit(event.carp_fry)
		"hungry": fish_going_hungry.emit(event.days_left)
		"starving": fish_starving.emit()
		"angler_arrived": angler_arrived.emit(event.angler, event.fee)
		"angler_left": angler_left.emit(event.angler, event.catch_count, event.best_lb)
		"request": booking_requested.emit(event.request)
		"booked": booking_accepted_by_receptionist.emit(event.booking)
		"request_expired": booking_request_expired.emit(event.request, event.bad_review)
		"booking_cancelled": booking_cancelled.emit(event.booking)
		"closed_cancellation": booking_cancelled_by_closure.emit(event.booking)
		"no_show": booking_not_shown_up.emit(event.booking)
		"receptionist_quit": receptionist_quit.emit()
		"reopened": lake_reopened.emit()
		"oxygen_alert": oxygen_alert.emit(event.level)
		"oxygen_deaths": fish_died_from_low_oxygen.emit(event.count)
		"fence_gap": fence_gap_opened.emit(event.section)
		"tree_fell": tree_fell_on_fence.emit(event.section)
		"otter_signs": otter_prints_found.emit()
		"otter_in": otter_got_in.emit()
		"otter_kill": otter_killed_fish.emit(event.fish)
		"poacher_tip_off": poacher_tip_off.emit()
		"raid_started": raid_started.emit(event.raid)
		"poachers_caught": poachers_caught_by_bailiff.emit()
		"fish_poached": fish_poached.emit(event.taken)
		_:
			push_warning("Events has no signal for the sim event \"%s\"" % event.type)
			return false
	return true
