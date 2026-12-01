extends SceneTree
## Re-checks given levels with many smart playouts: SIM_LEVELS="6,10,15" SIM_TRIES=15
func _init() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var tries := int(OS.get_environment("SIM_TRIES")) if OS.has_environment("SIM_TRIES") else 15
	for tok in OS.get_environment("SIM_LEVELS").split(","):
		var n := int(tok)
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://levels/%02d.json" % n))
		var s := LevelState.from_dict(d)
		print("level %02d smart_rate=%.2f over %d tries" % [n, s.solve_rate(rng, tries), tries])
	quit(0)
