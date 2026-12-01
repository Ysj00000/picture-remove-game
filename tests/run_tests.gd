extends SceneTree
## Run: godot --headless --path . --script tests/run_tests.gd

var failures := 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures += 1
		print("FAIL: ", msg)


func _init() -> void:
	test_reachability()
	test_flow()
	test_levels()
	print("failures: ", failures)
	quit(1 if failures > 0 else 0)


func _mk(w: int, h: int, tiles: Array, columns: Array) -> LevelState:
	return LevelState.from_dict({"w": w, "h": h, "palette": ["#ff0000", "#00ff00"], "tiles": tiles, "columns": columns})


func test_reachability() -> void:
	# 3x3 solid block: every border tile is reachable from any side, only the center is buried.
	var s := _mk(3, 3, [0, 0, 0, 0, 0, 0, 0, 0, 0], [[], [], [], []])
	var m := s.reachable_mask()
	check(m[0] == 1 and m[2] == 1 and m[3] == 1 and m[5] == 1 and m[6] == 1 and m[8] == 1, "corners/sides reachable")
	check(m[1] == 1 and m[7] == 1, "top and bottom reachable")
	check(m[4] == 0, "center buried")
	s.pickup(3)  # remove the left-middle tile
	m = s.reachable_mask()
	check(m[4] == 1, "center opens after a side tile is removed")
	# 5x5 ring with a hollow, closed interior: interior tile stays buried until the ring opens
	var tiles := []
	for i in 25:
		tiles.append(0)
	var r := _mk(5, 5, tiles, [[], [], [], []])
	check(r.reachable_mask()[12] == 0, "deep center buried")
	r.pickup(7)  # enclosed hole above the center: not open to the outside yet
	check(r.reachable_mask()[12] == 0, "enclosed hole does not make the center reachable")
	r.pickup(2)  # opens a channel from the top border down to the hole
	check(r.reachable_mask()[12] == 1, "center reachable once a channel reaches it")


func test_flow() -> void:
	var s := _mk(2, 1, [0, 0], [[{"c": 0, "n": 2}], [], [], [], []])
	check(s.tap(0) == 0, "tap fills first slot")
	check(s.slots[0]["left"] == 2, "slot has 2 ants")
	var t1 := s.dispatch(0)
	var t2 := s.dispatch(0)
	check(t1 >= 0 and t2 >= 0 and t1 != t2, "two distinct tiles reserved")
	check(s.dispatch(0) == -1, "no ants left")
	s.pickup(t1)
	s.land(0)
	s.pickup(t2)
	check(s.slots[0] != null, "slot busy until last ant lands")
	s.land(0)
	check(s.slots[0] == null and s.is_won(), "slot freed, level won")
	# failure: slot color has no tiles
	var f := _mk(1, 1, [1], [[{"c": 0, "n": 1}], [], [], [], []])
	f.tap(0)
	check(f.is_failed(), "stuck level is failed (no tile of slot color, no blocks left)")


func test_levels() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var n := int(OS.get_environment("TEST_FROM")) if OS.has_environment("TEST_FROM") else 1
	var last := int(OS.get_environment("TEST_TO")) if OS.has_environment("TEST_TO") else 99999
	while n <= last and FileAccess.file_exists("res://levels/%02d.json" % n):
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://levels/%02d.json" % n))
		var s := LevelState.from_dict(d)
		var by_tiles := {}
		for t in s.tiles:
			if t >= 0:
				by_tiles[t] = by_tiles.get(t, 0) + 1
		var by_blocks := {}
		var blocks := 0
		for col in s.columns:
			for b in col:
				by_blocks[b["c"]] = by_blocks.get(b["c"], 0) + b["n"]
				blocks += 1
		check(by_tiles == by_blocks, "level %d: block sums match tile counts" % n)
		var rate := s.solve_rate(rng, 3)
		check(rate > 0.0, "level %d: winnable (rate %.2f)" % [n, rate])
		print("level %02d ok  solve_rate=%.2f" % [n, rate])
		n += 1
	check(n > 1, "levels exist")
