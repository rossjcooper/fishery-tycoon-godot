class_name LakeConditions
extends RefCounted
## Today's growing conditions. Made by Simulation.conditions().

var water_temp: float
var temp_growth_factor: float         ## 0-1, from GameDefs.temperature_growth_factor().
var biomass_lb: float                 ## Weight of every fish in the lake.
var lb_per_acre: float
var stocking_ratio: float             ## lb per acre / carrying capacity.
var density_factor: float             ## 0.15 overcrowded to 1.15 plenty of room.
