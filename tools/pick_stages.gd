extends SceneTree
## Picks the best candidate pictures from tools/cand (see scrape_pixabay.py) and copies them to
## tools/src_images/NNN_<cat>_<id>.<ext> for stages FIRST..LAST, ordered easy -> hard.
##   godot --headless --path . --script tools/pick_stages.gd
## Filters: aspect ratio, flat/low-contrast, mostly-white, near duplicates, blocked subjects.

const CAND := "res://tools/cand"
const OUT := "res://tools/src_images"
const FIRST := 21
const LAST := 300
const QUOTA := {"l": 0.45, "p": 0.22, "o": 0.33}
const BLOCK := ["bathing", "lips", "syringe", "knife", "skull", "facebook", "icon", "logo", "social", "email",
	"blog", "tags", "deadline", "multitasking", "education", "technology", "laptop", "smartphone", "keyboard",
	"chemistry", "finger", "display", "dart", "abstract", "color", "inspiration", "change", "film", "photo",
	"manipulation", "protection", "steak", "ribs", "cutting", "syringe", "gun", "blood", "beer", "wine",
	"cigarette", "smoking", "drug", "nude", "sexy", "bikini", "pistol", "weapon", "tags", "interior", "map"]


func _init() -> void:
	var meta := {}   # id -> [cat, query, path]
	for line in FileAccess.get_file_as_string(CAND + "/manifest.tsv").split("\n"):
		var p := line.split("\t")
		if p.size() >= 4:
			meta[p[0]] = [p[1], p[2], p[3]]
	var items: Array = []
	for f in DirAccess.get_files_at(CAND):
		var ext := f.get_extension().to_lower()
		if ext != "jpg" and ext != "png":
			continue
		var pid := f.get_basename().substr(2)
		if not meta.has(pid):
			continue
		var slug: String = String(meta[pid][2]).get_file().to_lower()
		var blocked := false
		for b in BLOCK:
			if slug.contains(b):
				blocked = true
		if blocked:
			continue
		var m := _metrics(CAND + "/" + f)
		if m.is_empty():
			continue
		m["file"] = f
		m["id"] = pid
		m["cat"] = f.substr(0, 1)
		m["q"] = meta[pid][1]
		m["path"] = meta[pid][2]
		items.append(m)
	print("usable candidates: %d" % items.size())
	items.sort_custom(func(a, b): return a["score"] > b["score"])
	var need := LAST - FIRST + 1
	var picked: Array = []
	var hashes: Array = []
	var per_cat := {"l": 0, "p": 0, "o": 0}
	var quota := {}
	for c in QUOTA:
		quota[c] = int(round(QUOTA[c] * need))
	for pass_i in 2:
		for it in items:
			if picked.size() >= need:
				break
			if picked.has(it):
				continue
			if pass_i == 0 and per_cat[it["cat"]] >= quota[it["cat"]]:
				continue
			var dup := false
			for h in hashes:
				if _hamming(h, it["hash"]) <= 7:
					dup = true
					break
			if dup:
				continue
			picked.append(it)
			hashes.append(it["hash"])
			per_cat[it["cat"]] += 1
	print("picked %d  (l=%d p=%d o=%d)" % [picked.size(), per_cat["l"], per_cat["p"], per_cat["o"]])
	# easy -> hard by detail, a little shuffled inside windows so categories mix
	picked.sort_custom(func(a, b): return a["complexity"] < b["complexity"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var i := 0
	while i < picked.size():
		var chunk := picked.slice(i, i + 8)
		for k in range(chunk.size() - 1, 0, -1):
			var j := rng.randi_range(0, k)
			var t = chunk[k]
			chunk[k] = chunk[j]
			chunk[j] = t
		for k in chunk.size():
			picked[i + k] = chunk[k]
		i += 8
	var src_log := FileAccess.open(OUT + "/SOURCES.tsv", FileAccess.WRITE)
	for k in picked.size():
		var it: Dictionary = picked[k]
		var n := FIRST + k
		var ext: String = String(it["file"]).get_extension()
		var dst := "%s/%03d_%s_%s.%s" % [OUT, n, it["cat"], it["id"], ext]
		var bytes := FileAccess.get_file_as_bytes(CAND + "/" + it["file"])
		var out := FileAccess.open(dst, FileAccess.WRITE)
		out.store_buffer(bytes)
		out.close()
		src_log.store_line("%d\t%s\t%s\t%s\thttps://pixabay.com/ (id %s)" % [n, it["cat"], it["q"], it["path"], it["id"]])
	src_log.close()
	quit(0)


func _hamming(a: int, b: int) -> int:
	var x := a ^ b
	var c := 0
	for i in 64:   # fixed loop: a negative int never reaches 0 with >> (sign bit stays set)
		c += (x >> i) & 1
	return c


func _metrics(path: String) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path)
	var img := Image.new()
	var err := ERR_FILE_UNRECOGNIZED
	if bytes.size() > 3 and bytes[0] == 0xFF and bytes[1] == 0xD8:
		err = img.load_jpg_from_buffer(bytes)
	else:
		err = img.load_png_from_buffer(bytes)
	if err != OK or img.get_width() < 64 or img.get_height() < 64:
		return {}
	var aspect := float(img.get_width()) / img.get_height()
	if aspect < 0.55 or aspect > 1.9:
		return {}
	img.convert(Image.FORMAT_RGBA8)
	var t := img.duplicate() as Image
	t.resize(48, 48, Image.INTERPOLATE_BILINEAR)
	# composite transparency on white (thumbnail only, keeps this fast)
	for y in 48:
		for x in 48:
			var c := t.get_pixel(x, y)
			if c.a < 1.0:
				t.set_pixel(x, y, Color(1, 1, 1).lerp(Color(c.r, c.g, c.b), c.a))
	var lums: Array = []
	var sat := 0.0
	var white := 0
	var dark := 0
	var mean := 0.0
	for y in 48:
		for x in 48:
			var c := t.get_pixel(x, y)
			var l := 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
			lums.append(l)
			mean += l
			sat += c.s
			if l > 0.93:
				white += 1
			if l < 0.15:
				dark += 1
	mean /= 2304.0
	sat /= 2304.0
	var variance := 0.0
	for l in lums:
		variance += (l - mean) * (l - mean)
	var sd := sqrt(variance / 2304.0)
	var edge := 0.0
	for y in 47:
		for x in 47:
			var i := y * 48 + x
			edge += absf(lums[i] - lums[i + 1]) + absf(lums[i] - lums[i + 48])
	edge /= (47.0 * 47.0 * 2.0)
	var white_frac := white / 2304.0
	if dark / 2304.0 > 0.40:
		return {}   # mostly black: nothing readable once the dark frame/colors are separated
	if sd < 0.10 or white_frac > 0.88 or edge > 0.16 or mean < 0.30 or sat > 0.70:
		return {}
	if white_frac > 0.5 and (1.0 - white_frac) < 0.10:
		return {}   # tiny object on a blank page
	# 8x8 average hash
	var h := t.duplicate() as Image
	h.resize(8, 8, Image.INTERPOLATE_BILINEAR)
	var hv: Array = []
	var hm := 0.0
	for y in 8:
		for x in 8:
			var c := h.get_pixel(x, y)
			var l := 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
			hv.append(l)
			hm += l
	hm /= 64.0
	var hash := 0
	for i in 64:
		if hv[i] > hm:
			hash |= (1 << i)
	var score := sd * 1.0 + minf(sat, 0.5) * 0.5 + minf(edge, 0.09) * 2.0 - absf(mean - 0.6) * 0.4
	return {"score": score, "hash": hash, "complexity": edge + sat * 0.05}
