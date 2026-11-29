class_name ScriptedRandom
extends SeededRandom
## A SeededRandom that hands out some fixed numbers first. The debug menu uses
## it to force an outcome, for example an otter kill on the next night.

var _queued_values: Array[float] = []


func _init(queued_values: Array[float]) -> void:
	super(randi())
	_queued_values = queued_values.duplicate()


func next_float() -> float:
	if not _queued_values.is_empty():
		return _queued_values.pop_front()
	return randf()
