extends Node2D
## Game view + input. All rules live in LevelState.

const VIEW_W := 720.0
const VIEW_H := 1280.0
const BG := Color("f6efd9")
const DIRT := Color("4a3626")
const PIC_TOP := 90.0
const PIC_BOTTOM := 690.0
const HOLE := Vector2(360, 765)
const SLOT_Y := 850.0
const SLOT_SIZE := Vector2(124, 84)
const SLOT_GAP := 10.0
const BOARD_Y := 970.0
const BLOCK_SIZE := Vector2(162, 62)
const BOARD_GAP := 8.0
const VISIBLE_ROWS := 4
const ANT_SPEED := 448.0
const DISPATCH_INTERVAL := 0.1
const RETRY_RECT := Rect2(590, 24, 106, 52)
const MENU_RECT := Rect2(470, 24, 106, 52)
const OVERLAY_MENU_RECT := Rect2(260, 730, 200, 76)

var level_index := 1
var st: LevelState
var tile_size := 40.0
var pic_origin := Vector2.ZERO
var ants: Array = []          # {slot, tile, pos, target, phase}
var slot_timer: Array = [0.0, 0.0, 0.0, 0.0, 0.0]
var mode := "play"            # play | won | failed
var font: Font


func _ready() -> void:
	font = ThemeDB.fallback_font
	RenderingServer.set_default_clear_color(BG)
	load_level(GameData.current_level)


func load_level(n: int) -> void:
	level_index = n
	var f := FileAccess.open("res://levels/%02d.json" % n, FileAccess.READ)
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	st = LevelState.from_dict(d)
	tile_size = floorf(minf(640.0 / st.w, (PIC_BOTTOM - PIC_TOP) / st.h))
	pic_origin = Vector2((VIEW_W - st.w * tile_size) / 2.0, PIC_BOTTOM - st.h * tile_size)
	ants.clear()
	slot_timer = [0.0, 0.0, 0.0, 0.0, 0.0]
	mode = "play"
	queue_redraw()


# ---------------------------------------------------------------- input

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		_on_tap(get_global_mouse_position())


func _on_tap(p: Vector2) -> void:
	if mode != "play":
		if OVERLAY_MENU_RECT.has_point(p):
			_go_to_menu()
		elif mode == "won":
			if level_index < GameData.MAX_LEVEL:
				GameData.current_level = level_index + 1
				load_level(GameData.current_level)
			else:
				_go_to_menu()
		else:
			load_level(level_index)
		return
	if RETRY_RECT.has_point(p):
		load_level(level_index)
		return
	if MENU_RECT.has_point(p):
		_go_to_menu()
		return
	for c in LevelState.COLS:
		if _block_rect(c, 0).has_point(p):
			var slot := st.tap(c)
			if slot >= 0:
				slot_timer[slot] = 0.15
			return


func _block_rect(col: int, row: int) -> Rect2:
	var x0 := (VIEW_W - (LevelState.COLS * BLOCK_SIZE.x + (LevelState.COLS - 1) * BOARD_GAP)) / 2.0
	return Rect2(Vector2(x0 + col * (BLOCK_SIZE.x + BOARD_GAP), BOARD_Y + row * (BLOCK_SIZE.y + BOARD_GAP)), BLOCK_SIZE)


func _slot_rect(i: int) -> Rect2:
	var x0 := (VIEW_W - (LevelState.SLOT_COUNT * SLOT_SIZE.x + (LevelState.SLOT_COUNT - 1) * SLOT_GAP)) / 2.0
	return Rect2(Vector2(x0 + i * (SLOT_SIZE.x + SLOT_GAP), SLOT_Y), SLOT_SIZE)


func _tile_center(idx: int) -> Vector2:
	return pic_origin + Vector2((idx % st.w) + 0.5, (idx / st.w) + 0.5) * tile_size


# ---------------------------------------------------------------- simulation

func _process(delta: float) -> void:
	if mode != "play":
		return
	# dispatch ants from slots
	for i in LevelState.SLOT_COUNT:
		var s = st.slots[i]
		if s == null or s["left"] <= 0:
			continue
		slot_timer[i] -= delta
		if slot_timer[i] <= 0.0:
			var t := st.dispatch(i)
			if t >= 0:
				ants.append({"slot": i, "tile": t, "pos": HOLE, "target": _tile_center(t), "phase": 0})
				slot_timer[i] = DISPATCH_INTERVAL
	# move ants
	var alive: Array = []
	for a in ants:
		a["pos"] = (a["pos"] as Vector2).move_toward(a["target"], ANT_SPEED * delta)
		if (a["pos"] as Vector2).is_equal_approx(a["target"]):
			if a["phase"] == 0:
				st.pickup(a["tile"])
				a["phase"] = 1
				a["target"] = HOLE
			else:
				st.land(a["slot"])
				continue
		alive.append(a)
	ants = alive
	if st.is_won() and ants.is_empty():
		mode = "won"
		GameData.complete(level_index)
	elif st.is_failed():
		mode = "failed"
	queue_redraw()


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	if st == null:
		return
	_draw_picture()
	draw_rect(Rect2(0, PIC_BOTTOM + 14, VIEW_W, BOARD_Y - PIC_BOTTOM - 40), DIRT)
	draw_circle(HOLE, 58, Color("6b4e34"))
	draw_circle(HOLE, 48, Color("0e0b09"))
	_draw_slots()
	_draw_board()
	for a in ants:
		_draw_ant(a)
	_draw_hud()
	if mode != "play":
		_draw_overlay()


func _draw_picture() -> void:
	for i in st.tiles.size():
		var c := st.tiles[i]
		if c < 0:
			continue
		var col: Color = st.palette[c]
		var p := pic_origin + Vector2(i % st.w, i / st.w) * tile_size
		# 2px gap (not 1): a 1px gap vanishes on some columns/rows when the screen scales
		draw_rect(Rect2(p + Vector2.ONE, Vector2.ONE * (tile_size - 2.0)), col)


func _draw_slots() -> void:
	for i in LevelState.SLOT_COUNT:
		var r := _slot_rect(i)
		draw_rect(r, Color("2c3350"))
		var s = st.slots[i]
		if s != null:
			draw_rect(r.grow(-6), st.palette[s["c"]])
			_draw_number(r.get_center(), str(s["left"] + s["flying"]), 38)


func _draw_board() -> void:
	for c in LevelState.COLS:
		var q: Array = st.columns[c]
		if q.size() > VISIBLE_ROWS:
			var lr := _block_rect(c, VISIBLE_ROWS - 1)
			draw_string(font, Vector2(lr.position.x, lr.end.y + 22), "+%d more" % (q.size() - VISIBLE_ROWS), HORIZONTAL_ALIGNMENT_CENTER, lr.size.x, 18, Color("1e2233", 0.7))
		for r in range(mini(q.size(), VISIBLE_ROWS) - 1, -1, -1):
			var col: Color = st.palette[q[r]["c"]]
			var rect := _block_rect(c, r)
			draw_rect(rect, col)
			# short outline keeps pale colors visible on the light background; the tappable front block is bolder
			draw_rect(rect, Color("1e2233"), false, 5.0 if r == 0 else 3.0)
			_draw_number(rect.get_center(), str(q[r]["n"]), 32 if r == 0 else 28)


func _draw_number(center: Vector2, text: String, size: int, dim: bool = false) -> void:
	var ts := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	var pos := center + Vector2(-ts.x / 2.0, ts.y / 3.0)
	var fg := Color(1, 1, 1, 0.55 if dim else 1.0)
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, Color(0, 0, 0, 0.6 if not dim else 0.3))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, fg)


func _draw_ant(a: Dictionary) -> void:
	var pos: Vector2 = a["pos"]
	var dir: Vector2 = ((a["target"] as Vector2) - pos).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.UP
	var side := dir.orthogonal()
	var body := Color("1a1a1a")
	var rim := Color("e8c9a0")
	for k in [[0.0, 5.0], [-8.0, 4.5], [-17.0, 6.5]]:
		var cpos: Vector2 = pos + dir * k[0]
		draw_circle(cpos, k[1] + 1.5, rim)
	for k in [[0.0, 5.0], [-8.0, 4.5], [-17.0, 6.5]]:
		draw_circle(pos + dir * k[0], k[1], body)
	for off in [-2.0, -8.0, -13.0]:
		var base: Vector2 = pos + dir * off
		draw_line(base + side * 3, base + side * 11 + dir * 3, rim, 2.0)
		draw_line(base - side * 3, base - side * 11 + dir * 3, rim, 2.0)
	if a["phase"] == 1:
		var c: Color = st.palette[_tile_color_of(a)]
		var sz := maxf(tile_size * 0.5, 14.0)
		draw_rect(Rect2(pos + dir * 12 - Vector2.ONE * sz / 2.0, Vector2.ONE * sz), c)


func _tile_color_of(a: Dictionary) -> int:
	return st.slots[a["slot"]]["c"] if st.slots[a["slot"]] != null else 0


func _draw_hud() -> void:
	draw_string(font, Vector2(30, 62), "Level %d" % level_index, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color("1e2233"))
	draw_string(font, Vector2(30, 84), "%d left" % st.tiles_left, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("1e2233", 0.7))
	draw_rect(RETRY_RECT, Color("2c3350"))
	draw_string(font, RETRY_RECT.position + Vector2(0, 36), "Retry", HORIZONTAL_ALIGNMENT_CENTER, RETRY_RECT.size.x, 26, Color.WHITE)
	draw_rect(MENU_RECT, Color("2c3350"))
	draw_string(font, MENU_RECT.position + Vector2(0, 36), "Menu", HORIZONTAL_ALIGNMENT_CENTER, MENU_RECT.size.x, 26, Color.WHITE)


func _draw_overlay() -> void:
	draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), Color(0, 0, 0, 0.65))
	var title := "CLEAR!" if mode == "won" else "FAILED"
	var hint := "Tap to retry"
	if mode == "won":
		hint = "Tap for next level" if level_index < GameData.MAX_LEVEL else "All stages cleared!"
	draw_string(font, Vector2(0, 580), title, HORIZONTAL_ALIGNMENT_CENTER, VIEW_W, 96, Color.WHITE)
	draw_string(font, Vector2(0, 650), hint, HORIZONTAL_ALIGNMENT_CENTER, VIEW_W, 36, Color(1, 1, 1, 0.8))
	draw_rect(OVERLAY_MENU_RECT, Color("3b82f6"))
	draw_string(font, OVERLAY_MENU_RECT.position + Vector2(0, 50), "Menu", HORIZONTAL_ALIGNMENT_CENTER, OVERLAY_MENU_RECT.size.x, 36, Color.WHITE)


func _go_to_menu() -> void:
	get_tree().change_scene_to_file(GameData.SCENE_SELECT)
