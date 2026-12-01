extends SceneTree
## Run: godot --headless --path . --script tests/run_scenes.gd
## Checks the menu flow: title -> stage select -> game, and progress/unlock rules.

var failures := 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures += 1
		print("FAIL: ", msg)


func _run() -> void:
	var gd = root.get_node("GameData")
	gd.save_enabled = false
	gd.cleared = {}

	# title scene builds and has a START button
	var title: Control = load(gd.SCENE_TITLE).instantiate()
	root.add_child(title)
	check(_count_buttons(title) == 1, "title has one button")
	title.queue_free()

	# stage select: only level 1 open on a fresh save
	var sel: Control = load(gd.SCENE_SELECT).instantiate()
	root.add_child(sel)
	check(sel.buttons.size() == gd.MAX_LEVEL, "one button per stage")
	check(not sel.buttons[0].disabled, "stage 1 open")
	check(sel.buttons[1].disabled, "stage 2 locked at start")
	sel.queue_free()

	# clearing a level unlocks the next one
	gd.complete(1)
	check(gd.is_cleared(1) and gd.is_unlocked(2) and not gd.is_unlocked(3), "unlock chain")
	var sel2: Control = load(gd.SCENE_SELECT).instantiate()
	root.add_child(sel2)
	check(not sel2.buttons[1].disabled and sel2.buttons[2].disabled, "stage 2 opens after clearing stage 1")
	sel2.queue_free()

	# every level file exists and the game scene can load each one
	var game: Node2D = load(gd.SCENE_GAME).instantiate()
	root.add_child(game)
	for n in range(1, gd.MAX_LEVEL + 1):
		check(FileAccess.file_exists("res://levels/%02d.json" % n), "level %d file exists" % n)
		game.load_level(n)
		check(game.st != null and game.st.tiles_left > 0, "level %d loads" % n)

	print("failures: ", failures)
	quit(1 if failures > 0 else 0)


func _count_buttons(n: Node) -> int:
	var c := 1 if n is Button else 0
	for ch in n.get_children():
		c += _count_buttons(ch)
	return c


var _ran := false


func _process(_delta: float) -> bool:
	# run on the first frame so scenes added to root get their _ready()
	if not _ran:
		_ran = true
		_run()
	return false
