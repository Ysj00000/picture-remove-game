extends SceneTree
## Run: godot --headless --path . --script tests/run_game_sim.gd
## Drives the real game node (ants, timing) by tapping greedily until clear/fail.

func _run() -> void:
	var gd = root.get_node("GameData")
	gd.save_enabled = false   # never touch the player's real progress
	var game: Node2D = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	# optional range via env: SIM_FROM / SIM_TO (default 1..20)
	var from_lvl := int(OS.get_environment("SIM_FROM")) if OS.has_environment("SIM_FROM") else 1
	var to_lvl := int(OS.get_environment("SIM_TO")) if OS.has_environment("SIM_TO") else 20
	for lvl in range(from_lvl, to_lvl + 1):
		game.load_level(lvl)
		var steps := 0
		while game.mode == "play" and steps < 20000:
			var tapped := false
			for c in LevelState.COLS:
				if game.st.can_tap(c) and game.st.reachable_tiles(game.st.columns[c][0]["c"]).size() > 0:
					game._on_tap(game._block_rect(c, 0).get_center())
					tapped = true
					break
			if not tapped and game.ants.is_empty():
				# nothing fetchable: a player would have to put some block in a slot anyway
				for c in LevelState.COLS:
					if game.st.can_tap(c):
						game._on_tap(game._block_rect(c, 0).get_center())
						break
			game._process(1.0 / 60.0)
			steps += 1
		print("level %02d -> %s in %d frames (%.1fs)" % [lvl, game.mode, steps, steps / 60.0])
	quit(0)


var _ran := false


func _process(_delta: float) -> bool:
	# run on the first frame so scenes added to root get their _ready()
	if not _ran:
		_ran = true
		_run()
	return false
