class_name HourSpan
extends RefCounted
## A span of absolute hours (day * 24 + hour), from_hour inclusive, until_hour exclusive.

var from_hour: int
var until_hour: int


func _init(start: int = 0, end: int = 0) -> void:
	from_hour = start
	until_hour = end
