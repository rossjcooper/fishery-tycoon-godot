class_name SeededRandom
extends RefCounted
## Repeatable random numbers from a seed. This is the web game's rng() (the
## "mulberry32" generator) done with 32-bit integer maths, so the same seed gives
## exactly the same sequence of numbers in both versions.
##
## Usage: var random := SeededRandom.new(1234)
##        var roll := random.next_float()   # 0.0 <= roll < 1.0

const UINT32_MASK := 0xFFFFFFFF

var _state: int


func _init(seed_value: int) -> void:
	# Same as `seed >>> 0` in JavaScript: keep the low 32 bits as an unsigned number.
	_state = seed_value & UINT32_MASK


## The next number in the sequence, from 0.0 up to (but not including) 1.0.
func next_float() -> float:
	_state = (_state + 0x6D2B79F5) & UINT32_MASK
	var mixed := _state
	mixed = _multiply_32(mixed ^ (mixed >> 15), mixed | 1)
	mixed = (mixed ^ ((mixed + _multiply_32(mixed ^ (mixed >> 7), mixed | 61)) & UINT32_MASK)) & UINT32_MASK
	return float((mixed ^ (mixed >> 14)) & UINT32_MASK) / 4294967296.0


## A whole number from 0 up to (but not including) count. Same as `r()*count|0`.
func next_index(count: int) -> int:
	return int(next_float() * count)


## A random entry from a list.
func pick(options: Array) -> Variant:
	return options[next_index(options.size())]


## Multiplies two 32-bit numbers and keeps the low 32 bits, like JavaScript's
## Math.imul. Split in two so the product never overflows a 64-bit int.
static func _multiply_32(left: int, right: int) -> int:
	var high_part := (left * (right >> 16)) & 0xFFFF
	return ((high_part << 16) + left * (right & 0xFFFF)) & UINT32_MASK
