extends Control
## Start scene: title + START button -> stage select.

const UI := preload("res://scripts/ui.gd")


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	UI.background(self)

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 28)
	add_child(box)

	box.add_child(UI.make_label("PICTURE", 104, Color("1e2233")))
	box.add_child(UI.make_label("REMOVE", 104, Color("d9820b")))
	box.add_child(UI.make_label("Pixel Ant Puzzle", 34, Color("1e2233", 0.7)))

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 80)
	box.add_child(gap)

	var start := UI.make_button("START", Vector2(440, 130), UI.ACCENT, 56)
	start.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	start.pressed.connect(func(): get_tree().change_scene_to_file(GameData.SCENE_SELECT))
	box.add_child(start)
