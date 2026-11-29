extends SceneTree
## Parity test, Godot side: prints one JSON snapshot per day.
## godot --headless --script res://tools/parity/parity_snapshot.gd -- <policy> <years> <stock seed>


func _init() -> void:
	var arguments := OS.get_cmdline_user_args()
	print(BalanceRunner.run(arguments[0], int(arguments[1]), int(arguments[2]), true))
	quit()
