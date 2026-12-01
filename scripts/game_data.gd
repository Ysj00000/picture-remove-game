extends Node
## Autoload "GameData": progress that survives scene changes and app restarts.

const MAX_LEVEL := 300
## DEV ONLY: true opens every stage for testing. Set back to false before release
## (tests/run_scenes.gd's unlock-chain check fails while this is true).
const DEV_UNLOCK_ALL := false
const SAVE_PATH := "user://save.cfg"
const SCENE_TITLE := "res://scenes/title.tscn"
const SCENE_SELECT := "res://scenes/stage_select.tscn"
const SCENE_GAME := "res://scenes/game.tscn"

var current_level := 1          # level the game scene will load
var cleared: Dictionary = {}    # level number -> true
var save_enabled := true        # tests switch this off so they never touch real progress


func _ready() -> void:
	_load()


## Android back button / swipe: game -> stage select -> title -> quit.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		var scene := get_tree().current_scene
		var path := scene.scene_file_path if scene != null else ""
		if path == SCENE_GAME:
			get_tree().change_scene_to_file(SCENE_SELECT)
		elif path == SCENE_SELECT:
			get_tree().change_scene_to_file(SCENE_TITLE)
		else:
			get_tree().quit()


func is_cleared(n: int) -> bool:
	return cleared.has(n)


## Level 1 is always open; every other level opens once the previous one is cleared.
func is_unlocked(n: int) -> bool:
	if DEV_UNLOCK_ALL:
		return true
	return n == 1 or cleared.has(n - 1)


func complete(n: int) -> void:
	cleared[n] = true
	_save()


func start_level(n: int) -> void:
	current_level = clampi(n, 1, MAX_LEVEL)
	get_tree().change_scene_to_file(SCENE_GAME)


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	for v in cfg.get_value("progress", "cleared", []):
		cleared[int(v)] = true
	# older saves only stored "next level to play": treat everything before it as cleared
	if cleared.is_empty() and cfg.has_section_key("progress", "level"):
		for n in range(1, int(cfg.get_value("progress", "level")) ):
			cleared[n] = true


func _save() -> void:
	if not save_enabled:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "cleared", cleared.keys())
	cfg.save(SAVE_PATH)
