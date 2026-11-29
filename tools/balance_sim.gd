extends SceneTree
## Headless balance sim: plays years of the game with a simple policy and prints a
## line per season. The Godot port of tools/balance-sim.js from the web game, with
## the same policies and the same output, so the two can be compared directly.
##
## Run from the project folder:
##   godot --headless --script res://tools/balance_sim.gd -- [policy] [years] [stock seed]
## Policies:
##   tend     accept bookings, feed, repair the fence, chase poachers
##   stock    tend, plus net the lake on day 1 and buy 2 Singles + 2 Doubles packs
##   tendAer  tend, plus buy an aerator if there isn't one
##   accept   only accept bookings
##   neglect  nothing, and feeding switched off
##   mixed    stock, plus £5,000 and Silvers x 100, perch, pike and barbel


func _init() -> void:
	var arguments := OS.get_cmdline_user_args()
	var policy: String = arguments[0] if arguments.size() > 0 else "tend"
	var years: int = int(arguments[1]) if arguments.size() > 1 else 4
	var stock_seed: int = int(arguments[2]) if arguments.size() > 2 else 1
	print(BalanceRunner.run(policy, years, stock_seed, false))
	quit()
