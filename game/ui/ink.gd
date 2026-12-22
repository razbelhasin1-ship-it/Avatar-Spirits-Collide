extends RefCounted
## Shared ink-and-parchment look: fonts, colours, buttons and safe margins.

const SERIF := preload("res://assets/fonts/Alegreya_800ExtraBold.ttf")
const SANS := preload("res://assets/fonts/AlegreyaSans_500Medium.ttf")
const BOLD := preload("res://assets/fonts/AlegreyaSans_700Bold.ttf")
const PAPER := Color("f3e8d0")
const WASH := Color("e2d2b2")
const INK := Color("241d2b")
const FADED := Color("6d5e5a")
const SEAL := Color("a8382f")

static var _theme: Theme
static var press_sound := Callable()  ## Set by the app: called with "tap" or "confirm".


static func box(fill: Color, line := Color(0, 0, 0, 0), width := 0, pad := Vector2(26, 12)) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = fill
	b.border_color = line
	b.set_border_width_all(width)
	# Uneven corners read as cut paper rather than app buttons.
	b.corner_radius_top_left = 3
	b.corner_radius_top_right = 15
	b.corner_radius_bottom_right = 4
	b.corner_radius_bottom_left = 12
	b.content_margin_left = pad.x
	b.content_margin_right = pad.x
	b.content_margin_top = pad.y
	b.content_margin_bottom = pad.y
	return b


static func theme() -> Theme:
	if _theme:
		return _theme
	_theme = Theme.new()
	_theme.default_font = SANS
	_theme.default_font_size = 28
	_theme.set_color("font_color", "Label", INK)
	for state: Array in [["normal", Color(PAPER, 0.92), INK], ["hover", PAPER, INK], ["pressed", WASH, INK], ["disabled", Color(WASH, 0.55), Color(FADED, 0.5)], ["focus", Color(0, 0, 0, 0), Color(0, 0, 0, 0)]]:
		_theme.set_stylebox(state[0], "Button", box(state[1], state[2], 3))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		_theme.set_color(state, "Button", INK)
	_theme.set_color("font_disabled_color", "Button", Color(FADED, 0.7))
	_theme.set_font("font", "Button", BOLD)
	_theme.set_font_size("font_size", "Button", 32)
	var rail := box(Color(INK, 0.25), INK, 0, Vector2(0, 5))
	_theme.set_stylebox("slider", "HSlider", rail)
	_theme.set_stylebox("grabber_area", "HSlider", box(Color(INK, 0.75), INK, 0, Vector2(0, 5)))
	_theme.set_stylebox("grabber_area_highlight", "HSlider", box(INK, INK, 0, Vector2(0, 5)))
	var knob := GradientTexture2D.new()
	knob.width = 44
	knob.height = 44
	knob.fill = GradientTexture2D.FILL_RADIAL
	knob.fill_from = Vector2(0.5, 0.5)
	knob.fill_to = Vector2(1.0, 0.5)
	knob.gradient = Gradient.new()
	knob.gradient.offsets = PackedFloat32Array([0.0, 0.70, 0.76, 0.94, 1.0])
	knob.gradient.colors = PackedColorArray([PAPER, PAPER, INK, INK, Color(INK, 0)])
	for part in ["grabber", "grabber_highlight", "grabber_disabled"]:
		_theme.set_icon(part, "HSlider", knob)
	_theme.set_stylebox("panel", "PanelContainer", box(Color(PAPER, 0.97), INK, 3, Vector2(28, 22)))
	return _theme


static func label(text: String, size: int, color := INK, font: Font = SANS) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## `strong` is the one main action of a screen.
static func button(text: String, action: Callable, strong := false, size := 32) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 92)
	b.add_theme_font_size_override("font_size", size)
	if strong:
		for state: Array in [["normal", INK], ["hover", INK.lightened(0.08)], ["pressed", SEAL]]:
			b.add_theme_stylebox_override(state[0], box(state[1], PAPER, 2, Vector2(40, 14)))
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(state, PAPER)
		b.add_theme_font_override("font", SERIF)
	b.pressed.connect(func() -> void:
		if press_sound.is_valid():
			press_sound.call("confirm" if strong else "tap"))
	b.pressed.connect(action)
	return b


## Marks one choice in a set as the current one.
static func choose(b: Button, on: bool) -> void:
	b.add_theme_stylebox_override("normal", box(INK if on else Color(PAPER, 0.92), INK, 3))
	b.add_theme_stylebox_override("hover", box(INK if on else PAPER, INK, 3))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, PAPER if on else INK)


## Space taken by cut-outs and rounded corners, in canvas units: left, top, right, bottom.
static func margins(on: CanvasItem) -> Vector4:
	if not OS.has_feature("mobile"):
		return Vector4.ZERO
	var window := Vector2(DisplayServer.window_get_size())
	var safe := DisplayServer.get_display_safe_area()
	var view := on.get_viewport_rect().size
	if window.x <= 0.0 or safe.size.x <= 0:
		return Vector4.ZERO
	var k := view / window
	return Vector4(maxf(0.0, safe.position.x * k.x), maxf(0.0, safe.position.y * k.y),
		maxf(0.0, (window.x - safe.end.x) * k.x), maxf(0.0, (window.y - safe.end.y) * k.y))


## Canvas units per density-independent pixel, for targets that must stay finger-sized.
static func units_per_dp(on: CanvasItem) -> float:
	var window := DisplayServer.window_get_size()
	if not OS.has_feature("mobile") or window.y <= 0:
		return 1.85
	return on.get_viewport_rect().size.y / window.y * DisplayServer.screen_get_dpi() / 160.0


static func parchment(shade := 0.0) -> ColorRect:
	var r := ColorRect.new()
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = preload("res://ui/parchment.gdshader")
	m.set_shader_parameter("ridges", shade)
	r.material = m
	return r
