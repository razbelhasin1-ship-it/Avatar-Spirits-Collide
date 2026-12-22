extends Control
## Training overlay: trajectories, hit volumes, input history, frame timing and switch windows.
## It only reads the simulation. Turn it on in Settings.

const Moves := preload("res://sim/moves.gd")
const Duel := preload("res://sim/duel.gd")
const Fighter := preload("res://sim/fighter.gd")
const Glyphs := preload("res://ui/glyphs.gd")
const Ink := preload("res://ui/ink.gd")

const WAITING := Color(1.0, 0.85, 0.25)
const LIVE := Color(1.0, 0.25, 0.25)
const PAST := Color(0.45, 0.65, 1.0)
const LINK := Color(0.35, 1.0, 0.55)

var game: Node3D
var history: Array[String] = []
var _frames := PackedFloat32Array()
var _stick := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(match_node: Node3D) -> void:
	game = match_node


## Called once per tick with the player's sampled input.
func note_input(input: Dictionary) -> void:
	var s: Vector2 = input.get("stick", Vector2.ZERO)
	var word := ""
	if s.length() > 0.5:
		word = ("toward" if s.x > 0.0 else "away") if absf(s.x) >= absf(s.y) else ("far" if s.y > 0.0 else "near")
	if bool(input.get("guard", false)):
		word += " +low guard" if bool(input.get("crouch", false)) else " +guard"
	if word != _stick:
		_stick = word
		if word != "":
			_write(word.strip_edges())
	for e: Dictionary in input.get("events", []):
		var line := String(e.type)
		if e.has("button"):
			line = String(e.button)
		if int(e.get("element", -1)) >= 0:
			line = "%s > %s" % [Glyphs.NAMES[int(e.element)], line]
		_write(line)


func _write(line: String) -> void:
	history.push_front("%5d  %s" % [game.duel.sim_tick, line])
	if history.size() > 11:
		history.pop_back()


func _process(delta: float) -> void:
	if not visible:
		return
	_frames.append(delta * 1000.0)
	if _frames.size() > 120:
		_frames.remove_at(0)
	queue_redraw()


func _p(at: Vector2, y: float) -> Vector2:
	return (game.camera as Camera3D).unproject_position(Vector3(at.x, y, at.y))


func _loop(points: PackedVector2Array, y: float, color: Color, width := 2.0) -> void:
	var line := PackedVector2Array()
	for p in points:
		line.append(_p(p, y))
	line.append(line[0])
	draw_polyline(line, color, width, true)


func _prism(points: PackedVector2Array, lo: float, hi: float, color: Color) -> void:
	_loop(points, lo, color)
	_loop(points, hi, color)
	for p in points:
		draw_line(_p(p, lo), _p(p, hi), Color(color, 0.6), 1.5, true)


func _box(origin: Vector2, aim: Vector2, near: float, far: float, half: float) -> PackedVector2Array:
	var side := Vector2(-aim.y, aim.x) * half
	return PackedVector2Array([origin + aim * near + side, origin + aim * far + side, origin + aim * far - side, origin + aim * near - side])


func _fan(origin: Vector2, aim: Vector2, reach: float, degrees: float) -> PackedVector2Array:
	var out := PackedVector2Array([origin])
	for i in 13:
		out.append(origin + aim.rotated(deg_to_rad(degrees) * (i / 12.0 - 0.5)) * reach)
	return out


func _circle(at: Vector2, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 16:
		out.append(at + Vector2.from_angle(TAU * i / 16.0) * r)
	return out


func _draw() -> void:
	if game == null or game.duel == null:
		return
	var duel: Duel = game.duel
	for i in 2:
		var f := duel.fighters[i]
		_prism(_circle(f.planar(), Duel.BODY), f.pos.y + f.lift(), f.pos.y + f.lift() + f.height(), Color(0.8, 0.9, 1.0, 0.25 if f.untouchable() else 0.8))
		if f.state == Fighter.State.ATTACK:
			_attack_volume(f)
	for p in duel.projectiles:
		var from: Vector2 = (p.origin as Vector2) + (p.aim as Vector2) * float(p.front)
		var tint: Color = Glyphs.COLORS[int(p.move.element)]
		draw_dashed_line(_p(p.origin, float(p.y) + 1.0), _p(from + (p.aim as Vector2) * float(p.move.speed) * float(p.life) / 60.0, float(p.y) + 1.0), tint, 2.0, 10.0)
		_prism(_box(p.origin, p.aim, float(p.front) - float(p.move.speed) / 60.0, float(p.front), float(p.move.half)), float(p.y) + float(p.move.lo), float(p.y) + float(p.move.hi), LIVE)
	for b in duel.barriers:
		_prism(_box(b.pos, b.normal, -0.1, 0.1, float(b.half)), 0.0, 1.3, PAST)
	for i in 2:
		_timeline(duel.fighters[i], Vector2(130 if i == 0 else size.x - 530, 268))
	_panel(duel)


func _attack_volume(f: Fighter) -> void:
	var m := f.move
	var since := f.mtick - int(m.startup)
	var index := Moves.active_index(m, since)
	var tint := LIVE if index >= 0 else WAITING if since < 0 else PAST
	m = Moves.stage(m, maxi(index, f.hits_done if f.hits_done < int(m.hits) else 0))
	var reach := float(m.reach) * (1.15 if f.power_ticks > 0 else 1.0)
	match int(m.kind):
		Moves.Kind.STRIKE:
			_prism(_box(f.planar(), f.facing, float(m.inner), reach, float(m.half)), f.pos.y + float(m.lo), f.pos.y + float(m.hi), tint)
		Moves.Kind.SWEEP:
			_prism(_fan(f.planar(), f.facing, reach, float(m.arc)), f.pos.y + float(m.lo), f.pos.y + float(m.hi), tint)
		Moves.Kind.PILLAR:
			if f.mtick >= int(m.lock):
				_prism(_circle(Vector2(f.pillar.x, f.pillar.z), float(m.half)), float(m.lo), float(m.hi), tint)
		Moves.Kind.PROJECTILE:
			if since < 0:
				draw_dashed_line(_p(f.planar(), 1.0), _p(f.planar() + f.facing * (float(m.muzzle) + float(m.speed) * float(m.life) / 60.0), 1.0), tint, 2.0, 10.0)
		Moves.Kind.DEFLECT:
			_loop(_circle(f.planar(), 0.7), 1.1, LIVE if since >= 0 and since < int(m.active) else tint)


## Startup, contacts, recovery and the window in which a switch and follow-up are accepted.
func _timeline(f: Fighter, at: Vector2) -> void:
	var words: String = Fighter.State.keys()[f.state].to_lower()
	if f.stun > 0:
		words += "  stun %d" % f.stun
	if f.pending_element >= 0:
		words += "  next: %s" % Glyphs.NAMES[f.pending_element]
	if f.state != Fighter.State.ATTACK:
		_say(at, words)
		return
	var m := f.move
	var total := float(Moves.total_ticks(m))
	_say(at, "%s  %d/%d" % [m.name, f.mtick, int(total)])
	var bar := Rect2(at + Vector2(0, 10), Vector2(400, 16))
	draw_rect(bar, Color(0, 0, 0, 0.6))
	var k := bar.size.x / total
	draw_rect(Rect2(bar.position, Vector2(int(m.startup) * k, 16)), Color(WAITING, 0.7))
	for i in int(m.hits):
		draw_rect(Rect2(bar.position + Vector2((int(m.startup) + Moves.beat(m, i)) * k, 0), Vector2(int(m.active) * k, 16)), LIVE)
	if f.contact_hit:
		var open := f.contact_tick + int(m.follow)
		draw_rect(Rect2(bar.position + Vector2(open * k, 18), Vector2(maxf(0.0, total - open) * k, 6)), LINK)
	draw_rect(Rect2(bar.position + Vector2(f.mtick * k - 1.5, -4), Vector2(3, 32)), Color.WHITE)


func _say(at: Vector2, words: String, tint := Color.WHITE) -> void:
	draw_string_outline(Ink.BOLD, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 6, Color(0, 0, 0, 0.8))
	draw_string(Ink.BOLD, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, tint)


func _panel(duel: Duel) -> void:
	var worst := 0.0
	var sum := 0.0
	for ms in _frames:
		worst = maxf(worst, ms)
		sum += ms
	var x := size.x * 0.5 - 200
	_say(Vector2(x, 214), "%d fps   mean %.1f ms   worst %.1f ms" % [Engine.get_frames_per_second(), sum / maxi(1, _frames.size()), worst])
	_say(Vector2(x, 240), "tick %d   script %.1f ms   %d draws   %dk triangles" % [duel.sim_tick, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0)])
	for i in _frames.size():
		var tall := minf(40.0, _frames[i] * 1.2)
		draw_rect(Rect2(x + i * 3.2, 292 - tall, 2.4, tall), LINK if _frames[i] < 17.5 else WAITING if _frames[i] < 34.0 else LIVE)
	for i in history.size():
		_say(Vector2(130, 330 + i * 24), history[i], Color(1, 1, 1, 1.0 - i * 0.07))
