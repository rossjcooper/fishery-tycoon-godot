class_name PoachingRaid
extends RefCounted
## A poacher on the bank. Tap them before until_hour or they take fish.

var tile := Vector2i.ZERO
var start_hour: int
var until_hour: int
