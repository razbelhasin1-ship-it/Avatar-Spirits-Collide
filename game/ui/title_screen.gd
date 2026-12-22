extends Control
## One quiet page: the name, one large action, a small settings control and a drop of ink going round a ring.

signal play
signal settings

const Ink := preload("res://ui/ink.gd")
const Glyphs := preload("res://ui/glyphs.gd")

var _ring := PackedVector2Array()
var _wide := PackedFloat32Array()
var _drop: Control
var _time := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(Ink.parchment(1.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var drift := 0.0
	for i in 121:
		var a := TAU * i / 120.0 * 0.965 - PI * 0.42
		drift = lerpf(drift, rng.randf_range(-1.0, 1.0), 0.35)
		_ring.append(Vector2.from_angle(a) * (1.0 + drift * 0.018))
		_wide.append((0.10 - 0.070 * i / 120.0) * (1.0 + drift * 0.35))
	var art := Control.new()
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.draw.connect(_draw_ring.bind(art))
	add_child(art)
	_drop = Control.new()
	_drop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_drop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drop.draw.connect(_draw_drop)
	add_child(_drop)
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.offset_left = 130 + Ink.margins(self).x
	column.offset_right = 860
	column.add_theme_constant_override("separation", 4)
	add_child(column)
	column.add_child(Ink.label("FOURFOLD", 148, Ink.INK, Ink.SERIF))
	column.add_child(Ink.label("Clash of Wardens", 46, Ink.FADED, Ink.SANS))
	var space := Control.new()
	space.custom_minimum_size.y = 46
	column.add_child(space)
	var fight := Ink.button("Fight", func() -> void: play.emit(), true, 58)
	fight.name = "fight"
	fight.custom_minimum_size = Vector2(400, 132)
	fight.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(fight)
	var small := Ink.button("Settings", func() -> void: settings.emit(), false, 28)
	small.name = "settings"
	small.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	small.offset_left = -220 - Ink.margins(self).z
	small.offset_right = -40 - Ink.margins(self).z
	small.offset_top = -132
	small.offset_bottom = -40
	add_child(small)


func _centre() -> Vector2:
	return Vector2(size.x - minf(470.0, size.x * 0.30), size.y * 0.47)


func _radius() -> float:
	return minf(size.y * 0.33, 260.0)


func _draw_ring(on: Control) -> void:
	var c := _centre()
	var r := _radius()
	for i in _ring.size() - 1:
		on.draw_line(c + _ring[i] * r, c + _ring[i + 1] * r, Color(Ink.INK, 0.92), _wide[i] * r, true)
		on.draw_circle(c + _ring[i + 1] * r, _wide[i] * r * 0.5, Color(Ink.INK, 0.92))
	for i in 4:
		var at := c + Vector2.from_angle(-PI * 0.75 + PI / 2 * i) * r * 0.46
		var which: int = [0, 1, 3, 2][i]
		Glyphs.draw(on, which, at, r * 0.21, Glyphs.COLORS[which].darkened(0.28))


func _process(delta: float) -> void:
	_time += delta
	_drop.queue_redraw()


func _draw_drop() -> void:
	var c := _centre()
	var r := _radius()
	var which := int(_time / 9.0) % 4
	var tint: Color = Glyphs.COLORS[[0, 1, 3, 2][which]].darkened(0.15)
	for i in 9:
		var a := (_time - i * 0.035) * TAU / 9.0 - PI
		_drop.draw_circle(c + Vector2.from_angle(a) * r * (1.0 + 0.012 * sin(a * 5.0)), (9.0 - i) * 1.25, Color(tint, 1.0 - i * 0.10))
