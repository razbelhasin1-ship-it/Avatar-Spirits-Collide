extends RefCounted
## Player settings, saved on the device. Static, so every screen reads the same values.

const PATH := "user://settings.cfg"
const DEFAULTS := {
	"music": 0.7, "effects": 0.9, "voice": 1.0,
	"control_size": 1.0, "control_opacity": 0.85, "right_x": 0.0, "right_y": 0.0,
	"haptics": true, "shake": 1.0, "reduced": false, "fps30": false, "hints": true, "debug": false,
	"fighter": "juno", "rival": "corin", "arena": "rink", "difficulty": "normal", "seen": [],
}

static var values: Dictionary = DEFAULTS.duplicate(true)
static var path := PATH  ## Tests point this somewhere else.


static func load_all() -> void:
	values = DEFAULTS.duplicate(true)
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return
	for key: String in DEFAULTS:
		var found: Variant = file.get_value("settings", key, DEFAULTS[key])
		# Ignore a damaged entry instead of trusting it.
		if typeof(found) == typeof(DEFAULTS[key]):
			values[key] = found


static func save_all() -> void:
	var file := ConfigFile.new()
	for key: String in values:
		file.set_value("settings", key, values[key])
	file.save(path)


static func read(key: String) -> Variant:
	return values[key]


## True once per hint, and only while hints are on.
static func first_time(hint: String) -> bool:
	var seen: Array = values.seen
	if not bool(values.hints) or hint in seen:
		return false
	seen.append(hint)
	save_all()
	return true


static func write(key: String, value: Variant) -> void:
	values[key] = value
	save_all()
