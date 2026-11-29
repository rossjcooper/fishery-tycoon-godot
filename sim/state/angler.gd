class_name Angler
extends RefCounted
## An angler fishing on the bank right now.

var id: int
var name: String
var peg: int
var ticket_type: String
var style: String = "carp"
var skill: float
var colour_hue: int
var fee: int
var value_for_money: float = 1.0
var arrive_hour: int                  ## Absolute hour (day * 24 + hour).
var leave_hour: int
var catches: Array = []               ## {fish_id (-1 for a shoal fish), species, weight_lb}
