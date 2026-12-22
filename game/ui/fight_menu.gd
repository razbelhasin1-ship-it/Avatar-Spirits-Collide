extends Control
## The menu over a fight, for a pause and for the end of a match.

signal picked(action: String)

const Ink := preload("res://ui/ink.gd")
const PAUSED := [["Resume", "resume"], ["Move List", "moves"], ["Restart", "restart"], ["Quit to Menu", "title"]]
const ENDED := [["Rematch", "rematch"], ["Change Opponent", "rival"], ["Change Fighter", "fighter"], ["Maps", "maps"], ["Main Menu", "title"]]

var ended := false


func setup(at_end: bool) -> void:
	ended = at_end


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var edge := Ink.margins(self)
	if not ended:
		var shade := ColorRect.new()
		shade.color = Color(0.09, 0.07, 0.13, 0.62)
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(shade)
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_CENTER_RIGHT if ended else Control.PRESET_CENTER)
	column.grow_vertical = Control.GROW_DIRECTION_BOTH
	column.offset_left = -470 - edge.z if ended else -230.0
	column.offset_right = -60 - edge.z if ended else 230.0
	column.add_theme_constant_override("separation", 12)
	add_child(column)
	if not ended:
		var title := Ink.label("Paused", 60, Ink.PAPER, Ink.SERIF)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(title)
	for item: Array in ENDED if ended else PAUSED:
		var b := Ink.button(item[0], func() -> void: picked.emit(item[1]), item == (ENDED if ended else PAUSED)[0], 36)
		b.name = item[1]
		b.custom_minimum_size.y = 100
		column.add_child(b)
	if not ended:
		var small := Ink.button("Settings", func() -> void: picked.emit("settings"), false, 28)
		small.name = "settings"
		small.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		small.offset_left = -220 - edge.z
		small.offset_right = -40 - edge.z
		small.offset_top = -132
		small.offset_bottom = -40
		add_child(small)
