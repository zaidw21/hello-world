extends Node
## Player progress, stored locally first. No streaks, no lives.

const SAVE_PATH := "user://progress.json"

var completed: Array = []   # level ids
var codex: Array = []       # ayah refs, in the order collected
var settings := {
	"locale": "en",
	"music": false,         # off by default: voice and ambient sound only
	"ambience": true,       # soft wind; players can switch it off
	"text_scale": 1.0,
	"narration_speed": 1.0,
}
var current_level: Dictionary = {}


func _ready() -> void:
	load_progress()
	ContentDB.locale = settings.locale


func is_unlocked(level_id: String) -> bool:
	if OS.is_debug_build() or ContentDB.unlock_all:
		return true
	var levels := ContentDB.levels
	for i in levels.size():
		if levels[i].get("id") == level_id:
			return i == 0 or completed.has(levels[i - 1].get("id"))
	return false


func complete_level(level_id: String) -> void:
	if not completed.has(level_id):
		completed.append(level_id)
	save_progress()


func collect_ayah(ref: String) -> void:
	if not codex.has(ref):
		codex.append(ref)
	save_progress()


func set_locale(code: String) -> void:
	settings.locale = code
	ContentDB.locale = code
	save_progress()


func save_progress() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		push_error("Could not save progress")
		return
	f.store_string(JSON.stringify({"completed": completed, "codex": codex, "settings": settings}))


func load_progress() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if data is Dictionary:
		completed = data.get("completed", [])
		codex = data.get("codex", [])
		settings.merge(data.get("settings", {}), true)
