class_name LakeCamera
extends Camera2D
## The map camera: drag to pan, pinch or mouse wheel to zoom (towards your fingers or
## the pointer), and a trackpad's pinch and two-finger scroll on a laptop.
## Same limits as the web game: zoom 0.4x to 2.6x, and the centre stays over the map.
##
## Godot input notes: _unhandled_input only gets events no button or other UI used.
## On a phone, one finger also arrives as a mouse (Godot's "emulate mouse from touch"
## setting), so dragging is handled once, from mouse events. Pinching needs the real
## touch events, so those are tracked by finger index.

signal tapped(world_position: Vector2)   ## A short tap that wasn't a drag.

const MIN_ZOOM := 0.4
const MAX_ZOOM := 2.6
const DRAG_THRESHOLD := 6.0              ## Screen pixels before a press counts as a drag.

var _touch_positions: Dictionary = {}    ## finger index -> screen position
var _pinch_start_distance := 0.0
var _pinch_start_zoom := 1.0
var _is_mouse_down := false
var _press_position := Vector2.ZERO
var _has_dragged := false
var _pan: Tween


func _ready() -> void:
	make_current()
	centre_on_lake()


## Starts over the middle of the lake, zoomed so most of it fits (centre() in the web game).
func centre_on_lake() -> void:
	position = LakeGeometry.grid_to_world(13.5, 12.5) - Vector2(0, 10)
	var screen := get_viewport_rect().size
	var map_size := LakeGeometry.MAP_SIZE
	var fit := minf(screen.x / (map_size * LakeGeometry.TILE_WIDTH * 0.62), (screen.y - 150.0) / (map_size * LakeGeometry.TILE_HEIGHT * 0.62))
	set_zoom_level(clampf(fit, 0.45, 1.6))


func set_zoom_level(level: float) -> void:
	var clamped := clampf(level, MIN_ZOOM, MAX_ZOOM)
	zoom = Vector2(clamped, clamped)


## Zooms while keeping the world point under screen_point in the same place on screen.
func zoom_towards(screen_point: Vector2, new_level: float) -> void:
	var before := _screen_to_world(screen_point)
	set_zoom_level(new_level)
	position += before - _screen_to_world(screen_point)
	_clamp_position()


func _screen_to_world(screen_point: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * screen_point


func _clamp_position() -> void:
	var half_width := LakeGeometry.MAP_SIZE * LakeGeometry.TILE_WIDTH / 2.0
	position.x = clampf(position.x, -half_width, half_width)
	position.y = clampf(position.y, 0.0, LakeGeometry.MAP_SIZE * LakeGeometry.TILE_HEIGHT)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventPanGesture or event is InputEventMagnifyGesture:
		_stop_panning()   # the player has taken over
	if event is InputEventScreenTouch:
		if event.pressed:
			_touch_positions[event.index] = event.position
		else:
			_touch_positions.erase(event.index)
		if _touch_positions.size() == 2:
			_start_pinch()
	elif event is InputEventScreenDrag:
		_touch_positions[event.index] = event.position
		if _touch_positions.size() == 2:
			_update_pinch()
	elif event is InputEventMouseButton:
		_handle_mouse_button(event)
	elif event is InputEventMouseMotion and _is_mouse_down and _touch_positions.size() < 2:
		if not _has_dragged and event.position.distance_to(_press_position) > DRAG_THRESHOLD:
			_has_dragged = true
		if _has_dragged:
			position -= event.relative / zoom.x
			_clamp_position()
	elif event is InputEventMagnifyGesture:   # trackpad pinch
		zoom_towards(event.position, zoom.x * event.factor)
	elif event is InputEventPanGesture:       # trackpad two-finger scroll
		position += event.delta * 8.0 / zoom.x
		_clamp_position()


func _handle_mouse_button(event: InputEventMouseButton) -> void:
	match event.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			if event.pressed:
				zoom_towards(event.position, zoom.x * 1.1)
		MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				zoom_towards(event.position, zoom.x / 1.1)
		MOUSE_BUTTON_LEFT:
			if event.pressed:
				_is_mouse_down = true
				_has_dragged = false
				_press_position = event.position
			else:
				if _is_mouse_down and not _has_dragged and _touch_positions.size() < 2:
					tapped.emit(_screen_to_world(event.position))
				_is_mouse_down = false


func _start_pinch() -> void:
	var fingers := _touch_positions.values()
	_pinch_start_distance = maxf(1.0, (fingers[0] as Vector2).distance_to(fingers[1]))
	_pinch_start_zoom = zoom.x
	_has_dragged = true   # a pinch is never a tap


func _update_pinch() -> void:
	var fingers := _touch_positions.values()
	var first: Vector2 = fingers[0]
	var second: Vector2 = fingers[1]
	zoom_towards((first + second) / 2.0, _pinch_start_zoom * first.distance_to(second) / _pinch_start_distance)


## Smoothly moves the camera to a world position (to a poacher, for example). Touching the map stops it.
func pan_to(world_position: Vector2, duration: float = 0.8) -> void:
	_stop_panning()
	_pan = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_pan.tween_property(self, "position", world_position, duration)


func _stop_panning() -> void:
	if _pan != null:
		_pan.kill()
		_pan = null
