class_name Swim
extends RefCounted
## A fishing platform on the bank, numbered by peg.

var tile := Vector2i.ZERO
var peg: int


func _init(at_tile: Vector2i = Vector2i.ZERO, peg_number: int = 0) -> void:
	tile = at_tile
	peg = peg_number
