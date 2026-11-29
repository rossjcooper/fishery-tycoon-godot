class_name JsCompat
extends RefCounted
## Helpers that copy JavaScript's number behaviour exactly. GDScript and
## JavaScript disagree in a few small places (rounding halves, toFixed, sort
## order of equal items), and the parity test needs the two sims to match
## number for number, so the simulation uses these instead of the built-ins.


## Math.round(): halves always round up, so -2.5 becomes -2 (Godot's round() gives -3).
static func round_half_up(value: float) -> float:
	var whole := floorf(value)
	return whole + 1.0 if value - whole >= 0.5 else whole


## Math.round() as an int.
static func round_to_int(value: float) -> int:
	return int(round_half_up(value))


## +value.toFixed(places): rounds to a number of decimal places and returns a
## float. printf-style formatting rounds exact ties to even (0.125 -> 0.12) but
## JavaScript rounds them up (0.125 -> 0.13), so ties are handled by hand.
static func round_to_places(value: float, places: int) -> float:
	var is_negative := value < 0.0
	var magnitude := absf(value)
	var digits := int(to_fixed(magnitude, places).replace(".", ""))
	var doubled := magnitude * pow(2.0, places + 1)
	if doubled == floorf(doubled):
		# The value is a whole number of 1/(2^(places+1)), so this product is exact.
		var in_tenths_of_last_place := doubled * pow(5.0, places + 1)
		if fmod(in_tenths_of_last_place, 10.0) == 5.0:
			digits = int(in_tenths_of_last_place) / 10 + 1
	var rounded := float(digits) / pow(10.0, places)
	return -rounded if is_negative else rounded


## value.toFixed(places) as text, for messages.
static func to_fixed(value: float, places: int) -> String:
	return ("%." + str(places) + "f") % value


## Math.hypot(x, y), using V8's own method so the results match to the last bit.
static func hypot(x: float, y: float) -> float:
	var abs_x := absf(x)
	var abs_y := absf(y)
	var largest := maxf(abs_x, abs_y)
	if largest == 0.0:
		return 0.0
	var total := 0.0
	var compensation := 0.0
	for part in [abs_x / largest, abs_y / largest]:
		var summand: float = part * part - compensation
		var preliminary := total + summand
		compensation = (preliminary - total) - summand
		total = preliminary
	return sqrt(total) * largest


## Array.sort(compare) from JavaScript: a stable sort (equal items keep their
## order), which Godot's sort_custom() doesn't promise. compare(a, b) returns a
## negative number if a comes first, positive if b comes first, 0 if equal.
## Sorts the array in place.
static func stable_sort(items: Array, compare: Callable) -> void:
	var with_positions: Array = []
	for i in items.size():
		with_positions.append([items[i], i])
	with_positions.sort_custom(func(first: Array, second: Array) -> bool:
		var order: float = compare.call(first[0], second[0])
		if order != 0.0:
			return order < 0.0
		return first[1] < second[1])
	for i in items.size():
		items[i] = with_positions[i][0]
