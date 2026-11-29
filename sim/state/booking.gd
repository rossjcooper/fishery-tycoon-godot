class_name Booking
extends RefCounted
## A booking request in the inbox, an accepted booking, or a walk-in angler
## about to arrive. They share one shape, like in the web game.

var id: int
var angler_name: String
var skill: float
var colour_hue: int
var style: String = "carp"            ## "carp" or "float"
var peg: int
var day: int
var ticket_type: String               ## "day", "h24" or "h48"
var fee: int
var arrival_hour: int = 8             ## Hour of day they plan to arrive.
var value_for_money: float = 1.0      ## Fair price / ticket price when booked.
var expires_hour: int = -1            ## Requests only: absolute hour when it lapses.
var is_walk_in := false


func duplicate_booking() -> Booking:
	var copy := Booking.new()
	for property in ["id", "angler_name", "skill", "colour_hue", "style", "peg", "day", "ticket_type", "fee", "arrival_hour", "value_for_money", "expires_hour", "is_walk_in"]:
		copy.set(property, get(property))
	return copy
