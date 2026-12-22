extends Control
## Draws the controls and feeds real touch events into the input model.

const Model := preload("res://ui/touch_model.gd")
const Glyphs := preload("res://ui/glyphs.gd")

var model := Model.new()
var element := 0
var pending := -1
var meter := 0.0
var power := 0.0
var opacity := 0.85


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_relayout)
	_relayout()


func _relayout() -> void:
	model.layout(size if size.x > 100.0 else get_viewport_rect().size)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		model.cancel_all()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			model.press(event.index, event.position)
		else:
			model.release(event.index, event.position, event.canceled)
	elif event is InputEventScreenDrag:
		model.drag(event.index, event.position)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var ink := Color(0.07, 0.07, 0.11, 0.50 * opacity)
	var paper := Color(0.97, 0.94, 0.87, opacity)
	var base := model.stick_origin if model.stick_down else Vector2(210, model.size.y - 180)
	draw_circle(base, model.STICK_RADIUS, Color(ink, 0.30 * opacity))
	draw_arc(base, model.STICK_RADIUS, 0, TAU, 48, Color(paper, 0.45 * opacity), 3.0, true)
	draw_circle(base + model.stick * model.STICK_RADIUS, 40.0, Color(paper, 0.60 * opacity))
	for i in 4:
		var r := model.glyphs[i]
		var on := i == element
		var tint: Color = Glyphs.COLORS[i]
		draw_rect(r.grow(-3), Color(tint.darkened(0.72), 0.78 * opacity))
		draw_rect(r.grow(-3), Color(tint, opacity) if on else Color(tint, 0.35 * opacity), false, 6.0 if on else 2.0)
		if i == pending:
			draw_rect(r.grow(-10), Color(paper, 0.9), false, 3.0)
		Glyphs.draw(self, i, r.get_center(), r.size.x * 0.29, tint if on or i == model.sliding else tint.darkened(0.15))
	for name: String in model.buttons:
		var b: Dictionary = model.buttons[name]
		var lit: bool = model.hover == name or (name == "G" and model.guard)
		if name == "S":
			var ready := meter >= 100.0
			draw_circle(b.pos, b.r, Color(1, 1, 1, 0.85 * opacity) if ready else ink)
			draw_arc(b.pos, float(b.r) + 6.0, -PI / 2, -PI / 2 + TAU * (power if power > 0.0 else meter / 100.0), 40, Color(1, 0.96, 0.80, opacity), 6.0, true)
			for i in 4:
				var a := PI / 4 + PI / 2 * i
				draw_circle(b.pos + Vector2.from_angle(a) * float(b.r) * 0.45, float(b.r) * 0.15, Glyphs.COLORS[[3, 2, 0, 1][i]])
			continue
		draw_circle(b.pos, b.r, Color(Glyphs.COLORS[model.sliding], 0.75) if lit and model.sliding >= 0 else (Color(paper, 0.45) if lit else ink))
		draw_arc(b.pos, b.r, 0, TAU, 48, Color(paper, 0.8 * opacity), 3.0, true)
		var font := ThemeDB.fallback_font
		draw_string(font, b.pos + Vector2(-60, 13), {"L": "Light", "H": "Heavy", "B": "Weave", "G": "Guard"}[name], HORIZONTAL_ALIGNMENT_CENTER, 120, 27, paper)
