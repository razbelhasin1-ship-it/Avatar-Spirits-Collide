extends Control
## Every command with its input, its name and a short live example.

signal back

const Ink := preload("res://ui/ink.gd")
const Glyphs := preload("res://ui/glyphs.gd")
const Moves := preload("res://sim/moves.gd")
const Roster := preload("res://data/roster.gd")
const Showcase := preload("res://ui/showcase.gd")

const BASICS := [
	["Circle", "Hold the stick up or down", "Walk around your rival. Attacks aim once, then commit, so circling beats straight lines."],
	["Sidestep", "Flick the stick up or down", "One quick step off the line. Wide sweeps still catch it."],
	["Dash", "Tap the stick twice, toward or away", "Close in or make room."],
	["Guard", "Hold Guard", "Stops high and middle attacks. Guarding just in time recovers faster and fills more of your ring."],
	["Low guard", "Hold Guard, slide down", "Stops low attacks and ducks high ones. Middle attacks get through."],
	["Throw", "Hold Guard, flick toward", "Beats a guard at close range."],
	["Break a throw", "Tap Guard when grabbed", "A fresh tap right away pushes you both apart."],
	["Switch and strike", "Slide from an element to an attack", "Changes element and attacks with one thumb movement. Let go on the element to only switch."],
	["Four-element route", "Each slide after the hit before it", "Water Weave, Earth toward and Heavy, Air Weave, Fire Heavy."],
	["Fourfold State", "Tap the full ring", "Nine seconds, once a round. Everything reaches further and Weave becomes a great technique."],
]
const INPUTS := {"L": [0, "Light"], "L2": [0, "Light, Light"], "RL": [-1, "Light"], "H": [0, "Heavy"], "FH": [1, "Heavy"], "RH": [-1, "Heavy"], "B": [0, "Weave"], "FB": [1, "Weave"], "RB": [-1, "Weave"], "BX": [0, "Weave in the Fourfold State"]}

var who := "juno"
var rival := "corin"
var tab := 4  ## 0 to 3 are the elements, 4 is the basics.
var row := 7
var stand := Showcase.new()

var _tabs: Array[Button] = []
var _list := GridContainer.new()
var _rows: Array[Button] = []
var _title := Ink.label("", 38, Ink.INK, Ink.SERIF)
var _words := Ink.label("", 27)


func setup(fighter: String, other: String) -> void:
	who = fighter
	rival = other


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var edge := Ink.margins(self)
	add_child(Ink.parchment())
	var head := HBoxContainer.new()
	head.set_anchors_preset(Control.PRESET_TOP_WIDE)
	head.offset_left = 40 + edge.x
	head.offset_right = -40 - edge.z
	head.offset_top = 22
	head.offset_bottom = 114
	head.add_theme_constant_override("separation", 12)
	add_child(head)
	var leave := Ink.button("Back", func() -> void: back.emit(), false, 28)
	leave.name = "back"
	head.add_child(leave)
	var space := Control.new()
	space.custom_minimum_size.x = 14
	head.add_child(space)
	for i in [4, 0, 1, 2, 3]:
		var b := Ink.button("Basics" if i == 4 else "", _open.bind(i), false, 30)
		b.name = "tab%d" % i
		b.custom_minimum_size.x = 170 if i == 4 else 128
		if i < 4:
			b.draw.connect(func() -> void: Glyphs.draw(b, i, b.size * 0.5, 25, Glyphs.COLORS[i] if i == tab else Glyphs.COLORS[i].darkened(0.35)))
		head.add_child(b)
		_tabs.append(b)
	_list.columns = 2
	_list.set_anchors_preset(Control.PRESET_FULL_RECT)
	_list.anchor_right = 0.56
	_list.offset_left = 40 + edge.x
	_list.offset_top = 128
	_list.offset_bottom = -22
	_list.add_theme_constant_override("h_separation", 12)
	_list.add_theme_constant_override("v_separation", 10)
	add_child(_list)
	for i in 10:
		var b := Ink.button("", _choose.bind(i), false, 27)
		b.name = "row%d" % i
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		b.draw.connect(_draw_row.bind(b, i))
		_list.add_child(b)
		_rows.append(b)
	var side := VBoxContainer.new()
	side.set_anchors_preset(Control.PRESET_FULL_RECT)
	side.anchor_left = 0.56
	side.offset_left = 28
	side.offset_right = -40 - edge.z
	side.offset_top = 128
	side.offset_bottom = -22
	side.add_theme_constant_override("separation", 8)
	add_child(side)
	var frame := PanelContainer.new()
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.add_theme_stylebox_override("panel", Ink.box(Color(Ink.WASH, 0.75), Ink.INK, 2, Vector2(4, 4)))
	side.add_child(frame)
	stand.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stand.yaw = 0.16
	stand.distance = 7.4
	frame.add_child(stand)
	side.add_child(_title)
	_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_words.custom_minimum_size.y = 104
	side.add_child(_words)
	stand.present(who, rival)
	_open(4)


func _open(i: int) -> void:
	tab = i
	for n in _tabs.size():
		Ink.choose(_tabs[n], [4, 0, 1, 2, 3][n] == tab)
		_tabs[n].queue_redraw()
	_choose(7 if tab == 4 else 0)


func _move(i: int) -> Dictionary:
	var command: String = Moves.COMMANDS[i]
	var native := int(Roster.ALL[who].native)
	if command == "FB" and tab == native:
		return Moves.get_move("sig." + who)
	return Moves.get_move(Moves.ELEMENT_KEYS[tab] + "." + command)


func _choose(i: int) -> void:
	row = i
	for n in 10:
		Ink.choose(_rows[n], n == row)
		_rows[n].queue_redraw()
	if tab == 4:
		_title.text = BASICS[i][0]
		_words.text = BASICS[i][2]
		_basic(i)
	else:
		var m := _move(i)
		_title.text = m.name
		_words.text = describe(m)
		_example(m)


func _draw_row(b: Button, i: int) -> void:
	var tint := Ink.PAPER if i == row else Ink.INK
	var faint := Color(tint, 0.75)
	var x := 22.0
	var mid := b.size.y * 0.5
	if tab == 4:
		b.draw_string(Ink.BOLD, Vector2(x, mid - 6), BASICS[i][0], HORIZONTAL_ALIGNMENT_LEFT, b.size.x - 30, 29, tint)
		b.draw_string(Ink.SANS, Vector2(x, mid + 24), BASICS[i][1], HORIZONTAL_ALIGNMENT_LEFT, b.size.x - 30, 24, faint)
		return
	var m := _move(i)
	var own: bool = m.has("who") and String(m.who) == who
	b.draw_string(Ink.BOLD, Vector2(x, mid - 6), m.name, HORIZONTAL_ALIGNMENT_LEFT, b.size.x - 30, 29, tint)
	if own:
		b.draw_string(Ink.BOLD, Vector2(0, mid - 6), "Signature", HORIZONTAL_ALIGNMENT_RIGHT, b.size.x - 18, 22, Color("ffb38a") if i == row else Ink.SEAL)
	var input: Array = INPUTS[Moves.COMMANDS[i]]
	if int(input[0]) != 0:
		# An arrow toward or away, then the button.
		var d := float(input[0])
		var c := Vector2(x + 15, mid + 17)
		b.draw_line(c - Vector2(13, 0), c + Vector2(13, 0), faint, 4.0, true)
		b.draw_colored_polygon(PackedVector2Array([c + Vector2(17 * d, 0), c + Vector2(5 * d, -9), c + Vector2(5 * d, 9)]), faint)
		x += 40
	b.draw_string(Ink.SANS, Vector2(x, mid + 25), ("Toward, " if int(input[0]) > 0 else "Away, " if int(input[0]) < 0 else "") + String(input[1]), HORIZONTAL_ALIGNMENT_LEFT, b.size.x - x - 8, 24, faint)


## Built from the same data the simulation uses, so it cannot disagree with the game.
static func describe(m: Dictionary) -> String:
	var words: Array[String] = []
	match int(m.kind):
		Moves.Kind.DEFLECT:
			return "Turns aside high and middle strikes for a moment. Lows, throws and travelling attacks get through."
		Moves.Kind.BARRIER:
			return "Raises a slab that stops one travelling attack. It crumbles after about a second."
		Moves.Kind.PROJECTILE:
			words.append("Travels in a straight line.")
		Moves.Kind.PILLAR:
			words.append("Erupts where your rival stood when the ground marked them.")
		Moves.Kind.SWEEP:
			words.append("Sweeps %d degrees, so it catches sidesteps." % int(m.arc))
	if String(m.name) in ["Blowpipe Slip", "Late Lantern"]:
		words.append("Changes height between hits.")
	else:
		words.append(["High, so a low guard ducks it.", "Middle, so it beats a low guard.", "Low, so it beats a standing guard."][int(m.height)])
	if float(m.launch) > 0.0:
		words.append("Launches.")
	if float(m.pull_to) > 0.0:
		words.append("Pulls your rival in.")
	if bool(m.hold):
		words.append("Holds a falling rival in the air once.")
	if int(m.hits) > 1:
		words.append("%d hits." % int(m.hits))
	if bool(m.knockdown):
		words.append("Knocks down.")
	return " ".join(words)


func _example(m: Dictionary) -> void:
	var command: String = Moves.COMMANDS[row]
	var dir := int(INPUTS[command][0])
	var button: String = "L" if command == "L2" else "B" if command == "BX" else command.right(1)
	var first: Array = []
	var second: Array = []
	var start := 26
	var apart := clampf(float(m.reach) * 0.85 + 0.35 + float(m.advance), 1.1, 3.2)
	var length := start + Moves.total_ticks(m) + 48
	if int(m.kind) in [Moves.Kind.PROJECTILE, Moves.Kind.PILLAR]:
		apart = 3.1
	if command == "BX":
		first.append([4, {"type": "fill"}])
		first.append([5, {"type": "state"}])
		start = 40
		length += 50
	if dir != 0:
		first.append([start - 1, start + 2, {"stick": Vector2(dir, 0)}])
	first.append([start, {"type": "attack", "button": button, "element": tab}])
	if command == "L2":
		first.append([start + 12, {"type": "attack", "button": "L"}])
	elif int(m.kind) == Moves.Kind.DEFLECT:
		apart = 1.35
		second.append([start - 3, {"type": "attack", "button": "L", "element": Moves.WATER}])
	elif int(m.kind) == Moves.Kind.BARRIER:
		apart = 3.3
		second.append([start - 4, {"type": "attack", "button": "B", "element": Moves.FIRE}])
	stand.distance = 5.2 + apart * 0.8
	stand.run(first, second, length, true, apart)


func _basic(i: int) -> void:
	var first: Array = []
	var second: Array = []
	var ticks := 120
	var apart := 3.0
	match i:
		0:
			first = [[6, 66, {"stick": Vector2(0, 1)}], [76, 136, {"stick": Vector2(0, -1)}]]
			ticks = 150
		1:
			first = [[33, {"type": "sidestep", "dir": 1}]]
			second = [[16, {"type": "attack", "button": "B", "element": Moves.FIRE}]]
		2:
			first = [[20, {"type": "dash", "dir": 1}], [64, {"type": "dash", "dir": -1}]]
			apart = 3.6
		3:
			first = [[8, 88, {"guard": true}]]
			second = [[20, {"type": "attack", "button": "L"}], [33, {"type": "attack", "button": "L"}]]
			apart = 1.3
		4:
			first = [[8, 88, {"guard": true, "crouch": true}]]
			second = [[24, {"type": "attack", "button": "L", "element": Moves.WATER}], [23, 27, {"stick": Vector2(-1, 0)}]]
			apart = 1.5
		5:
			first = [[34, {"type": "throw"}]]
			second = [[6, 60, {"guard": true}]]
			apart = 0.95
			ticks = 140
		6:
			first = [[34, 37, {"guard": true}]]
			second = [[20, {"type": "throw"}]]
			apart = 0.95
		7:
			first = [[14, {"type": "attack", "button": "L", "element": Moves.FIRE}], [54, {"type": "attack", "button": "H", "element": Moves.WATER}], [112, {"type": "attack", "button": "L", "element": Moves.EARTH}]]
			apart = 1.5
			ticks = 170
		8:
			first = [[14, {"type": "attack", "button": "B", "element": Moves.WATER}], [0, {"type": "links", "list": [["H", Moves.EARTH, 1], ["B", Moves.AIR, 0], ["H", Moves.FIRE, 0]]}]]
			ticks = 210
		9:
			first = [[6, {"type": "fill"}], [7, {"type": "state"}], [60, {"type": "attack", "button": "B"}]]
			ticks = 190
	stand.distance = 5.2 + apart * 0.8
	stand.run(first, second, ticks, true, apart)
