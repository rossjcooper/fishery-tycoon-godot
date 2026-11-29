class_name WaterState
extends RefCounted

var oxygen := 8.5                     ## Dissolved oxygen, mg/L.
var algae := 0.2                      ## 0.08 to 1.
var oxygen_history: Array[float] = [] ## Last 48 hourly readings.
var daily_low := 8.5                  ## Lowest oxygen since the start of the day.
var alert_level := 0                  ## 0 fine, 1 falling, 2 low.
var died_overnight: Array = []        ## {name, weight_lb} of fish lost to low oxygen, reported at 9am.
