extends Control
## All eight courts, live. They are built one per frame. The chosen one draws every frame and the others take turns.

signal chosen(id: String)
signal back

const Ink := preload("res://ui/ink.gd")
const Arenas := preload("res://data/arenas.gd")
const Roster := preload("res://data/roster.gd")
const ArenaKit := preload("res://arena/arena_kit.gd")

var picked := "rink"
var pair := ""

var _views: Array[Dictionary] = []
var _tiles: Dictionary = {}
var _about := Ink.label("", 30)
var _turn := 0
var _time := 0.0


func setup(current: String, fighters: Array[String]) -> void:
	picked = current
	pair = "%s and %s" % [Roster.first_name(fighters[0]), Roster.first_name(fighters[1])]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var edge := Ink.margins(self)
	add_child(Ink.parchment())
	var page := VBoxContainer.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.offset_left = 40 + edge.x
	page.offset_right = -40 - edge.z
	page.offset_top = 22
	page.offset_bottom = -22
	page.add_theme_constant_override("separation", 14)
	add_child(page)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 28)
	page.add_child(head)
	var leave := Ink.button("Back", func() -> void: back.emit(), false, 28)
	leave.name = "back"
	head.add_child(leave)
	head.add_child(Ink.label("Maps", 48, Ink.INK, Ink.SERIF))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 12)
	page.add_child(grid)
	for id in Arenas.ORDER:
		var b := Button.new()
		b.name = id
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		for state in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		b.pressed.connect(func() -> void:
			if Ink.press_sound.is_valid():
				Ink.press_sound.call("tap")
			_pick(id))
		b.draw.connect(_draw_tile.bind(b, id))
		grid.add_child(b)
		_tiles[id] = {"button": b, "picture": null}
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 30)
	page.add_child(foot)
	_about.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_about)
	var go := Ink.button("Start Fight", func() -> void: chosen.emit(picked), true, 42)
	go.name = "start"
	go.custom_minimum_size = Vector2(330, 104)
	foot.add_child(go)
	_pick(picked)


func _pick(id: String) -> void:
	picked = id
	_about.text = "%s  %s fight here." % [Arenas.ALL[id].about, pair]
	for each: String in _tiles:
		(_tiles[each].button as Button).queue_redraw()


func _draw_tile(b: Button, id: String) -> void:
	var on := id == picked
	var r := Rect2(Vector2.ZERO, b.size)
	b.draw_style_box(Ink.box(Ink.WASH, Ink.SEAL if on else Ink.INK, 7 if on else 2), r)
	var inner := r.grow(-7 if on else -2)
	if _tiles[id].picture:
		b.draw_texture_rect(_tiles[id].picture, inner, false)
	var band := Rect2(inner.position + Vector2(0, inner.size.y - 40), Vector2(inner.size.x, 40))
	b.draw_rect(band, Color(Ink.SEAL if on else Ink.INK, 0.90))
	b.draw_string(Ink.BOLD, band.position + Vector2(14, 29), Arenas.ALL[id].name, HORIZONTAL_ALIGNMENT_LEFT, band.size.x - 20, 27, Ink.PAPER)


func _build(id: String) -> void:
	var port := SubViewport.new()
	port.own_world_3d = true
	port.size = Vector2i(400, 226)
	port.render_target_update_mode = SubViewport.UPDATE_ONCE
	port.positional_shadow_atlas_size = 0
	add_child(port)
	var court: ArenaKit = (load(Arenas.ALL[id].script) as GDScript).new()
	port.add_child(court)
	court.setup(Arenas.outline(id), true)
	var eye := Camera3D.new()
	eye.fov = 50.0
	port.add_child(eye)
	_views.append({"id": id, "port": port, "eye": eye, "court": court, "phase": _views.size() * 0.8})
	_tiles[id].picture = port.get_texture()
	_aim(_views[-1])
	(_tiles[id].button as Button).queue_redraw()


func _aim(v: Dictionary) -> void:
	var a := _time * 0.10 + float(v.phase)
	(v.eye as Camera3D).look_at_from_position(Vector3(sin(a) * 7.4, 2.5, cos(a) * 7.4), Vector3(0, 1.75, 0))
	(v.court as ArenaKit).look(Vector3(0, 1, 0))


func _process(delta: float) -> void:
	_time += delta
	if _views.size() < Arenas.ORDER.size():
		# The chosen court first, then the rest in order.
		var order: Array[String] = Arenas.ORDER.duplicate()
		order.erase(picked)
		order.push_front(picked)
		for id in order:
			if _tiles[id].picture == null:
				_build(id)
				return
	_turn = (_turn + 1) % _views.size()
	for v in _views:
		if v == _views[_turn] or v.id == picked:
			_aim(v)
			(v.port as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE
