extends Control
## Stage select scene: one button per level. Locked / open / cleared are color coded.

const UI := preload("res://scripts/ui.gd")
const COLUMNS := 3

var buttons: Array[Button] = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	UI.background(self)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 40)
	margin.add_child(box)

	box.add_child(UI.make_label("STAGES", 72, Color("1e2233")))

	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 24)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(grid)

	for n in range(1, GameData.MAX_LEVEL + 1):
		var color := UI.PANEL
		if GameData.is_cleared(n):
			color = UI.GOOD
		elif GameData.is_unlocked(n):
			color = UI.ACCENT
		var b := UI.make_button(str(n), Vector2(190, 150), color, 64)
		b.disabled = not GameData.is_unlocked(n)
		b.pressed.connect(GameData.start_level.bind(n))
		grid.add_child(b)
		buttons.append(b)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(spacer)

	var back := UI.make_button("BACK", Vector2(260, 90), UI.PANEL, 40)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func(): get_tree().change_scene_to_file(GameData.SCENE_TITLE))
	box.add_child(back)
