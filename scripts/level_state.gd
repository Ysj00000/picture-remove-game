class_name LevelState
extends RefCounted
## Pure game logic (no nodes). View code in game.gd only reads/drives this.

const SLOT_COUNT := 5
const COLS := 4                      # waiting lanes (queues of blocks)

var w := 0
var h := 0
var tiles := PackedInt32Array()      # color index per cell, -1 = empty
var palette: Array = []              # Color per color index
var columns: Array = []              # COLS arrays of {c, n}; index 0 = front (tappable)
var slots: Array = []                # SLOT_COUNT entries: null or {c, left, flying}
var reserved := {}                   # tile index -> true (an ant is on its way)
var tiles_left := 0
var _mask := PackedByteArray()
var _mask_ok := false


static func from_dict(d: Dictionary) -> LevelState:
	var s := LevelState.new()
	s.w = int(d["w"])
	s.h = int(d["h"])
	for c in d["palette"]:
		s.palette.append(Color(str(c)))
	s.tiles.resize(s.w * s.h)
	for i in s.tiles.size():
		s.tiles[i] = int(d["tiles"][i])
		if s.tiles[i] >= 0:
			s.tiles_left += 1
	for col in d["columns"]:
		var q: Array = []
		for b in col:
			q.append({"c": int(b["c"]), "n": int(b["n"])})
		s.columns.append(q)
	while s.columns.size() < COLS:
		s.columns.append([])
	s.slots.resize(SLOT_COUNT)
	for i in SLOT_COUNT:
		s.slots[i] = null
	return s


func clone() -> LevelState:
	var s := LevelState.new()
	s.w = w
	s.h = h
	s.tiles = tiles.duplicate()
	s.palette = palette
	s.columns = columns.duplicate(true)
	s.slots = slots.duplicate(true)
	s.tiles_left = tiles_left
	return s


## 1 for every empty cell connected (through empty cells) to the outside of the
## picture, i.e. any empty cell on the left, right, top or bottom border.
func open_region() -> PackedByteArray:
	var open := PackedByteArray()
	open.resize(w * h)
	var stack: Array[int] = []
	var n := w * h
	for i in n:
		var x := i % w
		var y := i / w
		if tiles[i] < 0 and (x == 0 or x == w - 1 or y == 0 or y == h - 1):
			open[i] = 1
			stack.append(i)
	while not stack.is_empty():
		var i: int = stack.pop_back()
		var x := i % w
		if x > 0 and tiles[i - 1] < 0 and open[i - 1] == 0:
			open[i - 1] = 1
			stack.append(i - 1)
		if x < w - 1 and tiles[i + 1] < 0 and open[i + 1] == 0:
			open[i + 1] = 1
			stack.append(i + 1)
		if i >= w and tiles[i - w] < 0 and open[i - w] == 0:
			open[i - w] = 1
			stack.append(i - w)
		if i < n - w and tiles[i + w] < 0 and open[i + w] == 0:
			open[i + w] = 1
			stack.append(i + w)
	return open


## 1 for every tile that touches the open region or the picture border.
## Cached until a tile is removed.
func reachable_mask() -> PackedByteArray:
	if _mask_ok:
		return _mask
	var open := open_region()
	var mask := PackedByteArray()
	mask.resize(w * h)
	for i in tiles.size():
		if tiles[i] < 0:
			continue
		var x := i % w
		var y := i / w
		if x == 0 or x == w - 1 or y == 0 or y == h - 1:
			mask[i] = 1
		elif open[i - 1] == 1 or open[i + 1] == 1 or open[i - w] == 1 or open[i + w] == 1:
			mask[i] = 1
	_mask = mask
	_mask_ok = true
	return mask


## Reachable, not-yet-reserved tiles of a color.
func reachable_tiles(color: int) -> Array[int]:
	var mask := reachable_mask()
	var out: Array[int] = []
	for i in tiles.size():
		if tiles[i] == color and mask[i] == 1 and not reserved.has(i):
			out.append(i)
	return out


func free_slot() -> int:
	for i in SLOT_COUNT:
		if slots[i] == null:
			return i
	return -1


func can_tap(col: int) -> bool:
	return not columns[col].is_empty() and free_slot() >= 0


## Moves the front block of a column into a free slot. Returns slot index or -1.
func tap(col: int) -> int:
	if not can_tap(col):
		return -1
	var slot := free_slot()
	var b: Dictionary = columns[col].pop_front()
	slots[slot] = {"c": b["c"], "left": b["n"], "flying": 0}
	return slot


func can_dispatch(slot: int) -> bool:
	var s = slots[slot]
	return s != null and s["left"] > 0 and not reachable_tiles(s["c"]).is_empty()


## Sends one ant from a slot. Returns the tile index it will fetch, or -1.
func dispatch(slot: int) -> int:
	var s = slots[slot]
	if s == null or s["left"] <= 0:
		return -1
	var list := reachable_tiles(s["c"])
	if list.is_empty():
		return -1
	# Closest to the hole (bottom center of the picture) first.
	var hole := Vector2((w - 1) / 2.0, h)
	var best := list[0]
	var best_d := INF
	for i in list:
		var d := Vector2(i % w, i / w).distance_squared_to(hole)
		if d < best_d:
			best_d = d
			best = i
	reserved[best] = true
	s["left"] -= 1
	s["flying"] += 1
	return best


## An ant reached its tile and took it.
func pickup(tile: int) -> void:
	tiles[tile] = -1
	_mask_ok = false
	reserved.erase(tile)
	tiles_left -= 1


## An ant got back to the hole.
func land(slot: int) -> void:
	var s = slots[slot]
	s["flying"] -= 1
	if s["left"] == 0 and s["flying"] == 0:
		slots[slot] = null


func total_flying() -> int:
	var n := 0
	for s in slots:
		if s != null:
			n += s["flying"]
	return n


func is_won() -> bool:
	return tiles_left == 0


func is_failed() -> bool:
	if is_won() or total_flying() > 0:
		return false
	for i in SLOT_COUNT:
		if can_dispatch(i):
			return false
	var any_block := false
	for c in COLS:
		if not columns[c].is_empty():
			any_block = true
	return free_slot() < 0 or not any_block


# ---- headless simulation (used by tools/tests to check solvability) ----

## Resolves all ants instantly (no travel time).
func resolve_instant() -> void:
	var progress := true
	while progress:
		progress = false
		var mask := reachable_mask()
		var by := {}
		for i in tiles.size():
			if tiles[i] >= 0 and mask[i] == 1:
				if not by.has(tiles[i]):
					by[tiles[i]] = []
				by[tiles[i]].append(i)
		for si in SLOT_COUNT:
			var sl = slots[si]
			if sl == null or sl["left"] <= 0:
				continue
			var lst: Array = by.get(sl["c"], [])
			while sl["left"] > 0 and not lst.is_empty():
				var i: int = lst.pop_back()
				tiles[i] = -1
				_mask_ok = false
				tiles_left -= 1
				sl["left"] -= 1
				progress = true
			if sl["left"] == 0 and sl["flying"] == 0:
				slots[si] = null


func _playout(rng: RandomNumberGenerator, smart: float = 0.85) -> bool:
	resolve_instant()
	while true:
		if tiles_left == 0:
			return true
		var opts: Array[int] = []
		for c in COLS:
			if not columns[c].is_empty():
				opts.append(c)
		if free_slot() < 0 or opts.is_empty():
			return false
		var mask := reachable_mask()
		var have := {}
		for i in tiles.size():
			if tiles[i] >= 0 and mask[i] == 1:
				have[tiles[i]] = true
		var good: Array[int] = []
		for c in opts:
			if have.has(columns[c][0]["c"]):
				good.append(c)
		var pick: int
		if not good.is_empty() and rng.randf() < smart:
			pick = good[rng.randi() % good.size()]
		else:
			pick = opts[rng.randi() % opts.size()]
		tap(pick)
		resolve_instant()
	return false


## Fraction of random-ish playouts that clear the level (0 = probably unwinnable).
## smart = chance a playout taps a block whose color is currently fetchable (0 = pure random tapping).
func solve_rate(rng: RandomNumberGenerator, tries: int, smart: float = 0.85) -> float:
	var wins := 0
	for t in tries:
		if clone()._playout(rng, smart):
			wins += 1
	return float(wins) / tries
