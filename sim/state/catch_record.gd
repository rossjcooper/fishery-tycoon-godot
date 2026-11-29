class_name CatchRecord
extends RefCounted
## One fish caught: used for the lake records, top 10 and the catch log.

var fish_id: int = -1                 ## -1 when it came from a shoal.
var species: String
var fish_name: String = ""
var variety: String = ""
var weight_lb: float
var angler_name: String
var day: int
var peg: int
var capture_count: int = 1            ## How many times this fish has been caught.
