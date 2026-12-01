extends SceneTree
## Converts pictures in tools/src_images (sorted by file name) into stage PNGs
## levels/art/NN.png starting at START_LEVEL. Run build_levels.gd afterwards.
##   godot --headless --path . --script tools/img_to_stage.gd
## Rules (see RULES.md): max 64x50 incl. 2-tile flat background border, <= COLORS picture colors.

const SRC_DIR := "res://tools/src_images"
const START_LEVEL := 11
const MAX_W := 64
const MAX_H := 50
const PAD := 2
const FRAME := Color("1e2233")  # same dark frame on every stage
const COLORS := 15
const CONTRAST := 1.25
const SATURATION := 1.3


func _init() -> void:
	var files: Array = []
	for f in DirAccess.get_files_at(SRC_DIR):
		var ext := f.get_extension().to_lower()
		if ext == "jpg" or ext == "jpeg" or ext == "png":
			files.append(f)
	files.sort()
	for i in files.size():
		var n := START_LEVEL + i
		var out := "res://levels/art/%02d.png" % n
		var info := _convert(SRC_DIR + "/" + files[i], out)
		print("level %d <- %s : %s" % [n, files[i], info])
	quit(0)


func _load(path: String) -> Image:
	var bytes := FileAccess.get_file_as_bytes(path)
	var img := Image.new()
	if bytes.size() > 3 and bytes[0] == 0xFF and bytes[1] == 0xD8:
		img.load_jpg_from_buffer(bytes)
	else:
		img.load_png_from_buffer(bytes)
	return img


func _convert(src: String, dst: String) -> String:
	var img := _load(src)
	img.convert(Image.FORMAT_RGB8)
	var bw := MAX_W - 2 * PAD
	var bh := MAX_H - 2 * PAD
	var s := minf(float(bw) / img.get_width(), float(bh) / img.get_height())
	var w := maxi(1, roundi(img.get_width() * s))
	var h := maxi(1, roundi(img.get_height() * s))
	img.resize(w, h, Image.INTERPOLATE_LANCZOS)
	var px: Array = []
	for y in h:
		for x in w:
			var c := img.get_pixel(x, y)
			# boost contrast and saturation so shapes survive the color reduction
			c.s = clampf(c.s * SATURATION, 0.0, 1.0)
			c.r = clampf((c.r - 0.5) * CONTRAST + 0.5, 0.0, 1.0)
			c.g = clampf((c.g - 0.5) * CONTRAST + 0.5, 0.0, 1.0)
			c.b = clampf((c.b - 0.5) * CONTRAST + 0.5, 0.0, 1.0)
			px.append(Vector3(c.r, c.g, c.b))
	var pal := _median_cut(px, COLORS)
	var bg := FRAME
	# keep picture colors visibly different from the dark frame
	for i in pal.size():
		var pc: Vector3 = pal[i]
		var fv := Vector3(bg.r, bg.g, bg.b)
		var tries := 0
		while pc.distance_to(fv) < 0.16 and tries < 8:
			pc = pc.lerp(Vector3.ONE, 0.12)
			tries += 1
		pal[i] = pc
	var out := Image.create(w + 2 * PAD, h + 2 * PAD, false, Image.FORMAT_RGBA8)
	out.fill(bg)
	for y in h:
		for x in w:
			var v: Vector3 = px[y * w + x]
			out.set_pixel(x + PAD, y + PAD, _nearest(pal, v))
	out.save_png(ProjectSettings.globalize_path(dst))
	if OS.has_environment("STAGE_PREVIEW_DIR"):
		var big := out.duplicate() as Image
		big.resize(out.get_width() * 8, out.get_height() * 8, Image.INTERPOLATE_NEAREST)
		big.save_png(OS.get_environment("STAGE_PREVIEW_DIR") + "/" + dst.get_file())
	return "%dx%d tiles=%d colors=%d bg=#%s" % [out.get_width(), out.get_height(), out.get_width() * out.get_height(), pal.size() + 1, bg.to_html(false)]


func _nearest(pal: Array, v: Vector3) -> Color:
	var best := 0
	var bd := 1e9
	for i in pal.size():
		var d := v.distance_squared_to(pal[i])
		if d < bd:
			bd = d
			best = i
	var p: Vector3 = pal[best]
	return Color(p.x, p.y, p.z)


func _median_cut(px: Array, k: int) -> Array:
	var boxes: Array = [px.duplicate()]
	while boxes.size() < k:
		# split the box with the largest color range
		var bi := -1
		var br := 0.0
		var bax := 0
		for i in boxes.size():
			var b: Array = boxes[i]
			if b.size() < 2:
				continue
			for ax in 3:
				var lo := 1e9
				var hi := -1e9
				for v in b:
					lo = minf(lo, v[ax])
					hi = maxf(hi, v[ax])
				var r := (hi - lo) * sqrt(float(b.size()))
				if r > br:
					br = r
					bi = i
					bax = ax
		if bi < 0 or br <= 0.0:
			break
		var box: Array = boxes[bi]
		box.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a[bax] < b[bax])
		var mid := box.size() / 2
		boxes[bi] = box.slice(0, mid)
		boxes.append(box.slice(mid))
	var pal: Array = []
	for b in boxes:
		var sum := Vector3.ZERO
		for v in b:
			sum += v
		pal.append(sum / float(b.size()))
	return pal
