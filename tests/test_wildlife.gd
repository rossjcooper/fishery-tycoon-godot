extends SceneTree
## Tests for the birds, the otter and poachers. Run from the project folder:
##   godot --headless --script res://tests/test_wildlife.gd
## Prints each test and exits with code 1 if any fail.
## (Scripts that use an autoload by name, such as LakeBird, can't be named here as types:
## a --script run compiles this file before the autoloads exist.)

const SWIMMING := 1   ## LakeBird.State.SWIMMING

var _failures := 0
var _game: Node
var _main: Node
var _view: Node2D
var _camera: Camera2D


func _initialize() -> void:
	await process_frame
	_game = root.get_node("Game")
	_game.set_process(false)   # The tests move time themselves.
	_game.save_path = "user://no_such_folder/never_saved.json"   # never the player's save
	_game.simulation.new_game(1)
	_main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(_main)
	_main.get_node("Hud/TitleScreen").close()
	_game.autosave_enabled = false
	_view = _main.get_node("LakeView")
	_camera = _main.get_node("LakeCamera")
	_game.simulation.set_date(1, 1, 10, 12)
	await process_frame
	_view.birds.set_process(false)   # moved by the tests
	_view.otter.set_process(false)
	_test_flocks()
	_test_visiting_birds()
	_test_flying_over()
	_test_bird_sprites()
	_test_otter()
	await _test_poacher()
	_test_security()
	print("All tests passed" if _failures == 0 else "%d FAILED" % _failures)
	quit(0 if _failures == 0 else 1)


func _clear_birds() -> void:
	_view.birds.start_lake()


func _test_flocks() -> void:
	var birds: Node2D = _view.birds
	_clear_birds()
	birds._seconds_to_next = 0.05
	birds.move_birds(0.1)
	_check("birds come by day", birds.birds.size() >= 1 and birds.birds.size() <= 4)
	_check("then not for 25 to 70 seconds", birds._seconds_to_next >= 25.0 and birds._seconds_to_next <= 70.0)
	_clear_birds()
	_game.simulation.state.minute_of_day = 22.0 * 60.0
	birds._seconds_to_next = 0.05
	birds.move_birds(0.1)
	_check("but not at night", birds.birds.is_empty())
	_game.simulation.state.minute_of_day = 720.0
	for attempt in 30:
		birds.add_flock()
	var swans: Array = birds.birds.filter(func(bird: RefCounted) -> bool: return bird.is_swan)
	_check("swans and ducks", not swans.is_empty() and swans.size() < birds.birds.size())
	var count: int = birds.birds.size()
	birds._seconds_to_next = 0.05
	birds.move_birds(0.1)
	_check("no more than enough", birds.birds.size() == count)
	var off_water: Array = birds.birds.filter(func(bird: RefCounted) -> bool: return bird.will_land and not birds._is_water(bird.target))
	_check("they only land on water", off_water.is_empty())


func _test_visiting_birds() -> void:
	var birds: Node2D = _view.birds
	_clear_birds()
	while birds.birds.is_empty() or not birds.birds[0].will_land:
		_clear_birds()
		birds.add_flock()
	var bird: RefCounted = birds.birds[0]
	bird.seconds_to_stay = 5.0
	_view.leaps.clear()
	birds._seconds_to_next = 9999.0
	var highest_near_lake := 0.0
	for step in 400:
		if bird.state == SWIMMING:
			break
		bird.move(0.05, true)
	_check("it lands", bird.state == SWIMMING and bird.height == 0.0 and birds._is_water(bird.position))
	_check("with a splash", _view.leaps._drops.size() == (8 if bird.is_swan else 4))
	for step in 40:
		bird.move(0.1, true)
	_check("swims about for a while", bird.state == SWIMMING and birds._is_water(bird.position))
	for step in 400:
		if bird.is_gone:
			break
		bird.move(0.1, true)
		highest_near_lake = maxf(highest_near_lake, bird.height)
	_check("and flies away", bird.is_gone and highest_near_lake >= bird.cruising_height * 0.8)
	birds.move_birds(0.0)
	_check("and is tidied up", not birds.birds.has(bird))
	# Dusk sends them off whatever time they'd meant to stay.
	_clear_birds()
	birds.add_flock()
	bird = birds.birds[0]
	bird.state = SWIMMING
	bird.seconds_to_stay = 999.0
	bird.move(0.1, false)
	_check("they leave at dusk", bird.state != SWIMMING)
	_game.speed = 0
	var before: Vector2 = bird.position
	birds._process(0.1)
	_check("they stop when the game's paused", bird.position == before)
	_game.speed = 1


func _test_flying_over() -> void:
	var birds: Node2D = _view.birds
	_clear_birds()
	for attempt in 20:
		birds.add_flock()
	for bird: RefCounted in birds.birds:
		bird.will_land = false
	birds._seconds_to_next = 9999.0
	for bird: RefCounted in birds.birds:
		bird.target = birds.LAKE_CENTRE * 2.0 - bird.position
	for step in 600:
		birds.move_birds(0.1)
	_check("birds flying over are soon gone", birds.birds.is_empty(), str(birds.birds.size()))


func _test_bird_sprites() -> void:
	var birds: Node2D = _view.birds
	_clear_birds()
	birds.add_flock()
	var bird: RefCounted = birds.birds[0]
	bird.show(0.0)
	_check("flying birds are in the air with a shadow", bird.flying_sprite.visible and bird.shadow_sprite.visible and not bird.swimming_sprite.visible and bird.shadow_sprite.position.y > bird.flying_sprite.position.y)
	bird.state = SWIMMING
	bird.heading = PI
	bird.show(0.0)
	_check("swimming birds are on the water, facing the way they swim", bird.swimming_sprite.visible and not bird.flying_sprite.visible and bird.swimming_sprite.scale.x < 0.0)
	bird.heading = 0.0
	bird.show(0.0)
	_check("either way", bird.swimming_sprite.scale.x > 0.0)
	var script: GDScript = load("res://scenes/lake/lake_bird.gd")
	_check("wing frames", script.wing_frame(0.0) == 0 and script.wing_frame(PI) == 4 and script.wing_frame(TAU) == 0 and script.wing_frame(-0.8) == 7)
	_clear_birds()


func _test_otter() -> void:
	var otter: Node2D = _view.otter
	var state: GameState = _game.simulation.state
	state.fence.fill(100.0)
	state.otter.stage = "none"
	state.minute_of_day = 23.0 * 60.0
	_check("no otter to start with", not otter.is_about())
	_game.simulation.debug_event("otter_in")
	_check("it's about at night once it can get in", otter.is_about())
	state.minute_of_day = 720.0
	_check("but not by day", not otter.is_about())
	state.minute_of_day = 23.0 * 60.0
	state.fence.fill(100.0)
	_check("nor with the fence mended", not otter.is_about())
	var furthest := 0.0
	otter.swim(0.1)
	var start: Vector2 = otter.grid_position
	for step in 300:
		otter.swim(0.1)
		furthest = maxf(furthest, otter.grid_position.distance_to(start))
	_check("it swims about", furthest > 1.0)
	state.otter.stage = "none"


func _test_poacher() -> void:
	var state: GameState = _game.simulation.state
	var poacher: Node2D = _view.poacher
	var marker := _main.get_node("PoacherMarker")
	_check("no poacher to start with", not poacher.is_tapped(Vector2.ZERO, 1.0))
	_game.simulation.debug_event("raid")
	_game.advance_time(1.0)
	await process_frame
	await process_frame
	_check("the poacher appears, with the marker", state.raid != null and poacher.visible and marker.visible)
	_check("the marker's under the HUD and over the dark", marker.layer > _main.get_node("LakeLight/GlowLayer").layer and marker.layer < _main.get_node("Hud").layer)
	await create_timer(1.0).timeout
	var bank := LakeGeometry.grid_to_world_on_land(state.raid.tile.x, state.raid.tile.y)
	_check("the camera goes there", _camera.position.is_equal_approx(bank), "%s, not %s" % [_camera.position, bank])
	var on_screen: Vector2 = _view.get_viewport().get_canvas_transform() * (poacher.feet_position() - Vector2(0, 20))
	_check("the marker's on them", marker.marker.position.distance_to(on_screen) < 1.0)
	_check("the time left counts down", poacher.share_of_time_left() > 0.5 and poacher.share_of_time_left() <= 1.0)
	state.day += 1
	_check("to nothing", poacher.share_of_time_left() == 0.0)
	state.day -= 1
	var body: Vector2 = poacher.feet_position() - Vector2(0, 12)
	_check("taps near enough count", poacher.is_tapped(body + Vector2(33, 0), 1.0) and not poacher.is_tapped(body + Vector2(35, 0), 1.0))
	_check("from further away when zoomed out", poacher.is_tapped(body + Vector2(80, 0), 0.4) and not poacher.is_tapped(body + Vector2(90, 0), 0.4))
	_camera.tapped.emit(body + Vector2(300, 0))
	_check("a tap elsewhere does nothing", state.raid != null)
	var reputation := state.reputation
	_view.pop_ups.clear()
	_camera.tapped.emit(body)
	_check("a tap chases them off", state.raid == null and state.reputation > reputation)
	_check("and says so", _main.get_node("Hud/Toast").message_label.text == "You chased the poachers off!" and _view.pop_ups.get_child(-1).text == "Chased off!")
	await process_frame
	await process_frame
	_check("and they're gone", not poacher.visible and not marker.visible)
	# Touching the map takes over from the camera's own move.
	_camera.position = Vector2.ZERO
	_camera.pan_to(Vector2(0, 400))
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	_camera._unhandled_input(press)
	var stopped_at := _camera.position
	await create_timer(0.3).timeout
	_check("touching the map stops the camera's move", _camera.position == stopped_at)


func _test_security() -> void:
	_check("no security to start with", _view.security_layer.get_child_count() == 0)
	_game.simulation.state.security.cctv = true
	_game.simulation.state.security.gate = true
	_game.simulation.state.minute_of_day = 720.0
	_view._process(0.0)
	_check("the camera and gate show once bought", _view.security_layer.get_child_count() == 2)
	_game.simulation.state.minute_of_day = 23.0 * 60.0
	_view._process(0.0)
	var lit: Array = _view.security_layer.get_children().filter(func(node: Node) -> bool: return not node.is_queued_for_deletion())
	_check("with the camera's light at night", lit.size() == 3)


func _check(what: String, passed: bool, detail: String = "") -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what if passed or detail == "" else "%s: %s" % [what, detail]])
	if not passed:
		_failures += 1
