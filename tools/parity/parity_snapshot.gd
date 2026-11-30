extends SceneTree
## Parity test, Godot side: prints one JSON snapshot per day.
## godot --headless --script res://tools/parity/parity_snapshot.gd -- <policy> <years> <stock seed> [reload]


func _init() -> void:
	var arguments := OS.get_cmdline_user_args()
	var reload_daily := arguments.size() > 3 and arguments[3] == "reload"
	print(BalanceRunner.run(arguments[0], int(arguments[1]), int(arguments[2]), true, reload_daily))
	quit()
