class_name FishShoal
extends RefCounted
## A group of small fish of one species, tracked as a count and an average weight
## (fry, roach, rudd...). Fish are promoted to individuals once they grow big enough.

var id: int
var species: String
var count: int
var weight_lb: float                  ## Average weight of one fish.
var potential_lb: float
var age_years: float
var source: String
var has_prey := false
## What the player last saw: {"day", "count", "weight_lb"}. Empty if never seen.
var sighting: Dictionary = {}


func is_seen() -> bool:
	return not sighting.is_empty()
