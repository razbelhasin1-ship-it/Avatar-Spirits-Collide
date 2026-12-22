extends RefCounted
## Two-thumb input as pure logic, so it can be tested with synthetic touch IDs.
## Every touch keeps one owner until release. Sizes are in 720-line units (1 dp is about 1.75 to 2.0).

const STICK_RADIUS := 95.0
const TILE := 96.0  ## Smallest target. The controls scale up if this would be under 48 dp.
const FLICK := 0.72

var size := Vector2(1600, 720)
var ui_scale := 1.0
var buttons: Dictionary = {}
var glyphs: Array[Rect2] = []
var stick := Vector2.ZERO
var stick_origin := Vector2.ZERO
var stick_down := false
var guard := false
var crouch := false
var sliding := -1
var hover := ""
var slide_at := Vector2.ZERO

var _touch: Dictionary = {}
var _events: Array = []
var _basis := Vector2.ONE
var _tick := 0
var _out := false
var _out_tick := 0
var _out_dir := Vector2i.ZERO
var _tap_dir := Vector2i.ZERO
var _tap_tick := -99
var _lit: Dictionary = {}


func _init() -> void:
	layout(size)


## `nudge` moves the right-hand cluster inward and up. `inset` keeps it clear of cut-outs.
func layout(area: Vector2, k := 1.0, nudge := Vector2.ZERO, inset := Vector4.ZERO) -> void:
	size = area
	ui_scale = k
	var spots := {"L": [300, 92, 56], "H": [190, 200, 60], "B": [76, 290, 56], "G": [94, 92, 60], "S": [205, 354, 50]}
	var room := area - Vector2(inset.z + 494.0 * k + area.x * 0.45, inset.w + 120.0 + 404.0 * k)
	var corner := area - Vector2(inset.z + clampf(nudge.x, 0.0, maxf(0.0, room.x)), inset.w + clampf(nudge.y, 0.0, maxf(0.0, room.y)))
	buttons = {}
	for name: String in spots:
		buttons[name] = {"pos": corner - Vector2(spots[name][0], spots[name][1]) * k, "r": float(spots[name][2]) * k}
	glyphs = []
	for c in [Vector2(446, 334), Vector2(348, 334), Vector2(446, 236), Vector2(348, 236)]:
		glyphs.append(Rect2(corner - (c + Vector2.ONE * TILE * 0.5) * k, Vector2.ONE * TILE * k))


## True for a moment after a tap, so the button can answer it.
func lit(name: String) -> bool:
	return _tick - int(_lit.get(name, -99)) < 6


## "L", "H", "B", "G", "S", "E0".."E3" or "".
func pick(pos: Vector2) -> String:
	for i in glyphs.size():
		if glyphs[i].has_point(pos):
			return "E%d" % i
	for name: String in buttons:
		if pos.distance_to(buttons[name].pos) <= float(buttons[name].r) * 1.12:
			return name
	return ""


func press(id: int, pos: Vector2) -> void:
	if _touch.has(id):
		return
	var hit := pick(pos)
	if hit == "":
		if pos.x < size.x * 0.45 and pos.y > size.y * 0.20 and not stick_down:
			_touch[id] = {"role": "stick"}
			stick_down = true
			stick_origin = pos
			stick = Vector2.ZERO
	elif hit.begins_with("E"):
		if sliding < 0:
			sliding = int(hit.substr(1))
			hover = hit
			slide_at = pos
			_touch[id] = {"role": "glyph"}
	elif hit == "G":
		_touch[id] = {"role": "guard", "from": pos}
		guard = true
		crouch = false
	else:
		_touch[id] = {"role": "spent"}
		_lit[hit] = _tick
		_events.append({"type": "state"} if hit == "S" else {"type": "attack", "button": hit})


func drag(id: int, pos: Vector2) -> void:
	if not _touch.has(id):
		return
	match String(_touch[id].role):
		"stick":
			stick = ((pos - stick_origin) / (STICK_RADIUS * ui_scale)).limit_length(1.0)
		"glyph":
			hover = pick(pos)
			slide_at = pos
		"guard":
			crouch = pos.y - (_touch[id].from as Vector2).y > 40.0 * ui_scale


func release(id: int, pos: Vector2, canceled := false) -> void:
	if not _touch.has(id):
		return
	var role := String(_touch[id].role)
	_touch.erase(id)
	match role:
		"stick":
			stick = Vector2.ZERO
			stick_down = false
		"guard":
			guard = false
			crouch = false
		"glyph":
			var to := pick(pos)
			if not canceled:
				if to in ["L", "H", "B"]:
					_events.append({"type": "attack", "button": to, "element": sliding})
					_lit[to] = _tick
				elif to == "E%d" % sliding:
					_events.append({"type": "switch", "element": sliding})
			sliding = -1
			hover = ""


## Pause, focus loss or a lost touch: let go of everything without issuing a command.
func cancel_all() -> void:
	for id: int in _touch.keys():
		release(id, Vector2(-1, -1), true)
	_events.clear()
	_out = false
	_tap_dir = Vector2i.ZERO


## Drops queued commands but keeps every thumb where it is, so a stick held before the start cue still works.
func flush() -> void:
	_events.clear()


## Once per simulation tick. The basis is latched while the stick is held.
func sample(toward_sign: float, depth_sign: float) -> Dictionary:
	_tick += 1
	if stick.length() < 0.25:
		_basis = Vector2(toward_sign, depth_sign)
	var s := Vector2(stick.x * _basis.x, -stick.y * _basis.y)
	_gestures(s)
	var out := {"stick": s if s.length() > 0.2 else Vector2.ZERO, "guard": guard, "crouch": crouch, "events": _events}
	_events = []
	return out


func _gestures(s: Vector2) -> void:
	if not _out and s.length() >= FLICK:
		_out = true
		_out_tick = _tick
		_out_dir = Vector2i(1 if s.x > 0.0 else -1, 0) if absf(s.x) >= absf(s.y) else Vector2i(0, 1 if s.y > 0.0 else -1)
		if guard and _out_dir.x > 0:
			_events.append({"type": "throw"})
		elif _out_dir.x != 0 and _out_dir == _tap_dir and _tick - _tap_tick <= 18:
			_events.append({"type": "dash", "dir": _out_dir.x})
			_tap_dir = Vector2i.ZERO
	elif _out and s.length() < 0.35:
		_out = false
		if _tick - _out_tick <= 11:
			if _out_dir.y != 0 and not guard:
				_events.append({"type": "sidestep", "dir": _out_dir.y})
			elif _out_dir.x != 0:
				_tap_dir = _out_dir
				_tap_tick = _tick
