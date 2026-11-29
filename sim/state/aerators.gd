class_name AeratorState
extends RefCounted

var mode := "auto"                    ## "off", "auto" or "on"
var is_running := false
var positions: Array[Vector2i] = []   ## Water tiles with an aerator.


func count() -> int:
	return positions.size()
