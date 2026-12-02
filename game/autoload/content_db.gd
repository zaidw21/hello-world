extends Node
## Loads levels, strings and Quran text from res://content/.
## Writers change content/ only; nothing here needs editing to add a level.

const LEVEL_INDEX := "res://content/levels/index.json"
const STRINGS_PATH := "res://content/i18n/strings.csv"
const AYAT_PATH := "res://content/quran/ayat.json"
const FALLBACK_LOCALE := "en"
const LOCALES := ["en", "hi", "ur"]

var levels: Array = []
var upcoming: Array = []   # v1 levels not built yet, shown on the map
var unlock_all := false    # playtest builds: every built level is open
var locale: String = FALLBACK_LOCALE

var _strings: Dictionary = {}  # key -> {locale: text}
var _ayat: Dictionary = {}     # "9:40" -> {arabic, audio}


func _ready() -> void:
	_load_strings()
	_load_levels()
	var ayat = _read_json(AYAT_PATH)
	if ayat is Dictionary:
		_ayat = ayat.get("ayat", {})


## Text for a string key in the current locale, falling back to English, then to the key.
func t(key: String) -> String:
	if key.is_empty():
		return ""
	var entry: Dictionary = _strings.get(key, {})
	return entry.get(locale, entry.get(FALLBACK_LOCALE, key))


## Verified Uthmani text for an ayah ("9:40"). Empty until imported from Tanzil.
func ayah(ref: String) -> Dictionary:
	return _ayat.get(ref, {})


## Every v1 level in map order: built ones plus those still to come.
func v1_slots() -> Array:
	var out: Array = []
	for level in levels:
		if level.get("v1", true):
			out.append(level)
	for u in upcoming:
		var slot: Dictionary = u.duplicate()
		slot["upcoming"] = true
		out.append(slot)
	out.sort_custom(func(a, b): return a.get("number", 0) < b.get("number", 0))
	return out


func level_by_id(id: String) -> Dictionary:
	for level in levels:
		if level.get("id") == id:
			return level
	return {}


func _load_levels() -> void:
	var index = _read_json(LEVEL_INDEX)
	if not index is Dictionary:
		return
	upcoming = index.get("upcoming", [])
	unlock_all = index.get("playtest_unlock_all", false)
	for file in index.get("levels", []):
		var level = _read_json(LEVEL_INDEX.get_base_dir().path_join(file))
		if level is Dictionary:
			levels.append(level)
	levels.sort_custom(func(a, b): return a.get("number", 0) < b.get("number", 0))


func _load_strings() -> void:
	var f := FileAccess.open(STRINGS_PATH, FileAccess.READ)
	if f == null:
		push_error("Missing strings file: %s" % STRINGS_PATH)
		return
	var header := f.get_csv_line()
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() < 2 or row[0].is_empty():
			continue
		var entry := {}
		for i in range(1, mini(row.size(), header.size())):
			if not row[i].is_empty():
				entry[header[i]] = row[i]
		_strings[row[0]] = entry


func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		push_warning("Missing content file: %s" % path)
		return null
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data == null:
		push_error("Invalid JSON: %s" % path)
	return data
