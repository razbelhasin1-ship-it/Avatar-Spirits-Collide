extends Control
## Sound, controls and comfort. The real control layout is drawn beside the sliders as they move.

signal back
signal changed

const Ink := preload("res://ui/ink.gd")
const Settings := preload("res://data/settings.gd")
const Controls := preload("res://ui/touch_controls.gd")

var _preview := Controls.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var edge := Ink.margins(self)
	add_child(Ink.parchment())
	add_child(_preview)
	_preview.set_process_input(false)
	_preview.stick_shown = false
	_preview.show_state(1, -1, 70.0, 0.0, false)
	var page := VBoxContainer.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.anchor_right = 0.585
	page.offset_left = 40 + edge.x
	page.offset_right = 0
	page.offset_top = 22
	page.offset_bottom = -18
	page.add_theme_constant_override("separation", 8)
	add_child(page)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 28)
	page.add_child(head)
	var leave := Ink.button("Back", func() -> void: back.emit(), false, 28)
	leave.name = "back"
	head.add_child(leave)
	head.add_child(Ink.label("Settings", 48, Ink.INK, Ink.SERIF))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 34)
	grid.add_theme_constant_override("v_separation", 0)
	page.add_child(grid)
	for item: Array in [["Music", "music", 0.0, 1.0], ["Button size", "control_size", 0.85, 1.3], ["Effects", "effects", 0.0, 1.0], ["Button visibility", "control_opacity", 0.35, 1.0],
			["Voice", "voice", 0.0, 1.0], ["Move buttons in", "right_x", 0.0, 1.0], ["Screen shake", "shake", 0.0, 1.5], ["Move buttons up", "right_y", 0.0, 1.0]]:
		grid.add_child(_slider(item[0], item[1], item[2], item[3]))
	var chips := GridContainer.new()
	chips.columns = 3
	chips.add_theme_constant_override("h_separation", 12)
	chips.add_theme_constant_override("v_separation", 10)
	page.add_child(chips)
	for item: Array in [["Vibration", "haptics"], ["Fewer effects", "reduced"], ["30 fps", "fps30"], ["Hints", "hints"], ["Training view", "debug"]]:
		chips.add_child(_toggle(item[0], item[1]))


func _slider(title: String, key: String, low: float, high: float) -> Control:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", -8)
	box.add_child(Ink.label(title, 26, Ink.INK, Ink.BOLD))
	var s := HSlider.new()
	s.name = key
	s.min_value = low
	s.max_value = high
	s.step = 0.01
	s.value = float(Settings.read(key))
	s.custom_minimum_size = Vector2(300, 66)
	s.focus_mode = Control.FOCUS_NONE
	s.value_changed.connect(func(v: float) -> void:
		Settings.values[key] = v
		_preview.apply_settings()
		changed.emit())
	s.drag_ended.connect(func(_moved: bool) -> void: Settings.save_all())
	box.add_child(s)
	return box


func _toggle(title: String, key: String) -> Button:
	var b := Ink.button("", func() -> void: pass, false, 27)
	b.name = key
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var show := func() -> void:
		b.text = "%s: %s" % [title, "on" if bool(Settings.read(key)) else "off"]
		Ink.choose(b, bool(Settings.read(key)))
	b.pressed.connect(func() -> void:
		Settings.write(key, not bool(Settings.read(key)))
		if key == "hints" and bool(Settings.read(key)):
			Settings.write("seen", [])
		show.call()
		changed.emit())
	show.call()
	return b
