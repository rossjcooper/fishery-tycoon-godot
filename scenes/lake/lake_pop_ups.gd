class_name LakePopUps
extends Node2D
## Makes the pop-ups over swims when things happen (see LakePopUp). Drawn above everything
## else on the map.

const POP_UP_SCENE := preload("res://scenes/lake/lake_pop_up.tscn")
const MOST_AT_ONCE := 10

## Told about each landed fish, for the rings on the water.
var ripples: LakeRipples


func _ready() -> void:
	Events.angler_arrived.connect(func(angler: Angler, fee: int) -> void:
		add_pop_up(angler.peg, LakePopUp.Kind.CASH, "%s · +£%d" % [angler.name, fee]))
	Events.angler_left.connect(func(angler: Angler, catch_count: int, _best_lb: float) -> void:
		add_pop_up(angler.peg, LakePopUp.Kind.HAPPY if catch_count > 0 else LakePopUp.Kind.SAD))
	Events.booking_not_shown_up.connect(func(booking: Booking) -> void:
		add_pop_up(booking.peg, LakePopUp.Kind.INFO, "%s didn't show" % booking.angler_name))
	Events.fish_caught.connect(_on_fish_caught)
	Events.record_broken.connect(_on_record_broken)
	Game.game_started.connect(clear)


func add_pop_up(peg: int, kind: LakePopUp.Kind, text: String = "") -> void:
	var swim := Game.simulation.swim_for_peg(peg)
	if swim != null:
		add_pop_up_at(swim.tile, kind, text)


func add_pop_up_at(cell: Vector2i, kind: LakePopUp.Kind, text: String = "") -> void:
	if get_child_count() >= MOST_AT_ONCE:
		var oldest := get_child(0)
		remove_child(oldest)
		oldest.queue_free()
	var pop_up: LakePopUp = POP_UP_SCENE.instantiate()
	pop_up.set_up(kind, text, LakeGeometry.grid_to_world_on_land(cell.x, cell.y))
	add_child(pop_up)


func clear() -> void:
	for pop_up in get_children():
		remove_child(pop_up)
		pop_up.queue_free()


func _on_fish_caught(record: CatchRecord, _angler: Angler, _fish: Fish, _is_species_record: bool, _is_first_catch: bool) -> void:
	var fish_name := record.fish_name if record.fish_name != "" else str(GameDefs.SPECIES[record.species].name)
	add_pop_up(record.peg, LakePopUp.Kind.FISH, "%s %s" % [fish_name, TextFormat.weight(record.weight_lb)])
	var swim := Game.simulation.swim_for_peg(record.peg)
	if swim != null and ripples != null:
		var where := Vector2(swim.tile) + LakeGeometry.water_direction(Game.simulation, swim.tile) * 1.6
		for ring in 3:
			ripples.add_ripple(where, ring * 0.25)


## Always follows its fish_caught, so the newest pop-up is that fish's.
func _on_record_broken(record: CatchRecord, _previous_record: CatchRecord, _fish: Fish) -> void:
	if get_child_count() > 0 and Game.simulation.swim_for_peg(record.peg) != null:
		(get_child(-1) as LakePopUp).show_as_record()
