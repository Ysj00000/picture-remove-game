extends SceneTree
## Run: godot --headless --path . --script tools/build_levels.gd
## 1) draws levels/art/NN.png from ASCII art below (replace PNGs with your own to customize)
## 2) reads every PNG and writes levels/NN.json (tiles + auto-generated blocks), checking solvability.

const BG_PAD := 2
const FRAME_HEX := "1e2233"  # dark frame ring around every picture
const MAX_ANTS := 30
const MAX_W := 64
const MAX_H := 50
## background base color per level (the empty '.' cells of the art become tiles of this color)
const BGS := ["8fd0ee", "a9d98f", "b9a6ea", "8ccbe6", "e8cf94", "86c3e0", "9cd6a0", "a99be0", "27346b", "8fd0ee"]
const KEY := {
	"R": "e5484d", "O": "f5a524", "Y": "f7d14c", "G": "4caf50", "D": "2e7d32",
	"B": "3b82f6", "P": "8b5cf6", "W": "ffffff", "K": "2b2b2b", "N": "8b5e3c",
	"L": "f9a8d4", "C": "f5e6c8",
}
const ARTS := [
"""
..RR..RR..
.RLLRRRRR.
RLLRRRRRRR
RLRRRRRRRR
RRRRRRRRRR
.RRRRRRRR.
..RRRRRR..
...RRRR...
....RR....
""",
"""
.....N....
....NGGG..
..RRRNRRR.
.RRRRRRRRR
RRLRRRRRRR
RRLRRRRRRR
RRRRRRRRRR
.RRRRRRRRR
..RRRRRRR.
...RR.RR..
""",
"""
...YYYYY...
.YYYYYYYYY.
.YYKYYYKYY.
YYYKYYYKYYY
YYYYYYYYYYY
YYYYYYYYYYY
YKYYYYYYYKY
YYKYYYYYKYY
.YYKKKKKYY.
.YYYYYYYYY.
...YYYYY...
""",
"""
.....G.....
....GGG....
...GGDGG...
..GGGGGGG..
....GGDG...
...GGGGGG..
..GGDGGGGG.
.GGGGGGDGGG
GGGDGGGGGGG
.....N.....
.....N.....
....NNN....
""",
"""
....BBBB....
..BBBBBBBB.O
.BBWKBBBBBOO
BBBBBBBBBBOO
BBBBBBBBBBOO
.BBBBBBBBBOO
..BBBBBBBB.O
....BBBB....
""",
"""
...LL.LL...
..LLLLLLL..
..LLYYYLL..
.LLLYYYLLL.
..LLYYYLL..
..LLLLLLL..
...LL.LL...
.....D.....
..D..D..D..
..DD.D.DD..
...DDDDD...
.....D.....
""",
"""
....RRRR....
..RRRWWRRR..
.RRWWRRRRRR.
.RRWWRRRWWR.
RRRRRRRRWWRR
RRRRRRRRRRRR
RRWWRRRRRRRR
.....CC.....
....CCCC....
....CCCC....
....CCCC....
""",
"""
O..........O
OO........OO
OOOOOOOOOOOO
OOOOOOOOOOOO
OOKKOOOOKKOO
OOKKOOOOKKOO
OOOOOLLOOOOO
OOOOOLLOOOOO
.OOOWOOWOOO.
..OOOOOOOO..
""",
"""
....R....
...RRR...
..RWWWR..
..RWBWR..
..WWWWW..
..WWBWW..
..WWWWW..
.RWWWWWR.
RRWWWWWRR
RR.WWW.RR
...RRR...
...YYY...
....Y....
""",
"""
.....RR.....
....RRRR....
...RRRRRR...
..RRRRRRRR..
.RRRRRRRRRR.
RRRRRRRRRRRR
.CCCCCCCCCC.
.CCBBCCYYCC.
.CCBBCCYYCC.
.CCCCCNNCCC.
.CCCCCNNCCC.
""",
]


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://levels/art"))
	var ok := true
	# ASCII stages come from ARTS; any further levels/art/NN.png are read as-is
	var count := ARTS.size()
	while FileAccess.file_exists("res://levels/art/%02d.png" % (count + 1)):
		count += 1
	# optional range (parallel runs): env LEVEL_FROM / LEVEL_TO
	var from_n := int(OS.get_environment("LEVEL_FROM")) if OS.has_environment("LEVEL_FROM") else 1
	var to_n := int(OS.get_environment("LEVEL_TO")) if OS.has_environment("LEVEL_TO") else count
	for i in count:
		var n := i + 1
		if n < from_n or n > to_n:
			continue
		var png := "res://levels/art/%02d.png" % n
		if not FileAccess.file_exists(png) and i < ARTS.size():
			_draw_png(ARTS[i], png, n, n >= 3, 2.8 + 0.4 * (n - 1), BGS[i])
		var d := _png_to_level(png, n)
		var f := FileAccess.open("res://levels/%02d.json" % n, FileAccess.WRITE)
		f.store_string(JSON.stringify(d))
		f.close()
	quit(0 if ok else 1)


func _draw_png(art: String, path: String, level_no: int, texture: bool, scale: float, bg_hex: String) -> void:
	# enlarge the ASCII art (nearest neighbour) so later levels have more pixel tiles
	var src := art.replace("\r", "").strip_edges().split("\n")
	var sw := 0
	for r in src:
		sw = maxi(sw, r.length())
	# keep the final grid within MAX_W x MAX_H so tiles stay readable on a phone
	scale = minf(scale, minf(float(MAX_W - 2 * BG_PAD) / sw, float(MAX_H - 2 * BG_PAD) / src.size()))
	var rows := PackedStringArray()
	for y in roundi(src.size() * scale):
		var sy := mini(int(y / scale), src.size() - 1)
		var line := ""
		for x in roundi(sw * scale):
			var sx := int(x / scale)
			line += src[sy][sx] if sx < src[sy].length() else "."
		rows.append(line)
	# surround the picture with background so the whole canvas is made of tiles
	var padded := PackedStringArray()
	var full_w := rows[0].length() + 2 * BG_PAD
	for i in BG_PAD:
		padded.append(".".repeat(full_w))
	for r in rows:
		padded.append(".".repeat(BG_PAD) + r + ".".repeat(BG_PAD))
	for i in BG_PAD:
		padded.append(".".repeat(full_w))
	rows = padded
	var bg_base := Color(bg_hex)
	var wmax := 0
	for r in rows:
		wmax = maxi(wmax, r.length())
	var h := rows.size()
	var img := Image.create(wmax, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var filled := func(x: int, y: int) -> bool:
		return y >= 0 and y < h and x >= 0 and x < rows[y].length() and KEY.has(rows[y][x]) and rows[y][x] != rows[y][x].to_lower()
	for y in h:
		for x in rows[y].length():
			var ch := rows[y][x]
			if ch == ".":
				# background tile: one flat color so the subject stays easy to read
				var bc := bg_base
				img.set_pixel(x, y, bc)
				continue
			if not KEY.has(ch):
				continue
			var base := Color(KEY[ch])
			# light from the top-left: edges facing it get lighter, edges facing away get darker
			var lit: bool = not filled.call(x, y - 1) or not filled.call(x - 1, y)
			var shade: bool = not filled.call(x, y + 1) or not filled.call(x + 1, y)
			var tone := 0
			if lit and not shade:
				tone = 1
			elif shade and not lit:
				tone = -1
			elif texture and not lit and not shade:
				# interior speckle: more distinct tones per hue
				var hsh := (x * 31 + y * 17 + level_no * 13) % 7
				if hsh == 0:
					tone = 1
				elif hsh == 1 or hsh == 4:
					tone = -1
			var c := base
			if tone > 0:
				c = base.lerp(Color.WHITE, 0.42)
			elif tone < 0:
				c = base.lerp(Color.BLACK, 0.38)
			img.set_pixel(x, y, c)
	# dark frame: the outer BG_PAD ring of tiles
	for y in h:
		for x in wmax:
			if x < BG_PAD or y < BG_PAD or x >= wmax - BG_PAD or y >= h - BG_PAD:
				img.set_pixel(x, y, Color(FRAME_HEX))
	img.save_png(ProjectSettings.globalize_path(path))


const LUM_MIN := 0.34   # picture colors never get as dark as the frame...
const LUM_MAX := 0.80   # ...or as light as the game background (#f6efd9)
const MERGE_DIST := 0.08  # colors closer than this get pushed apart (greys, near-blacks, ...)


func _lum(c: Color) -> float:
	return 0.299 * c.r + 0.587 * c.g + 0.114 * c.b


func _cdist(a: Color, b: Color) -> float:
	var dr := a.r - b.r
	var dg := a.g - b.g
	var db := a.b - b.b
	return sqrt((2.0 * dr * dr + 4.0 * dg * dg + 3.0 * db * db) / 9.0)


func _clamp_lum(c: Color) -> Color:
	var l := _lum(c)
	if l < LUM_MIN:
		c = c.lerp(Color.WHITE, (LUM_MIN - l) / (1.0 - l))
	elif l > LUM_MAX:
		c = c.lerp(Color.BLACK, (l - LUM_MAX) / l)
	c.a = 1.0
	return c


func _distinct(c: Color, accepted: Array) -> bool:
	if _cdist(c, Color(FRAME_HEX)) < MERGE_DIST:
		return false
	for a in accepted:
		if _cdist(c, a) < MERGE_DIST:
			return false
	return true


## Makes every color on the stage clearly distinguishable without losing colors:
## brightness is clamped away from the dark frame / light game background, and a color that
## looks too much like an already accepted one is moved to another hue / lightness / saturation.
## Only if no free spot is found nearby is it merged into its closest neighbour.
func _fix_colors(img: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var counts := {}   # hex -> [Color, count]
	for y in h:
		for x in w:
			if x < BG_PAD or y < BG_PAD or x >= w - BG_PAD or y >= h - BG_PAD:
				continue
			var c := _clamp_lum(img.get_pixel(x, y))
			var hx := c.to_html(false)
			if counts.has(hx):
				counts[hx][1] += 1
			else:
				counts[hx] = [c, 1]
	var entries: Array = counts.values()
	entries.sort_custom(func(a, b): return a[1] > b[1])   # big areas keep their true color
	var accepted: Array = []
	var remap := {}    # hex -> final Color
	for e in entries:
		var c: Color = e[0]
		if _distinct(c, accepted):
			accepted.append(c)
			remap[c.to_html(false)] = c
			continue
		var best := Color(-1, -1, -1)
		var best_cost := 1e9
		for dh in range(-5, 6):
			for dl in range(-3, 4):
				for ds in [0.0, 0.15, 0.3]:
					var cand := Color.from_hsv(fposmod(c.h + dh * 0.04, 1.0), clampf(c.s + ds, 0.0, 1.0), clampf(c.v + dl * 0.04, 0.0, 1.0))
					var l := _lum(cand)
					if l < LUM_MIN or l > LUM_MAX or not _distinct(cand, accepted):
						continue
					var cost: float = absf(dh) * 0.08 + absf(dl) * 0.04 + ds
					if cost < best_cost:
						best_cost = cost
						best = cand
		if best.r >= 0.0:
			accepted.append(best)
			remap[c.to_html(false)] = best
		else:
			var near: Color = accepted[0]
			var nd := 1e9
			for a in accepted:
				var d := _cdist(c, a)
				if d < nd:
					nd = d
					near = a
			remap[c.to_html(false)] = near
	for y in h:
		for x in w:
			if x < BG_PAD or y < BG_PAD or x >= w - BG_PAD or y >= h - BG_PAD:
				continue
			var f: Color = remap[_clamp_lum(img.get_pixel(x, y)).to_html(false)]
			img.set_pixel(x, y, Color(f.r, f.g, f.b, 1.0))


func _png_to_level(path: String, n: int) -> Dictionary:
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	_fix_colors(img)
	var w := img.get_width()
	var h := img.get_height()
	var hexes: Array = []
	var tiles: Array = []
	for y in h:
		for x in w:
			var c := img.get_pixel(x, y)
			if c.a < 0.5:
				tiles.append(-1)
				continue
			var hx := c.to_html(false)
			var idx := hexes.find(hx)
			if idx < 0:
				hexes.append(hx)
				idx = hexes.size() - 1
			tiles.append(idx)
	var d := {"w": w, "h": h, "palette": hexes.map(func(s): return "#" + s), "tiles": tiles, "columns": []}
	# Difficulty = how often a sensible player (smart playouts) clears the layout.
	# More shuffling of the solution order (win) makes it harder.
	var target := clampf(0.95 - 0.07 * n, 0.3, 0.95)
	if n > 20:
		target = clampf(0.65 - 0.0015 * (n - 20), 0.3, 0.65)
	var best: Array = []
	var best_score := INF
	var best_rate := -1.0
	var best_win := 0
	for attempt in 5:
		var rng := RandomNumberGenerator.new()
		rng.seed = n * 7919 + attempt
		var win := 1 + attempt * 4
		var cols := _make_columns(d, rng, win)
		d["columns"] = cols
		var rate := LevelState.from_dict(d).solve_rate(rng, 3, 0.85)
		if rate <= 0.0 and not best.is_empty():
			continue
		var score := absf(rate - target) + (1.0 if rate <= 0.0 else 0.0)
		if score < best_score:
			best_score = score
			best = cols
			best_rate = rate
			best_win = win
		if score < 0.05:
			break
	d["columns"] = best
	var blocks := 0
	for c in best:
		blocks += c.size()
	print("level %02d  %dx%d  colors=%d  tiles=%d  blocks=%d  shuffle=%d  smart_rate=%.2f (target %.2f)" % [n, w, h, hexes.size(), tiles.size() - tiles.count(-1), blocks, best_win, best_rate, target])
	return d


## Builds a valid solution order by peeling the picture from the outside in.
## Each block takes 10..MAX_ANTS tiles of one color (nearest to the hole first, re-checking
## what is reachable as tiles disappear, exactly like the ants do). Blocks are then
## shuffled a bit (win) and dealt into the lanes.
func _make_columns(d: Dictionary, rng: RandomNumberGenerator, win: int) -> Array:
	var s := LevelState.from_dict(d)
	var hole := Vector2((s.w - 1) / 2.0, s.h)
	var seq: Array = []
	while s.tiles_left > 0:
		var by := _reachable_by_color(s)
		# prefer colors with at least 10 reachable tiles so blocks are two-digit
		var big: Array = []
		for c in by:
			if by[c].size() >= 10:
				big.append(c)
		var pool: Array = big if not big.is_empty() else by.keys()
		var color: int = pool[rng.randi() % pool.size()]
		var want := rng.randi_range(10, MAX_ANTS)
		if rng.randf() < 0.08:
			want = rng.randi_range(4, 9)    # a few single-digit blocks for variety
		var taken := 0
		while taken < want:
			var lst: Array = _reachable_by_color(s).get(color, [])
			if lst.is_empty():
				break
			lst.sort_custom(func(a, b): return Vector2(a % s.w, a / s.w).distance_squared_to(hole) < Vector2(b % s.w, b / s.w).distance_squared_to(hole))
			var k := mini(want - taken, lst.size())
			for j in k:
				s.pickup(lst[j])
			taken += k
		seq.append({"c": color, "n": taken})
	for i in seq.size():
		var j := clampi(i + rng.randi_range(-win, win), 0, seq.size() - 1)
		var t = seq[i]
		seq[i] = seq[j]
		seq[j] = t
	var cols: Array = []
	for i in LevelState.COLS:
		cols.append([])
	for i in seq.size():
		cols[i % LevelState.COLS].append(seq[i])
	return cols


func _reachable_by_color(s: LevelState) -> Dictionary:
	var mask := s.reachable_mask()
	var by := {}
	for i in s.tiles.size():
		if s.tiles[i] >= 0 and mask[i] == 1:
			if not by.has(s.tiles[i]):
				by[s.tiles[i]] = []
			by[s.tiles[i]].append(i)
	return by
