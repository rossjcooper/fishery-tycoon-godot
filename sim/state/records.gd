class_name LakeRecords
extends RefCounted
## Lake records and the catch log.

var biggest: CatchRecord = null       ## Heaviest fish of any species.
var by_species: Dictionary = {}       ## species -> CatchRecord
var by_variety: Dictionary = {}       ## carp variety -> CatchRecord
var top_catches: Array[CatchRecord] = []   ## Heaviest 30, all species.
var catch_log: Array[CatchRecord] = []     ## Latest 40, newest first.
