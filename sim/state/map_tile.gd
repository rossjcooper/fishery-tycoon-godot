class_name MapTile
extends RefCounted
## One tile of the generated lake map.

var x: int
var y: int
var terrain := "grass"                ## "water", "grass", "gravel" or "path"
var depth := 0.0                      ## Feet, water only.
var shade := 0.0                      ## Random 0-1 used for small colour variation.
var tree := ""                        ## "", "oak", "willow", "birch", "pine" or "bush"
var has_reeds := false
var has_hut := false
var is_bank := false                  ## Open grass next to water: swims can go here.
var is_island := false
var distance_from_shore := 0.0        ## Negative in the lake, positive outside it.


func cell() -> Vector2i:
	return Vector2i(x, y)
