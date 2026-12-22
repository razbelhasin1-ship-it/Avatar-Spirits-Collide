extends Control
## Everything read at a glance during a fight: health, element, meter, clock, rounds, combo, captions and hints.

const Glyphs := preload("res://ui/glyphs.gd")
const Ink := preload("res://ui/ink.gd")
const Roster := preload("res://data/roster.gd")
const Duel := preload("res://sim/duel.gd")
const Fighter := preload("res://sim/fighter.gd")

const DARK := Color(0.07, 0.055, 0.10, 0.80)
const SKEW := 16.0

var ids: Array[String] = ["juno", "corin"]
var health: Array[float] = [1.0, 1.0]
var ghost: Array[float] = [1.0, 1.0]
var meter: Array[float] = [0.0, 0.0]
var power: Array[float] = [0.0, 0.0]
var spent: Array[bool] = [false, false]
var element: Array[int] = [0, 0]
var wins: Array[int] = [0, 0]
var seconds := 60
var caption := ""
var skip_visible := false
var hint_text := ""
var pause_visible := true
var quiet := false  ## The opening keeps the frame clear of bars.

var _margin := Vector4.ZERO
var _combo: Array[int] = [0, 0]
var _combo_time: Array[float] = [0.0, 0.0]
var _tag: Array[String] = ["", ""]
var _tag_time: Array[float] = [0.0, 0.0]
var _wait: Array[float] = [0.0, 0.0]
var _caption_left := 0.0
var _caption_age := 0.0
var _settled := -1.0  ## Seconds since the result moved down to the corner, out of the winner's way.
var _hint_left := 0.0
var _banner := ""
var _banner_left := 0.0
var _card := -1
var _card_age := 0.0
var _heads: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _marked := false
var _mark_left := 0.0
var _time := 0.0
var _slide := 1.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(func() -> void: _margin = Ink.margins(self))
	_margin = Ink.margins(self)


func setup(fighter_ids: Array[String]) -> void:
	ids = fighter_ids


func new_round(number: int, opening: bool) -> void:
	caption = ""
	_caption_left = 0.0
	_banner = "" if opening else "Round %d" % number
	_banner_left = 0.0 if opening else 1.2
	skip_visible = opening
	_card = -1
	_combo_time.assign([0.0, 0.0])
	_tag_time.assign([0.0, 0.0])
	ghost.assign([1.0, 1.0])


## Large centred words. The start cue uses this at the same moment as the voice.
func say(text: String, hold: float) -> void:
	caption = text
	_caption_left = hold
	_caption_age = 0.0
	_settled = -1.0
	skip_visible = false
	_banner_left = 0.0
	_card = -1
	if text == "Begin!":
		_mark_left = 2.2


## The match result leaves the middle of the frame for the lower left corner and stays there.
func settle_caption() -> void:
	_settled = 0.0


## Name card during a ready motion.
func introduce(who: int) -> void:
	_card = who
	_card_age = 0.0


func hint(text: String, hold := 7.0) -> void:
	hint_text = text
	_hint_left = hold


func hint_open() -> bool:
	return _hint_left > 0.0


func close_hint() -> void:
	_hint_left = minf(_hint_left, 0.15)


## Touch areas that belong to the HUD rather than to a thumb control.
func zones() -> Dictionary:
	var out := {}
	if pause_visible:
		out["pause"] = Rect2(size.x * 0.5 - 52, 84, 104, 96)
	if _hint_left > 0.0:
		var strip := _hint_rect()
		out["hint"] = Rect2(strip.end.x - 100, strip.position.y - 16, 116, strip.size.y + 32)
	return out


func follow(duel: Duel) -> void:
	for i in 2:
		var f := duel.fighters[i]
		var now := f.health / Fighter.MAX_HEALTH
		if now < health[i]:
			_wait[i] = 0.45
		health[i] = now
		meter[i] = f.meter / Fighter.MAX_METER
		power[i] = float(f.power_ticks) / Duel.POWER_TICKS
		spent[i] = f.power_used and f.power_ticks == 0
		element[i] = f.element
		wins[i] = duel.wins[i]
		var hits := duel.fighters[1 - i].combo_hits
		if hits >= 2:
			_combo[i] = hits
			_combo_time[i] = 1.2
	seconds = ceili(duel.clock / 60.0)


func on_events(events: Array[Dictionary], _duel: Duel) -> void:
	for e in events:
		var who := int(e.who)
		match String(e.type):
			"contact":
				if e.outcome == "hit" and bool(e.counter):
					_note(who, "Counter")
				elif e.outcome == "deflect":
					_note(1 - who, "Redirected")
				elif bool(e.get("precise", false)):
					_note(1 - who, "Precise guard")
			"throw_break":
				_note(who, "Broke free")


func _note(who: int, text: String) -> void:
	_tag[who] = text
	_tag_time[who] = 1.0


## `heads` in screen space. A mirror match keeps its markers for the whole round.
func place_markers(camera: Camera3D, at: Array[Vector3], mirror: bool) -> void:
	_marked = mirror
	for i in 2:
		_heads[i] = camera.unproject_position(at[i] + Vector3(0, 2.05, 0))


func _process(delta: float) -> void:
	_time += delta
	for i in 2:
		_wait[i] = maxf(0.0, _wait[i] - delta)
		if _wait[i] <= 0.0 or ghost[i] < health[i]:
			ghost[i] = maxf(health[i], ghost[i] - delta * 0.55)
		_combo_time[i] = maxf(0.0, _combo_time[i] - delta)
		_tag_time[i] = maxf(0.0, _tag_time[i] - delta)
	_caption_left = maxf(0.0, _caption_left - delta)
	_caption_age += delta
	if _settled >= 0.0:
		_settled += delta
	_banner_left = maxf(0.0, _banner_left - delta)
	_hint_left = maxf(0.0, _hint_left - delta)
	_mark_left = maxf(0.0, _mark_left - delta)
	_card_age += delta
	queue_redraw()


## A bar whose inner end is cut at an angle. `from` and `to` run outward to inward, 0 to 1.
func _bar(i: int, outer: float, width: float, y: float, h: float, to: float, color: Color, skew := SKEW) -> void:
	var length := width * to
	if length < 1.0:
		return
	var s := minf(skew, length)
	var k := 1.0 if i == 0 else -1.0
	draw_colored_polygon(PackedVector2Array([Vector2(outer, y), Vector2(outer + length * k, y), Vector2(outer + (length - s) * k, y + h), Vector2(outer, y + h)]), color)


func _text(font: Font, at: Vector2, words: String, tall: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, rim := 6) -> void:
	draw_string_outline(font, at, words, align, width, tall, rim, Color(0.06, 0.05, 0.09, color.a * 0.85))
	draw_string(font, at, words, align, width, tall, color)


func _draw() -> void:
	var w := size.x
	var bar := (w - _margin.x - _margin.z) * 0.5 - 178.0
	var mid := w * 0.5
	_slide = move_toward(_slide, 0.0 if quiet else 1.0, get_process_delta_time() * 4.0)
	if _slide > 0.0:
		draw_set_transform(Vector2(0, -150.0 * (1.0 - _slide) * (1.0 - _slide)))
		for i in 2:
			_side(i, _margin.x + 96.0 if i == 0 else w - _margin.z - 96.0, bar)
		draw_colored_polygon(PackedVector2Array([Vector2(mid - 62, 14), Vector2(mid + 62, 14), Vector2(mid + 46, 78), Vector2(mid - 46, 78)]), DARK)
		draw_string(Ink.SERIF, Vector2(mid - 60, 64), str(seconds), HORIZONTAL_ALIGNMENT_CENTER, 120, 52, Color("ff9a5c") if seconds <= 10 else Ink.PAPER)
		draw_set_transform(Vector2.ZERO)
	if pause_visible:
		draw_circle(Vector2(mid, 122), 27, Color(DARK, 0.55))
		for k in [-1, 1]:
			draw_rect(Rect2(mid + k * 8 - 3.5, 110, 7, 24), Color(Ink.PAPER, 0.85))
	_markers()
	_captions()


func _side(i: int, outer: float, bar: float) -> void:
	var k := 1.0 if i == 0 else -1.0
	var y := 26.0
	_bar(i, outer - 5 * k, bar + 10, y - 5, 40, 1.0, DARK)
	_bar(i, outer, bar, y, 30, ghost[i], Color("c2503f"))
	var low := health[i] <= 0.3
	var fill := Color("f2e6c8") if not low else Color("f39a4e").lerp(Color("ffd9a0"), 0.5 + 0.5 * sin(_time * 7.0))
	_bar(i, outer, bar, y, 30, health[i], fill)
	_bar(i, outer, bar, y + 24, 6, health[i], Color(Roster.ALL[ids[i]].tint, 0.95), 4.0)
	# Meter: fills, waits, drains during the Fourfold State, then stays empty for the round.
	_bar(i, outer, bar * 0.62, 66, 11, 1.0, Color(DARK, 0.75), 6.0)
	if power[i] > 0.0:
		_bar(i, outer, bar * 0.62, 66, 11, power[i], Color.WHITE, 6.0)
	elif not spent[i]:
		var full := meter[i] >= 1.0
		_bar(i, outer, bar * 0.62, 66, 11, meter[i], Color("ffe9a8").lerp(Color.WHITE, 0.5 + 0.5 * sin(_time * 6.0)) if full else Color("8fb8d8"), 6.0)
	for r in 2:
		var c := Vector2(outer + (bar - 34.0 - r * 30.0) * k, 72)
		var gem := PackedVector2Array([c + Vector2(0, -11), c + Vector2(11, 0), c + Vector2(0, 11), c + Vector2(-11, 0)])
		draw_colored_polygon(gem, Color("ffe9a8") if wins[i] > r else Color(DARK, 0.8))
		gem.append(gem[0])
		draw_polyline(gem, Color(Ink.PAPER, 0.7), 2.0, true)
	# The element in use, repeated away from the thumbs.
	var g := Vector2(outer - 50.0 * k, 48)
	draw_circle(g, 38, DARK)
	draw_arc(g, 38, 0, TAU, 40, Color(Glyphs.COLORS[element[i]], 0.9), 3.0, true)
	Glyphs.draw(self, element[i], g, 23, Glyphs.COLORS[element[i]])
	var align := HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
	var left := outer if i == 0 else outer - bar
	_text(Ink.SERIF, Vector2(left, 106), Roster.ALL[ids[i]].name, 27, Ink.PAPER, align, bar)
	var edge := outer - 60.0 * k
	left = edge if i == 0 else edge - 420.0
	if _combo_time[i] > 0.0:
		var pop := 1.0 + 0.25 * clampf((_combo_time[i] - 1.05) / 0.15, 0.0, 1.0)
		_text(Ink.SERIF, Vector2(left, 214), "%d hits" % _combo[i], int(58 * pop), Color(Ink.PAPER, minf(1.0, _combo_time[i] * 3.0)), align, 420, 10)
	if _tag_time[i] > 0.0:
		_text(Ink.BOLD, Vector2(left, 254), _tag[i], 32, Color(Color("ffd98a"), minf(1.0, _tag_time[i] * 3.0)), align, 420, 8)


func _markers() -> void:
	for i in 2:
		var alpha := 1.0 if _marked else minf(1.0, _mark_left) if i == 0 else 0.0
		if alpha <= 0.0 or caption != "" and _caption_left > 2.0:
			continue
		var p := _heads[i] + Vector2(0, 3.0 * sin(_time * 3.0))
		var tone := Color("8fe0ff") if i == 0 else Color("ffb48a")
		_text(Ink.BOLD, p + Vector2(-60, -20), "You" if i == 0 else "Rival", 27, Color(tone, alpha), HORIZONTAL_ALIGNMENT_CENTER, 120)
		draw_colored_polygon(PackedVector2Array([p + Vector2(-11, -12), p + Vector2(11, -12), p + Vector2(0, 2)]), Color(tone, alpha))


func _captions() -> void:
	var w := size.x
	if _banner_left > 0.0:
		_text(Ink.SERIF, Vector2(0, size.y * 0.40), _banner, 64, Color(Ink.PAPER, minf(1.0, _banner_left * 3.0)), HORIZONTAL_ALIGNMENT_CENTER, w, 12)
	if _settled >= 0.0:
		var out := clampf(1.0 - _settled * 5.0, 0.0, 1.0)
		if out > 0.0:
			_text(Ink.SERIF, Vector2(0, size.y * 0.40), caption, 104, Color(Ink.PAPER, out), HORIZONTAL_ALIGNMENT_CENTER, w, 18)
		var k := clampf(_settled * 3.0 - 0.6, 0.0, 1.0)
		var cut := caption.find(" win")
		var x := _margin.x + 60.0 - 40.0 * (1.0 - k)
		_text(Ink.SERIF, Vector2(x, size.y - 104), caption.left(cut), 92, Color(Ink.PAPER, k), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14)
		_text(Ink.SERIF, Vector2(x, size.y - 50), caption.substr(cut + 1), 46, Color(Ink.PAPER, k), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10)
	elif _caption_left > 0.0:
		var appear := clampf(_caption_age / 0.12, 0.0, 1.0)
		var tall := int(lerpf(128.0, 104.0, appear))
		_text(Ink.SERIF, Vector2(0, size.y * 0.40), caption, tall, Color(Ink.PAPER, appear * minf(1.0, _caption_left * 3.0)), HORIZONTAL_ALIGNMENT_CENTER, w, 18)
	if _card >= 0 and _card_age < 1.15:
		var k := minf(1.0, _card_age * 6.0) * minf(1.0, (1.15 - _card_age) * 6.0)
		var align := HORIZONTAL_ALIGNMENT_LEFT if _card == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		var x := (_margin.x + 70.0) if _card == 0 else w - _margin.z - 70.0 - 700.0
		x += (1.0 - k) * (-40.0 if _card == 0 else 40.0)
		_text(Ink.SERIF, Vector2(x, size.y - 116), Roster.ALL[ids[_card]].name, 62, Color(Ink.PAPER, k), align, 700, 12)
		_text(Ink.SANS, Vector2(x, size.y - 74), "%s, %s" % [Roster.ALL[ids[_card]].title, Glyphs.NAMES[int(Roster.ALL[ids[_card]].native)].to_lower()], 32, Color(Ink.PAPER, k), align, 700, 8)
	if skip_visible:
		_text(Ink.SANS, Vector2(0, size.y - 26), "Tap to skip", 26, Color(Ink.PAPER, 0.75), HORIZONTAL_ALIGNMENT_CENTER, w)
	if _hint_left > 0.0:
		var strip := _hint_rect()
		var fade := minf(1.0, _hint_left * 5.0)
		draw_style_box(Ink.box(Color(Ink.PAPER, 0.94 * fade), Color(Ink.INK, fade), 2), strip)
		draw_multiline_string(Ink.BOLD, strip.position + Vector2(26, 34), hint_text, HORIZONTAL_ALIGNMENT_LEFT, strip.size.x - 116, 27, 2, Color(Ink.INK, fade))
		var c := Vector2(strip.end.x - 44, strip.get_center().y)
		for d in [Vector2(10, 10), Vector2(10, -10)]:
			draw_line(c - d, c + d, Color(Ink.INK, fade), 4.0, true)


func _hint_rect() -> Rect2:
	return Rect2(size.x * 0.5 - 370, size.y - 104, 640, 84)
