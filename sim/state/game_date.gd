class_name GameDate
extends RefCounted
## A day broken down into year, season and weekday. Made by Simulation.date().

var year: int                         ## Starts at 1.
var day_of_year: int                  ## 0-119
var season_index: int                 ## 0 spring, 1 summer, 2 autumn, 3 winter
var season_name: String
var day_of_season: int                ## 1-30
var weekday_index: int                ## 0 Monday - 6 Sunday
var weekday_name: String
var is_weekend: bool
var calendar_day: int                 ## 0-364 on a real calendar, for temperatures.
