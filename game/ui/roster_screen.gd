extends Control
## Ten portraits and one live model. Used twice: for your fighter and for your opponent.

signal chosen(id: String)
signal back

const Ink := preload("res://ui/ink.gd")
const Glyphs := preload("res://ui/glyphs.gd")
const Roster := preload("res://data/roster.gd")
const Settings := preload("res://data/settings.gd")
const Showcase := preload("res://ui/showcase.gd")
const LEVELS: Array[String] = ["easy", "normal", "hard"]

var rival := false
var picked := ""
var mine := ""  ## The player's fighter, when choosing an opponent.
var stand := Showcase.new()

var _tiles: Dictionary = {}
var _name := Ink.label("", 66, Ink.INK, Ink.SERIF)
var _title := Ink.label("", 30, Ink.FADED)
var _facts: Control
var _about := Ink.label("", 30)
var _demo: Button
var _go: Button
var _levels: Dictionary = {}
var _busy := false


func setup(for_rival: bool, current: String, player := "") -> void:
	rival = for_rival
	picked = current
	mine = player


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var edge := Ink.margins(self)
	add_child(Ink.parchment())
	stand.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stand.offset_bottom = -176
	# Rivals face the player's side.
	stand.yaw = PI - 0.72 if rival else 0.72
	add_child(stand)
	var head := HBoxContainer.new()
	head.position = Vector2(40 + edge.x, 26)
	head.add_theme_constant_override("separation", 28)
	add_child(head)
	var leave := Ink.button("Back", func() -> void: back.emit(), false, 28)
	leave.name = "back"
	head.add_child(leave)
	head.add_child(Ink.label("Choose your opponent" if rival else "Choose your fighter", 44, Ink.INK, Ink.SERIF))
	var words := VBoxContainer.new()
	words.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	words.position = Vector2(56 + edge.x, 0)
	words.anchor_top = 0.0
	words.anchor_bottom = 0.0
	words.offset_top = 156
	words.custom_minimum_size.x = 500
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_theme_constant_override("separation", 6)
	add_child(words)
	words.add_child(_name)
	words.add_child(_title)
	_facts = Control.new()
	_facts.custom_minimum_size = Vector2(500, 178)
	_facts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_facts.draw.connect(_draw_facts)
	words.add_child(_facts)
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_about.custom_minimum_size.x = 470
	words.add_child(_about)
	var side := VBoxContainer.new()
	side.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	side.offset_left = -336 - edge.z
	side.offset_right = -48 - edge.z
	side.offset_top = 40
	side.offset_bottom = 40
	side.add_theme_constant_override("separation", 14)
	add_child(side)
	if rival:
		side.add_child(Ink.label("Difficulty", 28, Ink.FADED, Ink.BOLD))
		for level in LEVELS:
			var b := Ink.button(level.capitalize(), _set_level.bind(level), false, 30)
			b.name = level
			b.custom_minimum_size.y = 90
			side.add_child(b)
			_levels[level] = b
		_set_level(String(Settings.read("difficulty")))
	else:
		_demo = Ink.button("See moves", _play_demo, false, 30)
		_demo.name = "demo"
		side.add_child(_demo)
	_go = Ink.button("Choose", _confirm, true, 42)
	_go.name = "choose"
	_go.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_go.offset_left = -336 - edge.z
	_go.offset_right = -48 - edge.z
	_go.offset_top = -310
	_go.offset_bottom = -198
	add_child(_go)
	_strip(edge)
	stand.started.connect(_say)
	stand.finished.connect(_say.bind(""))
	_pick(picked if _tiles.has(picked) else Roster.ORDER[0])


func _strip(edge: Vector4) -> void:
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	row.offset_left = 40 + edge.x
	row.offset_right = -40 - edge.z
	row.offset_top = -168
	row.offset_bottom = -16
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	var all: Array[String] = Roster.ORDER.duplicate()
	if rival:
		all.append("random")
	for id in all:
		var b := Button.new()
		b.name = id
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(96, 152)
		for state in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		b.pressed.connect(func() -> void:
			if Ink.press_sound.is_valid():
				Ink.press_sound.call("tap")
			_pick(id))
		b.draw.connect(_draw_tile.bind(b, id))
		row.add_child(b)
		_tiles[id] = {"button": b, "face": load("res://assets/portraits/%s.png" % id) if id != "random" else null}


func _draw_tile(b: Button, id: String) -> void:
	var on := id == picked
	var r := Rect2(Vector2(0, 0 if on else 8), Vector2(b.size.x, b.size.y - (0 if on else 8)))
	var tint: Color = Roster.ALL[id].tint if id != "random" else Ink.FADED
	b.draw_style_box(Ink.box(Ink.WASH.lerp(tint, 0.62 if on else 0.30), Ink.INK, 5 if on else 2), r)
	var inner := r.grow(-5 if on else -3)
	var name_band := Rect2(inner.position + Vector2(0, inner.size.y - 32), Vector2(inner.size.x, 32))
	if id == "random":
		b.draw_string(Ink.SERIF, r.position + Vector2(0, r.size.y * 0.62), "?", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 84, Ink.INK)
	else:
		var face: Texture2D = _tiles[id].face
		var box := Rect2(inner.position, inner.size - Vector2(0, 32))
		# Fill the tile without stretching the face.
		var k := maxf(box.size.x / face.get_width(), box.size.y / face.get_height())
		var part := box.size / k
		b.draw_texture_rect_region(face, box, Rect2(Vector2((face.get_width() - part.x) * 0.5, (face.get_height() - part.y) * 0.25), part))
		Glyphs.draw(b, int(Roster.ALL[id].native), inner.position + Vector2(20, 20), 13, Color(Ink.INK, 0.85))
	b.draw_rect(name_band, Color(Ink.INK, 0.92 if on else 0.78))
	b.draw_string(Ink.BOLD, name_band.position + Vector2(0, 24), "Random" if id == "random" else Roster.first_name(id), HORIZONTAL_ALIGNMENT_CENTER, name_band.size.x, 25, Ink.PAPER)


## Shows a note in place of the title, or the title again when there is nothing to say.
func _say(note: String) -> void:
	_title.text = note if note != "" else "Anyone but %s" % Roster.first_name(mine) if picked == "random" else String(Roster.ALL[picked].title)
	_title.add_theme_color_override("font_color", Ink.SEAL if note != "" else Ink.FADED)
	_title.add_theme_font_override("font", Ink.BOLD if note != "" else Ink.SANS)


func _pick(id: String) -> void:
	if _busy:
		return
	picked = id
	for other: String in _tiles:
		(_tiles[other].button as Button).queue_redraw()
	if id == "random":
		stand.visible = false
		_name.text = "Random"
		_about.text = "Every other Warden is equally likely. You will see who it is before the fight loads."
	else:
		stand.visible = true
		var who: Dictionary = Roster.ALL[id]
		_name.text = who.name
		_about.text = "%s: %s" % [who.signature, who.about]
		stand.present(id, "", rival and id == mine)
	_say("Mirror match, second colours" if rival and id == mine else "")
	_facts.queue_redraw()


## Native element, specialty and ultimate form, each with a mark that does not rely on colour.
func _draw_facts() -> void:
	if picked == "random":
		return
	var who: Dictionary = Roster.ALL[picked]
	var native := int(who.native)
	var rows := [["Native element", Glyphs.NAMES[native]], ["Specialty", who.specialty], ["Ultimate", Roster.form(picked)]]
	for i in 3:
		var y := 26.0 + i * 58.0
		_facts.draw_string(Ink.SANS, Vector2(62, y), rows[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 23, Ink.FADED)
		_facts.draw_string(Ink.BOLD, Vector2(62, y + 27), rows[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 31, Ink.INK)
		var c := Vector2(26, y + 8)
		if i == 0:
			_facts.draw_circle(c, 25, Ink.INK)
			Glyphs.draw(_facts, native, c, 16, Glyphs.COLORS[native])
		elif i == 1:
			_facts.draw_arc(c, 19, 0, TAU, 30, Ink.INK, 3.5, true)
			_facts.draw_circle(c, 7, Ink.INK)
		elif who.orrery:
			# Orbiting layers.
			_facts.draw_circle(c, 6, Ink.INK)
			for k in 2:
				_facts.draw_set_transform(c, 0.5 + k * 1.6, Vector2(1.0, 0.42))
				_facts.draw_arc(Vector2.ZERO, 24, 0, TAU, 34, Ink.INK, 4.0, true)
			_facts.draw_set_transform(Vector2.ZERO)
		else:
			# A single clear light.
			_facts.draw_circle(c, 9, Ink.INK)
			for k in 8:
				var d := Vector2.from_angle(TAU * k / 8.0)
				_facts.draw_line(c + d * 14, c + d * 23, Ink.INK, 3.5, true)


func _play_demo() -> void:
	stand.demo()


func _set_level(level: String) -> void:
	Settings.write("difficulty", level)
	for each: String in _levels:
		Ink.choose(_levels[each], each == level)


func _confirm() -> void:
	if _busy:
		return
	if picked != "random":
		chosen.emit(picked)
		return
	# Uniform among the other nine, and shown before anything loads.
	var pool: Array[String] = Roster.ORDER.duplicate()
	pool.erase(mine)
	var id: String = pool.pick_random()
	_pick(id)
	_busy = true
	_say("Your opponent")
	_go.disabled = true
	await get_tree().create_timer(1.3).timeout
	chosen.emit(id)
