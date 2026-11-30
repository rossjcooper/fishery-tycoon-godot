extends Control
## A temporary text-only screen for watching the ported simulation run (Phase 1).
## It's replaced by the real map and HUD from Phase 2 on, but it shows how a screen
## talks to the Game autoload: read Game.simulation, call its methods, and listen
## to the signals in Events and Game.time_advanced.

const MAX_LOG_LINES := 60

@onready var title_label: Label = %Title
@onready var clock_label: Label = %Clock
@onready var weather_label: Label = %Weather
@onready var money_label: Label = %Money
@onready var stats_label: Label = %Stats
@onready var speed_buttons: HBoxContainer = %SpeedButtons
@onready var actions_grid: GridContainer = %Actions
@onready var event_log: RichTextLabel = %EventLog

var _log_lines: PackedStringArray = []


func _ready() -> void:
	for speed in Game.SPEEDS:
		var button := Button.new()
		button.text = "Pause" if speed == 0 else "%d×" % speed
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(80, 44)
		button.pressed.connect(func() -> void: Game.speed = speed)
		speed_buttons.add_child(button)
	_add_action("Build a swim", _on_build_swim_pressed)
	_add_action("Remove a swim", _on_remove_swim_pressed)
	_add_action("Accept requests", _on_accept_requests_pressed)
	_add_action("Net the lake", _on_net_pressed)
	_add_action("Buy carp (Singles)", func() -> void: _show_result(Game.simulation.fish_rules.buy_pack("singles"), "Stocked 5 carp"))
	_add_action("Chase poacher", _on_chase_pressed)
	_add_action("Feeding: next level", _on_feed_pressed)
	_add_action("Repair the fence", _on_repair_fence_pressed)
	_add_action("New game", func() -> void:
		Game.new_game()
		_log("New game started."))
	_connect_events()
	Game.time_advanced.connect(_refresh)
	Game.speed_changed.connect(func(_speed: int) -> void: _refresh())
	_log("Tap Build a swim a few times, then Accept requests as they come in.")
	_refresh()


func _add_action(label: String, on_pressed: Callable) -> void:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size = Vector2(170, 44)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(on_pressed)
	actions_grid.add_child(button)


func _refresh() -> void:
	var sim := Game.simulation
	var state := sim.state
	var today := sim.date()
	var weather := sim.lake_rules.weather()
	title_label.text = "%s · %s" % [sim.lake_name(), "Open" if sim.is_open() else "Closed"]
	var minutes := floori(state.minute_of_day)
	clock_label.text = "%s %d, Year %d · %s %02d:%02d" % [today.season_name, today.day_of_season, today.year, today.weekday_name, minutes / 60, minutes % 60]
	weather_label.text = "%s · air %d° · water %d°" % [weather.label, weather.air_temp, weather.water_temp]
	money_label.text = TextFormat.money(state.money)
	money_label.modulate = Color("#ff6b6b") if state.money <= 0.0 else Color.WHITE
	var lowest_fence := 100.0
	for condition in state.fence:
		lowest_fence = minf(lowest_fence, condition)
	stats_label.text = "Reputation %d/100 · Swims %d · On the bank %d\nBookings %d · Requests waiting %d\nFish you know of %d · Feeding %s\nOxygen %s mg/L · Fence at worst %d%%%s" % [
		JsCompat.round_to_int(state.reputation), state.swims.size(), state.anglers.size(),
		state.bookings.size(), state.requests.size(),
		sim.fish_rules.known_fish().size(), GameDefs.FEED_LEVELS[state.feed_level].name,
		JsCompat.to_fixed(state.water.oxygen, 1), JsCompat.round_to_int(lowest_fence),
		"\nPOACHER ON THE BANK!" if state.raid != null else ""]
	for i in speed_buttons.get_child_count():
		(speed_buttons.get_child(i) as Button).button_pressed = Game.SPEEDS[i] == Game.speed


func _connect_events() -> void:
	Events.angler_arrived.connect(func(angler: Angler, fee: int) -> void:
		_log("%s arrived at peg %d and paid %s." % [angler.name, angler.peg, TextFormat.money(fee)]))
	Events.fish_caught.connect(_on_fish_caught)
	Events.angler_left.connect(func(angler: Angler, catch_count: int, _best_lb: float) -> void:
		_log("%s went home %s." % [angler.name, "happy" if catch_count > 0 else "after a blank"]))
	Events.booking_requested.connect(func(request: Booking) -> void:
		_log("Booking request from %s for peg %d." % [request.angler_name, request.peg]))
	Events.raid_started.connect(func(_raid: PoachingRaid) -> void:
		_log("[color=#ff6b6b]A poacher is on the bank! Tap Chase poacher.[/color]"))
	# These all come with an inbox message, so show that. unbind() drops a signal's
	# arguments, because _log_latest_message doesn't take any.
	for event_signal: Signal in [Events.otter_prints_found, Events.otter_got_in, Events.poacher_tip_off, Events.receptionist_quit, Events.fish_starving]:
		event_signal.connect(_log_latest_message)
	for event_signal: Signal in [Events.fence_gap_opened, Events.tree_fell_on_fence, Events.otter_killed_fish, Events.oxygen_alert, Events.fish_poached, Events.fish_going_hungry]:
		event_signal.connect(_log_latest_message.unbind(1))


func _on_fish_caught(record: CatchRecord, _angler: Angler, _fish: Fish, is_species_record: bool, _is_first_catch: bool) -> void:
	var line := "%s caught a %s %s on peg %d." % [record.angler_name, TextFormat.weight(record.weight_lb), GameDefs.SPECIES[record.species].name.to_lower(), record.peg]
	_log("[b]New lake record![/b] " + line if is_species_record else line)


func _log_latest_message() -> void:
	if not Game.simulation.state.inbox.is_empty():
		_log(Game.simulation.state.inbox[0].text)


func _on_build_swim_pressed() -> void:
	var sim := Game.simulation
	for map_tile in sim.map_tiles:
		if sim.can_place_swim(map_tile.cell()).ok:
			var result := sim.place_swim(map_tile.cell())
			Sound.build()   # standing rule: every build plays the construction recording
			_log("Built a swim: peg %d (−%s)." % [result.peg, TextFormat.money(GameDefs.SWIM_COST)])
			_refresh()
			return
	_log("No room for another swim (or not enough money).")


func _on_remove_swim_pressed() -> void:
	var sim := Game.simulation
	for swim in sim.state.swims.duplicate():
		var result := sim.remove_swim(swim.tile)
		if result.ok:
			Sound.demolish()   # standing rule: every removal plays the fence-break recording
			_log("Removed the swim at peg %d (+%s back)." % [swim.peg, TextFormat.money(GameDefs.SWIM_COST / 2.0)])
			_refresh()
			return
	_log("No swim can be removed right now (anglers or bookings on them).")


func _on_accept_requests_pressed() -> void:
	var accepted := 0
	for request in Game.simulation.state.requests.duplicate():
		if Game.simulation.angler_rules.accept_request(request.id).ok:
			accepted += 1
	_log("Accepted %d booking request%s." % [accepted, "" if accepted == 1 else "s"])
	_refresh()


func _on_net_pressed() -> void:
	var result := Game.simulation.fish_rules.net_the_lake()
	_show_result(result, Game.simulation.state.inbox[0].text if result.ok else "")


func _on_chase_pressed() -> void:
	_log("You chased the poacher off!" if Game.simulation.threat_rules.chase_poacher() else "There's no poacher to chase.")
	_refresh()


func _on_feed_pressed() -> void:
	var state := Game.simulation.state
	state.feed_level = (state.feed_level + 1) % GameDefs.FEED_LEVELS.size()
	_log("Feeding set to %s (%s a day)." % [GameDefs.FEED_LEVELS[state.feed_level].name, TextFormat.money_with_pence(Game.simulation.fish_rules.feed_cost())])
	_refresh()


func _on_repair_fence_pressed() -> void:
	var total_cost := 0
	for section in GameDefs.FENCE_SECTIONS:
		var result := Game.simulation.lake_rules.repair_fence(section)
		if result.ok:
			total_cost += result.cost
	_log("Repaired the fence for %s." % TextFormat.money(total_cost) if total_cost > 0 else "The fence doesn't need repairs (or there's no money).")
	_refresh()


func _show_result(result: Dictionary, success_text: String) -> void:
	_log(success_text if result.ok else "Can't: %s." % result.why)
	_refresh()


func _log(line: String) -> void:
	_log_lines.append(line)
	if _log_lines.size() > MAX_LOG_LINES:
		_log_lines.remove_at(0)
	event_log.text = "\n".join(_log_lines)
	event_log.bbcode_enabled = true
