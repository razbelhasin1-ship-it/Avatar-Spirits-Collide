extends Control
## Draws the controls and feeds real touch events into the input model.

signal tapped(zone: String)  ## Pause and the hint's close mark, which are not thumb controls.

const Model := preload("res://ui/touch_model.gd")
const Glyphs := preload("res://ui/glyphs.gd")
const Ink := preload("res://ui/ink.gd")
const Settings := preload("res://data/settings.gd")
const LABELS := {"L": "Light", "H": "Heavy", "B": "Weave", "G": "Guard"}

var model := Model.new()
var zones := Callable()  ## Returns {name: Rect2}.
var element := 0
var pending := -1
var meter := 0.0
var power := 0.0
var spent := false
var opacity := 0.85
var shown := true
var stick_shown := true

var _margin := Vector4.ZERO
var _time := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(apply_settings)
	apply_settings()


## Size and position are saved per device; targets never drop below 48 dp.
func apply_settings() -> void:
	opacity = float(Settings.read("control_opacity"))
	_margin = Ink.margins(self)
	var k := maxf(float(Settings.read("control_size")), 48.0 * Ink.units_per_dp(self) / Model.TILE)
	var area := size if size.x > 100.0 else get_viewport_rect().size
	model.layout(area, k, Vector2(float(Settings.read("right_x")) * 200.0, float(Settings.read("right_y")) * 160.0), _margin)


func show_state(now: int, next: int, charge: float, left: float, used: bool) -> void:
	element = now
	pending = next
	meter = charge
	power = left
	spent = used and left <= 0.0


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_PAUSED]:
		model.cancel_all()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			if zones.is_valid():
				var areas: Dictionary = zones.call()
				for name: String in areas:
					if (areas[name] as Rect2).has_point(event.position):
						get_viewport().set_input_as_handled()
						tapped.emit(name)
						return
			model.press(event.index, event.position)
		else:
			model.release(event.index, event.position, event.canceled)
	elif event is InputEventScreenDrag:
		model.drag(event.index, event.position)


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _tile(r: Rect2, fill: Color, line: Color, width: int) -> void:
	draw_style_box(Ink.box(fill, line, width), r)


func _draw() -> void:
	if not shown:
		return
	var ink := Color(0.07, 0.06, 0.11, 0.55 * opacity)
	var paper := Color(Ink.PAPER, opacity)
	var k := model.ui_scale
	var reach := Model.STICK_RADIUS * k
	var base := model.stick_origin if model.stick_down else Vector2(_margin.x + 210, model.size.y - _margin.w - 180)
	if stick_shown:
		draw_circle(base, reach, Color(ink, 0.32 * opacity))
		draw_arc(base, reach, 0, TAU, 56, Color(paper, 0.50 * opacity), 3.0, true)
		for i in 4:
			var d := Vector2.from_angle(PI / 2 * i)
			draw_line(base + d * reach * 0.80, base + d * reach * 0.94, Color(paper, 0.55 * opacity), 4.0, true)
		draw_circle(base + model.stick * reach, 42.0 * k, Color(paper, 0.62 * opacity))
	if model.sliding >= 0:
		var tint: Color = Glyphs.COLORS[model.sliding]
		draw_line(model.glyphs[model.sliding].get_center(), model.slide_at, Color(tint, 0.75), 16.0 * k, true)
		draw_circle(model.slide_at, 20.0 * k, Color(tint, 0.9))
	for i in 4:
		var r := model.glyphs[i].grow(-3)
		var on := i == element
		var tint: Color = Glyphs.COLORS[i]
		_tile(r, Color(tint, 0.92 * opacity) if on else Color(tint.darkened(0.76), 0.80 * opacity), Color(paper, opacity) if on else Color(tint, 0.55 * opacity), 4 if on else 2)
		Glyphs.draw(self, i, r.get_center(), r.size.x * 0.30, Color(Ink.INK, opacity) if on else Color(tint, opacity))
		if i == pending:
			_tile(r.grow(3), Color(0, 0, 0, 0), Color(Color.WHITE, 0.55 + 0.45 * sin(_time * 14.0)), 5)
	for name: String in model.buttons:
		var b: Dictionary = model.buttons[name]
		var at: Vector2 = b.pos
		var r := float(b.r)
		if name == "S":
			_state_button(at, r, ink, paper)
			continue
		var lit: bool = model.hover == name or (name == "G" and model.guard) or model.lit(name)
		var fill := Color(paper, 0.55 * opacity) if lit else ink
		if model.hover == name and model.sliding >= 0:
			fill = Color(Glyphs.COLORS[model.sliding], 0.80)
		draw_circle(at, r, fill)
		draw_arc(at, r, 0, TAU, 52, Color(paper, 0.85 * opacity), 3.5, true)
		var size_now := int(29 * k)
		var words: String = "Low" if name == "G" and model.crouch else LABELS[name]
		draw_string(Ink.BOLD, at + Vector2(-r, size_now * 0.33), words, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, size_now, Color(Ink.INK, opacity) if lit else paper)


## Four quarters fill with the meter. During the Fourfold State one ring drains instead.
func _state_button(at: Vector2, r: float, ink: Color, paper: Color) -> void:
	var ready := meter >= 100.0
	var pulse := 0.5 + 0.5 * sin(_time * 6.0)
	if ready:
		draw_circle(at, r + 7.0 + pulse * 7.0, Color(1.0, 0.93, 0.70, 0.35))
	draw_circle(at, r, Color(Ink.PAPER, 0.95) if ready or power > 0.0 else ink)
	if power > 0.0:
		draw_arc(at, r + 5.0, -PI / 2, -PI / 2 + TAU * power, 48, Color.WHITE if power > 1.0 / 9.0 else Color("ff8a5c").lerp(Color.WHITE, pulse), 9.0, true)
	else:
		draw_arc(at, r + 3.0, 0, TAU, 48, Color(paper, 0.35 * opacity), 3.0, true)
	for i in 4:
		var which: int = [0, 1, 3, 2][i]
		var from := -PI + PI / 2 * i
		var full := clampf(meter / 25.0 - i, 0.0, 1.0)
		if not spent and power <= 0.0 and full > 0.0:
			draw_arc(at, r + 3.0, from + 0.05, from + 0.05 + (PI / 2 - 0.10) * full, 14, Color(Glyphs.COLORS[which], opacity), 8.0, true)
		var c := at + Vector2.from_angle(from + PI / 4) * r * 0.46
		Glyphs.draw(self, which, c, r * 0.24, Color(Ink.INK, 0.9) if ready or power > 0.0 else Color(paper, (0.25 if spent else 0.75) * opacity))
