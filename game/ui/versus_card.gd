extends Control
## Covers loading: both fighters as they will appear, the court, and nothing pretending to be a progress bar.

const Ink := preload("res://ui/ink.gd")
const Roster := preload("res://data/roster.gd")
const Arenas := preload("res://data/arenas.gd")
const Showcase := preload("res://ui/showcase.gd")
const FighterView := preload("res://view/fighter_view.gd")
const Poses := preload("res://view/fighter_poses.gd")
const LEAN := 90.0
const TOP := 0.16
const LOW := 0.74

var ids: Array[String] = []
var arena := ""
var level := ""

var _ports: Array[SubViewport] = []
var _eyes: Array[Camera3D] = []
var _views: Array[FighterView] = []
var _frames := 0


func setup(fighters: Array[String], court: String, difficulty: String) -> void:
	ids = fighters
	arena = court
	level = difficulty


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(Ink.parchment())
	for i in 2:
		_pose(i)
	for draws: Callable in [_paint_panels, _paint_fighters, _paint_words]:
		var layer := Control.new()
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.draw.connect(draws.bind(layer))
		if draws == _paint_fighters:
			var flat := CanvasItemMaterial.new()
			flat.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
			layer.material = flat
		add_child(layer)


func _pose(i: int) -> void:
	var port := SubViewport.new()
	port.own_world_3d = true
	port.transparent_bg = true
	port.msaa_3d = Viewport.MSAA_4X
	port.size = Vector2i(_panel(i, get_viewport_rect().size).size * 1.4)
	port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(port)
	Showcase.light(port, Vector3(-1.8 if i == 0 else 1.8, 3.0, 3.4))
	var view := FighterView.new()
	port.add_child(view)
	var spec := Roster.spec(ids[i]).duplicate()
	spec.alt = i == 1 and ids[0] == ids[1]
	view.setup((load("res://assets/fighters/%s.glb" % ids[i]) as PackedScene).instantiate(), spec)
	var eye := Camera3D.new()
	eye.fov = 24.0
	port.add_child(eye)
	_ports.append(port)
	_eyes.append(eye)
	_views.append(view)


func _process(_delta: float) -> void:
	_frames += 1
	if _frames > 8:
		return
	for i in 2:
		# Cloth and hair need a few steps to settle. After that the picture is kept, which leaves the time for loading.
		_views[i].sway(0.016)
		_views[i].apply_pose(Poses.personal(int(Roster.ALL[ids[i]].native), ids[i]).duplicate())
		var aim := _views[i].bone_position("head") + Vector3(0, -0.24, 0)
		_eyes[i].look_at_from_position(aim + Vector3(-1.32 if i == 0 else 1.32, 0.12, 2.24), aim)
		if _frames == 8:
			_ports[i].render_target_update_mode = SubViewport.UPDATE_ONCE


func _panel(i: int, area: Vector2) -> Rect2:
	var wide := area.x * 0.5 + LEAN
	return Rect2(0.0 if i == 0 else area.x - wide, area.y * TOP, wide, area.y * (LOW - TOP))


func _shape(i: int) -> PackedVector2Array:
	var r := _panel(i, size)
	if i == 0:
		return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), Vector2(r.end.x - LEAN * 2, r.end.y), Vector2(r.position.x, r.end.y)])
	return PackedVector2Array([Vector2(r.position.x + LEAN * 2, r.position.y), Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


func _paint_panels(on: Control) -> void:
	for i in 2:
		on.draw_colored_polygon(_shape(i), Ink.WASH.lerp(Roster.ALL[ids[i]].tint, 0.70))


func _paint_fighters(on: Control) -> void:
	for i in 2:
		var r := _panel(i, size)
		var shape := _shape(i)
		var uv := PackedVector2Array()
		for p in shape:
			uv.append((p - r.position) / r.size)
		on.draw_colored_polygon(shape, Color.WHITE, uv, _ports[i].get_texture())


func _paint_words(on: Control) -> void:
	var w := size.x
	var low := size.y * LOW
	on.draw_line(Vector2(w * 0.5 + LEAN + 4, size.y * TOP - 14), Vector2(w * 0.5 - LEAN - 4, low + 14), Ink.INK, 13.0, true)
	for i in 2:
		var left := 60.0 if i == 0 else w * 0.5 + 40
		var side := HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		on.draw_string(Ink.SERIF, Vector2(left, low + 74), Roster.ALL[ids[i]].name, side, w * 0.5 - 100, 62, Ink.INK)
		on.draw_string(Ink.SANS, Vector2(left, low + 112), Roster.ALL[ids[i]].title, side, w * 0.5 - 100, 30, Ink.FADED)
	on.draw_string(Ink.SERIF, Vector2(0, size.y * TOP - 34), Arenas.ALL[arena].name, HORIZONTAL_ALIGNMENT_CENTER, w, 46, Ink.INK)
	on.draw_string(Ink.BOLD, Vector2(0, low + 74), level.capitalize(), HORIZONTAL_ALIGNMENT_CENTER, w, 28, Ink.FADED)
