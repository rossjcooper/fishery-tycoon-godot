class_name Fish
extends RefCounted
## One individual fish of any species. Small fish live in FishShoal groups instead,
## and become a Fish once they reach their species' track weight.
## The true weight drives the simulation; the player only knows the last sighting.

var id: int
var species: String = "carp"
var variety: String = ""              ## Carp only: common, mirror, linear, leather, fully or ghost.
var name: String = ""                 ## Empty until it's seen at its naming weight.
var has_custom_name := false          ## The player renamed it.
var sex: String = "F"
var age_years: float
var weight_lb: float
var potential_lb: float               ## Roughly the weight it can grow to.
var health: float = 1.0               ## 0 to 1.
var wariness: float = 0.0             ## 0 to 0.85; rises when caught or netted, so it bites less.
var has_prey := false                 ## Predators: found something to eat today.
var stocked_day: int
var source: String                    ## "Came with the lake", "Fish farm (...)", "Born in the lake".
var weight_history: Array = []        ## True weight every 10 days: [day, lb] pairs.
var captures: Array = []              ## {day, weight_lb, angler_name, peg}

# What the player knows. A fish with no sighting is unknown to them.
var sighting_day: int = -1
var sighting_lb: float = 0.0
var sighting_method: String = ""      ## "net", "catch" or "stocked"
var sighting_health: float = 0.0
var sightings: Array = []             ## [day, lb] pairs; drives the weight graph.


func is_seen() -> bool:
	return sighting_day >= 0


func species_info() -> Dictionary:
	return GameDefs.SPECIES[species]
