extends RefCounted
## Deterministic 60 Hz duel. Call step() once per tick with one input per side.
## Input: {stick: Vector2(toward, depth), guard: bool, crouch: bool, events: Array}
## Events: switch{element}, attack{button, element?}, sidestep{dir}, dash{dir}, throw, state

const Moves := preload("res://sim/moves.gd")
const Fighter := preload("res://sim/fighter.gd")

enum Phase { READY, FIGHT, ROUND_END, MATCH_END }

const TICK := 1.0 / 60.0
const BODY := 0.3
const GRAVITY := 14.0
const BUFFER := 7
const ROUND_TICKS := 3600
const POWER_TICKS := 540
const WALK := 2.3
const MAX_LAUNCHES := 2

var fighters: Array[Fighter] = []
var projectiles: Array[Dictionary] = []
var barriers: Array[Dictionary] = []
var events: Array[Dictionary] = []
var phase: Phase = Phase.READY
var freeze := 0
var clock := ROUND_TICKS
var sim_tick := 0
var arena_radius := 6.5  ## Used only while no outline is set.
var _normals := PackedVector2Array()
var _offsets := PackedFloat32Array()
var wins: Array[int] = [0, 0]
var round_index := 1
var last_winner := -1
var _uid := 0


func _init(native_a: int, native_b: int, id_a := "", id_b := "") -> void:
	fighters.append(Fighter.new(0, native_a))
	fighters.append(Fighter.new(1, native_b))
	fighters[0].id = id_a
	fighters[1].id = id_b
	reset_round()


## Convex floor plan. Fighters slide along its edges and attacks stop at them.
func set_outline(points: PackedVector2Array) -> void:
	_normals.clear()
	_offsets.clear()
	for i in points.size():
		var a := points[i]
		var edge := points[(i + 1) % points.size()] - a
		var n := Vector2(edge.y, -edge.x).normalized()
		if n.dot(a) < 0.0:
			n = -n
		_normals.append(n)
		_offsets.append(n.dot(a))


## How far `p` is beyond the boundary, along the outward normal. Zero while inside.
func beyond(p: Vector2) -> Vector2:
	if _normals.is_empty():
		var over := p.length() - arena_radius
		return p.normalized() * over if over > 0.0 else Vector2.ZERO
	var worst := 0.0
	var out := Vector2.ZERO
	for i in _normals.size():
		var over := p.dot(_normals[i]) - _offsets[i]
		if over > worst:
			worst = over
			out = _normals[i] * over
	return out


## Clear floor from `p` along `dir`, for the camera and the AI's sense of the walls.
func room(p: Vector2, dir: Vector2) -> float:
	if _normals.is_empty():
		var b := p.dot(dir)
		return -b + sqrt(maxf(0.0, b * b - p.length_squared() + arena_radius * arena_radius))
	var best := 99.0
	for i in _normals.size():
		var closing := dir.dot(_normals[i])
		if closing > 0.001:
			best = minf(best, maxf(0.0, (_offsets[i] - p.dot(_normals[i])) / closing))
	return best


## Returns the outward normal if the fighter had to be put back on the floor.
func _contain(f: Fighter) -> Vector2:
	var normal := Vector2.ZERO
	for i in 3:
		var out := beyond(f.planar())
		if out == Vector2.ZERO:
			break
		_shift(f, -out)
		if normal == Vector2.ZERO:
			normal = out.normalized()
	return normal


func reset_round() -> void:
	fighters[0].reset_for_round(Vector3(-1.6, 0, 0), Vector2.RIGHT)
	fighters[1].reset_for_round(Vector3(1.6, 0, 0), Vector2.LEFT)
	projectiles.clear()
	barriers.clear()
	events.clear()
	freeze = 0
	clock = ROUND_TICKS
	phase = Phase.READY


## The single round-start event. Safe to call twice.
func begin_fight() -> void:
	if phase != Phase.READY:
		return
	for f in fighters:
		f.clear_input()
	phase = Phase.FIGHT


func next_round() -> void:
	if phase != Phase.ROUND_END:
		return
	if last_winner >= 0:
		round_index += 1
	reset_round()


func step(inputs: Array) -> void:
	events.clear()
	if phase != Phase.FIGHT:
		return
	for i in 2:
		_accept(fighters[i], inputs[i])
	if freeze > 0:
		freeze -= 1
		return
	sim_tick += 1
	for i in 2:
		_advance(fighters[i], fighters[1 - i])
	var contacts: Array[Dictionary] = []
	for i in 2:
		_gather_attack(fighters[i], fighters[1 - i], contacts)
	_gather_projectiles(contacts)
	for c in contacts:
		_apply(c)
	for i in 2:
		_physics(fighters[i], fighters[1 - i])
	_separate()
	for b in barriers:
		b.life -= 1
	barriers = barriers.filter(func(b: Dictionary) -> bool: return b.life > 0)
	clock -= 1
	_check_round_end()


## After the decision both bodies finish what they were doing. Nothing can connect any more.
func wind_down() -> void:
	events.clear()
	if phase not in [Phase.ROUND_END, Phase.MATCH_END]:
		return
	if freeze > 0:
		freeze -= 1
		return
	sim_tick += 1
	for i in 2:
		var f := fighters[i]
		f.clear_input()
		f.t += 1
		match f.state:
			Fighter.State.ATTACK:
				f.mtick += 1
				if f.mtick >= Moves.total_ticks(f.move):
					f.to_neutral()
			Fighter.State.AIRBORNE, Fighter.State.AIR_RECOVER, Fighter.State.NEUTRAL:
				pass
			Fighter.State.KNOCKDOWN:
				if f.t >= 30:
					f.set_state(Fighter.State.RISE)
			_:
				if f.t >= 14:
					f.to_neutral()
		_physics(f, fighters[1 - i])
	_separate()
	for p in projectiles:
		p.front = float(p.front) + float(p.move.speed) * TICK
		p.life -= 1
	projectiles = projectiles.filter(func(p: Dictionary) -> bool: return int(p.life) > 0 and beyond(_travel(p, 0.0)) == Vector2.ZERO)
	for b in barriers:
		b.life -= 1
	barriers = barriers.filter(func(b: Dictionary) -> bool: return int(b.life) > 0)


func _emit(type: String, who: int, extra: Dictionary = {}) -> void:
	var e: Dictionary = {"type": type, "who": who, "tick": sim_tick}
	e.merge(extra)
	events.append(e)


func _accept(f: Fighter, input: Dictionary) -> void:
	f.stick = input.get("stick", Vector2.ZERO)
	var guard: bool = input.get("guard", false)
	f.guard_fresh = guard and not f.guard_held
	f.guard_held = guard
	f.crouch_held = guard and bool(input.get("crouch", false))
	for e: Dictionary in input.get("events", []):
		match String(e.type):
			"switch":
				f.pending_element = int(e.element)
				f.buffer = {}
			"attack":
				if int(e.get("element", -1)) >= 0:
					f.pending_element = int(e.element)
				f.buffer = {"button": e.button, "dir": f.stick_dir()}
				f.buffer_age = 0
			_:
				f.buffer = {"button": e.type, "dir": int(e.get("dir", 1))}
				f.buffer_age = 0


func _advance(f: Fighter, opp: Fighter) -> void:
	f.t += 1
	if not f.buffer.is_empty():
		f.buffer_age += 1
		if f.buffer_age > BUFFER + 1:
			f.buffer = {}
	if f.power_ticks > 0:
		f.power_ticks -= 1
		if f.power_ticks == 0:
			_emit("power_end", f.index)
	match f.state:
		Fighter.State.NEUTRAL, Fighter.State.GUARD:
			_neutral(f, opp)
		Fighter.State.SIDESTEP:
			_shift(f, _side_axis(f, opp) * float(f.side) * 1.15 / 14.0)
			_face(f, opp)
			if f.t >= 14 or (f.t >= 10 and _is_attack(f.buffer)):
				_neutral(f, opp)
		Fighter.State.DASH:
			_shift(f, f.facing * float(f.side) * 0.13)
			if f.t >= 10:
				_neutral(f, opp)
		Fighter.State.ATTACK:
			_attack(f, opp)
		Fighter.State.HITSTUN, Fighter.State.BLOCKSTUN:
			f.stun -= 1
			if f.stun <= 0:
				if f.state == Fighter.State.HITSTUN:
					f.end_combo()
				f.to_neutral()
				_neutral(f, opp)
		Fighter.State.AIRBORNE:
			f.stun -= 1
			if f.stun <= 0:
				f.end_combo()
				f.hold_ticks = 0
				f.set_state(Fighter.State.AIR_RECOVER)
		Fighter.State.KNOCKDOWN:
			if f.t >= 30 or (f.t >= 14 and f.guard_fresh):
				f.set_state(Fighter.State.RISE)
				f.side = 1 if f.stick.y >= 0.0 else -1
		Fighter.State.RISE:
			if absf(f.stick.y) > 0.4:
				_shift(f, _side_axis(f, opp) * float(f.side) * 0.05)
			if f.t >= 12:
				f.to_neutral()
				_face(f, opp)
		Fighter.State.THROWING:
			if f.t == 8 and _throw_connects(f, opp):
				opp.set_state(Fighter.State.THROWN)
				_emit("throw", f.index)
			elif f.t >= 34:
				f.to_neutral()
		Fighter.State.THROWN:
			_thrown(f, opp)


func _is_attack(b: Dictionary) -> bool:
	return not b.is_empty() and String(b.button) in ["L", "H", "B"]


func _side_axis(f: Fighter, opp: Fighter) -> Vector2:
	var to := (opp.planar() - f.planar()).normalized()
	return Vector2(-to.y, to.x)


func _shift(f: Fighter, by: Vector2) -> void:
	f.pos.x += by.x
	f.pos.z += by.y


func _face(f: Fighter, opp: Fighter) -> void:
	var to := opp.planar() - f.planar()
	if to.length_squared() > 0.0001:
		f.facing = to.normalized()


func _apply_pending(f: Fighter) -> void:
	if f.pending_element < 0:
		return
	if f.pending_element != f.element:
		_emit("switch", f.index, {"from": f.element, "to": f.pending_element})
	f.element = f.pending_element
	f.pending_element = -1


func _neutral(f: Fighter, opp: Fighter) -> void:
	_apply_pending(f)
	_face(f, opp)
	if not f.buffer.is_empty() and _try_command(f, opp):
		return
	if f.guard_held:
		if f.state != Fighter.State.GUARD:
			f.set_state(Fighter.State.GUARD)
			f.guard_ticks = 0
		f.guard_ticks += 1
		f.crouching = f.crouch_held
		return
	if f.state != Fighter.State.NEUTRAL:
		f.to_neutral()
	var s := f.stick.limit_length(1.0)
	if s.length() > 0.2:
		var speed := WALK * (1.0 if s.x >= 0.0 else 0.8)
		_shift(f, (f.facing * s.x + _side_axis(f, opp) * s.y) * speed * TICK)


func _try_command(f: Fighter, opp: Fighter) -> bool:
	var button := String(f.buffer.button)
	var dir := int(f.buffer.dir)
	match button:
		"sidestep", "dash":
			f.buffer = {}
			f.to_neutral()
			f.side = dir
			f.set_state(Fighter.State.SIDESTEP if button == "sidestep" else Fighter.State.DASH)
			return true
		"throw":
			f.buffer = {}
			f.to_neutral()
			f.set_state(Fighter.State.THROWING)
			return true
		"state":
			f.buffer = {}
			if f.meter < Fighter.MAX_METER or f.power_used:
				return false
			f.meter = 0.0
			f.power_used = true
			f.power_ticks = POWER_TICKS
			freeze = maxi(freeze, 26)
			if opp.planar().distance_to(f.planar()) < 2.4 and not opp.in_combo():
				opp.slide += (opp.planar() - f.planar()).normalized() * 0.8
			_emit("power_start", f.index)
			return true
	_start_move(f, opp, _resolve(f, button, dir))
	return true


func _resolve(f: Fighter, button: String, dir: int) -> String:
	return Moves.resolve(f.element, button, dir, f.power_ticks > 0, f.native, f.id)


func _start_move(f: Fighter, opp: Fighter, id: String) -> void:
	f.to_neutral()
	f.set_state(Fighter.State.ATTACK)
	f.move = Moves.get_move(id)
	f.move_id = id
	f.mtick = 0
	f.hits_done = 0
	f.buffer = {}
	f.side = 1 if f.stick.y >= 0.0 else -1
	_face(f, opp)
	_emit("start", f.index, {"move": id})


func _attack(f: Fighter, opp: Fighter) -> void:
	f.mtick += 1
	var m := f.move
	var startup := int(m.startup)
	if f.mtick <= int(m.track):
		var want := (opp.planar() - f.planar()).normalized()
		var turn := clampf(f.facing.angle_to(want), -float(m.turn), float(m.turn))
		f.facing = f.facing.rotated(turn)
	if f.mtick <= startup:
		_shift(f, f.facing * float(m.advance) / startup)
		_shift(f, _side_axis(f, opp) * float(f.side) * float(m.lateral) / startup)
		@warning_ignore("integer_division")
		if float(m.inhale) > 0.0 and f.mtick > startup / 3 and opp.pos.y <= 0.01 and _strike_overlaps(f, opp, m):
			_shift(opp, -f.facing * float(m.inhale) / (startup * 0.67))
	if f.link_open():
		_apply_pending_for_link(f)
	if _is_attack(f.buffer):
		var chains := String(m.chain) != "" and String(f.buffer.button) == "L" \
			and int(f.buffer.dir) >= 0 and f.element == int(m.element) and f.pending_element < 0
		if f.link_open() or (chains and f.mtick >= startup + int(m.active)):
			if chains:
				_start_move(f, opp, String(m.chain))
			else:
				_start_move(f, opp, _resolve(f, String(f.buffer.button), int(f.buffer.dir)))
			return
	if f.mtick >= Moves.total_ticks(m):
		f.to_neutral()
		_neutral(f, opp)


func _apply_pending_for_link(f: Fighter) -> void:
	if f.pending_element >= 0:
		_apply_pending(f)


func _gather_attack(f: Fighter, opp: Fighter, contacts: Array[Dictionary]) -> void:
	if f.state != Fighter.State.ATTACK:
		return
	var m: Dictionary = f.move
	var since := f.mtick - int(m.startup)
	match int(m.kind):
		Moves.Kind.PROJECTILE:
			if since == 0:
				var volley := _uid + 1
				for turn: float in (m.fan if not (m.fan as Array).is_empty() else [0.0]):
					_uid += 1
					projectiles.append({"uid": _uid, "volley": volley, "owner": f.index, "move": m, "id": f.move_id, "origin": f.planar(), "y": f.pos.y,
						"aim": f.facing.rotated(turn), "front": 0.0, "life": int(m.life), "fresh": true, "kindled": false})
				_emit("release", f.index, {"move": f.move_id})
			return
		Moves.Kind.BARRIER:
			if since == 0:
				_uid += 1
				barriers.append({"uid": _uid, "owner": f.index, "pos": f.planar() + f.facing * 0.9, "normal": f.facing, "half": 0.9, "life": int(m.life)})
				_emit("barrier", f.index)
			return
		Moves.Kind.DEFLECT:
			return
		Moves.Kind.PILLAR:
			if f.mtick == int(m.lock):
				var to := opp.planar() - f.planar()
				var spot := f.planar() + (to.limit_length(float(m.range)) if float(m.range) > 0.0 else to)
				f.pillar = Vector3(spot.x, 0, spot.y)
				_emit("pillar_mark", f.index, {"pos": f.pillar})
	var idx := Moves.active_index(m, since)
	if idx < f.hits_done:
		return
	m = Moves.stage(m, idx)
	if opp.untouchable() or not _strike_overlaps(f, opp, m):
		return
	f.hits_done = idx + 1
	var aim := f.facing
	if int(m.kind) != Moves.Kind.STRIKE:
		var out := opp.planar() - (Vector2(f.pillar.x, f.pillar.z) if int(m.kind) == Moves.Kind.PILLAR else f.planar())
		if out.length() > 0.05:
			aim = out.normalized()
	contacts.append(_contact(f, opp, m, f.move_id, aim))


func _strike_overlaps(f: Fighter, opp: Fighter, m: Dictionary) -> bool:
	if not _vertical_overlap(f.pos.y, opp, m):
		return false
	var d := opp.planar() - f.planar()
	var reach := float(m.reach) * (1.15 if f.power_ticks > 0 else 1.0) + BODY
	match int(m.kind):
		Moves.Kind.SWEEP:
			return d.length() <= reach and absf(f.facing.angle_to(d)) <= deg_to_rad(float(m.arc)) * 0.5
		Moves.Kind.PILLAR:
			return opp.planar().distance_to(Vector2(f.pillar.x, f.pillar.z)) <= float(m.half) + BODY
	var ahead := d.dot(f.facing)
	return ahead >= float(m.inner) - 0.1 and ahead <= reach and absf(d.cross(f.facing)) <= float(m.half) + BODY


func _vertical_overlap(base: float, opp: Fighter, m: Dictionary) -> bool:
	var foot := opp.pos.y + opp.lift()
	return base + float(m.hi) >= foot and base + float(m.lo) <= foot + opp.height()


## Opposing travelling attacks that cross are settled by the clash table before anyone can be hit.
func _clash_projectiles() -> void:
	for a in projectiles:
		for b in projectiles:
			if int(a.owner) != 0 or int(b.owner) != 1 or int(a.life) <= 0 or int(b.life) <= 0:
				continue
			var from := _travel(a, 0.0) - _travel(b, 0.0)
			var move := _travel(a, 1.0) - _travel(b, 1.0) - from
			var k := clampf(-from.dot(move) / maxf(0.0001, move.length_squared()), 0.0, 1.0)
			if (from + move * k).length() > float(a.move.half) + float(b.move.half) + 0.15:
				continue
			var ea := int(a.move.element)
			var eb := int(b.move.element)
			var rule := Moves.clash(ea, eb)
			var big_a := String(a.id).ends_with("BX")
			var big_b := String(b.id).ends_with("BX")
			var keep: Dictionary = {}
			if big_a != big_b:
				keep = a if big_a else b
			elif int(rule.wins) >= 0:
				keep = a if ea == int(rule.wins) else b
				if rule.has("life"):
					keep.life = mini(int(keep.life), int(rule.life))
				if rule.has("bonus") and not bool(keep.kindled):
					keep.move = (keep.move as Dictionary).duplicate()
					keep.move.damage = float(keep.move.damage) + float(rule.bonus)
					keep.kindled = true
			var at := (_travel(a, k) + _travel(b, k)) * 0.5
			for p: Dictionary in [a, b]:
				if not is_same(p, keep):
					p.life = 0
			_emit("clash", int(keep.owner) if not keep.is_empty() else -1, {"kind": rule.event, "pos": at})
	projectiles = projectiles.filter(func(p: Dictionary) -> bool: return int(p.life) > 0)


func _travel(p: Dictionary, tick_part: float) -> Vector2:
	return (p.origin as Vector2) + (p.aim as Vector2) * (float(p.front) + float(p.move.speed) * TICK * tick_part)


func _gather_projectiles(contacts: Array[Dictionary]) -> void:
	_clash_projectiles()
	var alive: Array[Dictionary] = []
	var landed := {}
	for p in projectiles:
		if landed.has(int(p.volley)):
			continue
		var m: Dictionary = p.move
		var prev := float(p.front)
		var front := prev + (float(m.muzzle) if bool(p.fresh) else float(m.speed) * TICK)
		p.front = front
		p.fresh = false
		p.life -= 1
		var origin: Vector2 = p.origin
		var aim: Vector2 = p.aim
		var stopped := false
		for b in barriers:
			if int(b.owner) != int(p.owner) and _crosses_barrier(origin + aim * prev, origin + aim * front, float(m.half), b):
				b.life = 0
				stopped = true
				_emit("barrier_break", int(b.owner))
		if stopped:
			continue
		var opp := fighters[1 - int(p.owner)]
		var d := opp.planar() - origin
		var ahead := d.dot(aim)
		if not opp.untouchable() and ahead + BODY >= prev - 0.05 and ahead - BODY <= front \
				and absf(d.cross(aim)) <= float(m.half) + BODY and _vertical_overlap(float(p.y), opp, m):
			contacts.append(_contact(fighters[int(p.owner)], opp, m, String(p.id), aim))
			landed[int(p.volley)] = true
			continue
		if int(p.life) <= 0:
			continue
		if beyond(origin + aim * front).length() > 0.4:
			_emit("wall_impact", int(p.owner), {"move": p.id, "pos": origin + aim * front})
			continue
		alive.append(p)
	projectiles = alive.filter(func(p: Dictionary) -> bool: return not landed.has(int(p.volley)))


func _crosses_barrier(a: Vector2, b: Vector2, half: float, wall: Dictionary) -> bool:
	var n: Vector2 = wall.normal
	var c: Vector2 = wall.pos
	var da := (a - c).dot(n)
	var db := (b - c).dot(n)
	if da * db > 0.0:
		return false
	var hit := a.lerp(b, da / (da - db)) if absf(da - db) > 0.00001 else a
	return absf((hit - c).dot(Vector2(-n.y, n.x))) <= float(wall.half) + half


## Outcomes are decided before any contact is applied, so trades are fair.
func _contact(a: Fighter, d: Fighter, m: Dictionary, id: String, aim: Vector2) -> Dictionary:
	var outcome := "hit"
	var low := int(m.height) == Moves.Height.LOW
	if d.state == Fighter.State.ATTACK and int(d.move.kind) == Moves.Kind.DEFLECT and int(m.kind) == Moves.Kind.STRIKE \
			and not low and d.mtick >= int(d.move.startup) and d.mtick < int(d.move.startup) + int(d.move.active):
		outcome = "deflect"
	elif d.state in [Fighter.State.GUARD, Fighter.State.BLOCKSTUN] and d.facing.dot(-aim) > 0.2:
		if d.crouching:
			outcome = "hit" if int(m.height) == Moves.Height.MID else "block"
		else:
			outcome = "hit" if low else "block"
	return {"a": a, "d": d, "m": m, "id": id, "aim": aim, "outcome": outcome,
		"counter": d.state == Fighter.State.ATTACK and d.mtick < int(d.move.startup)}


func _apply(c: Dictionary) -> void:
	var a: Fighter = c.a
	var d: Fighter = c.d
	var m: Dictionary = c.m
	var aim: Vector2 = c.aim
	var same_move := a.state == Fighter.State.ATTACK and a.move_id == String(c.id)
	match String(c.outcome):
		"deflect":
			a.to_neutral()
			a.set_state(Fighter.State.HITSTUN)
			a.stun = 38
			a.slide = Vector2(-aim.y, aim.x) * 0.4
			d.contact_hit = true
			d.contact_tick = d.mtick
			_gain(d, 8.0)
			freeze = maxi(freeze, 5)
		"block":
			var precise := d.state == Fighter.State.GUARD and d.guard_ticks <= 4
			c.precise = precise
			var crouch := d.crouching
			d.set_state(Fighter.State.BLOCKSTUN)
			d.crouching = crouch
			d.stun = maxi(4, int(m.blockstun) - (5 if precise else 0))
			d.slide = aim * float(m.block_push)
			_gain(d, 6.0 if precise else 2.5)
			_gain(a, 1.5)
			freeze = maxi(freeze, 4)
		"hit":
			_apply_hit(a, d, m, String(c.id), aim, bool(c.counter))
			if same_move:
				a.contact_hit = true
				a.contact_tick = a.mtick
			freeze = maxi(freeze, int(m.hitstop))
	_emit("contact", a.index, {"move": c.id, "outcome": c.outcome, "counter": c.counter, "precise": c.get("precise", false), "pos": d.pos})


func _apply_hit(a: Fighter, d: Fighter, m: Dictionary, id: String, aim: Vector2, counter: bool) -> void:
	if not d.in_combo():
		d.end_combo()
	var airborne := d.state == Fighter.State.AIRBORNE
	d.combo_hits += 1
	var damage := float(m.damage) * maxf(0.3, 1.0 - 0.1 * (d.combo_hits - 1))
	damage *= 1.2 if counter else 1.0
	damage *= 1.12 if a.power_ticks > 0 else 1.0
	d.health = maxf(0.0, d.health - damage)
	var holds := bool(m.hold) and airborne and not d.held
	var stun := int(m.stun)
	if int(m.link) > 0 and (holds or not bool(m.hold)):
		stun = int(m.follow) + int(m.link)
	if counter:
		stun += 4
	if d.combo_moves.has(id) and int(m.hits) == 1:
		@warning_ignore("integer_division")
		stun = stun / 2
	stun -= 5 * maxi(0, d.combo_hits - 4)
	d.combo_moves[id] = true
	d.move = {}
	d.move_id = ""
	d.buffer = {}
	d.hold_ticks = 0
	d.reel_ticks = 0
	d.slide = aim * (0.15 if holds else float(m.push))
	var lift := float(m.launch) > 0.0 and d.launches < MAX_LAUNCHES
	if lift or airborne or bool(m.knockdown):
		d.set_state(Fighter.State.AIRBORNE)
		if lift:
			d.launches += 1
			d.vy = float(m.launch)
		elif holds:
			d.held = true
			d.vy = 1.2
			d.hold_ticks = stun
		else:
			d.vy = 2.6
	else:
		d.set_state(Fighter.State.HITSTUN)
	if float(m.pull_to) > 0.0:
		d.reel_ticks = 14
		d.reel_to = float(m.pull_to)
		d.slide = Vector2.ZERO
	d.stun = maxi(1, stun)
	_gain(a, damage * (0.11 if a.last_hit_element in [-1, int(m.element)] else 0.17))
	_gain(d, damage * 0.05)
	a.last_hit_element = int(m.element)


func _gain(f: Fighter, amount: float) -> void:
	if f.power_ticks == 0 and not f.power_used:
		f.meter = minf(Fighter.MAX_METER, f.meter + amount)


func _throw_connects(f: Fighter, opp: Fighter) -> bool:
	return f.planar().distance_to(opp.planar()) <= 1.15 and opp.pos.y <= 0.01 \
		and opp.state in [Fighter.State.NEUTRAL, Fighter.State.GUARD, Fighter.State.ATTACK, Fighter.State.THROWING]


func _thrown(f: Fighter, opp: Fighter) -> void:
	if f.t <= 14 and f.guard_fresh:
		f.to_neutral()
		f.slide = -f.facing * 0.9
		opp.to_neutral()
		_emit("throw_break", f.index)
	elif f.t >= 16:
		f.health = maxf(0.0, f.health - 95.0)
		f.end_combo()
		f.set_state(Fighter.State.KNOCKDOWN)
		f.clear_input()
		f.slide = opp.facing * 1.2
		_gain(opp, 10.0)
		_emit("throw_land", opp.index)


func _physics(f: Fighter, opp: Fighter) -> void:
	if f.reel_ticks > 0:
		var out := (f.planar() - opp.planar()).normalized()
		var goal := opp.planar() + out * minf(f.reel_to, opp.planar().distance_to(f.planar()))
		_shift(f, (goal - f.planar()) / float(f.reel_ticks))
		f.reel_ticks -= 1
	if f.slide.length_squared() > 0.000001:
		_shift(f, f.slide * 0.18)
		f.slide *= 0.82
	if f.pos.y > 0.0 or f.vy > 0.0:
		var g := GRAVITY * (1.0 + 0.08 * maxi(0, f.combo_hits - 1))
		if f.hold_ticks > 0:
			f.hold_ticks -= 1
			g = GRAVITY * 0.3
		f.vy -= g * TICK
		f.pos.y += f.vy * TICK
		if f.pos.y <= 0.0 and f.vy <= 0.0:
			f.pos.y = 0.0
			f.vy = 0.0
			if f.state == Fighter.State.AIRBORNE:
				f.end_combo()
				f.to_neutral()
				f.set_state(Fighter.State.KNOCKDOWN)
				f.buffer = {}
				f.pending_element = -1
				_emit("land", f.index)
			elif f.state == Fighter.State.AIR_RECOVER:
				f.to_neutral()
	var n := _contain(f)
	if n != Vector2.ZERO:
		if f.in_combo() and not f.wall_used and f.slide.dot(n) > 0.8:
			f.wall_used = true
			f.stun += 8
			f.slide = -n * 0.9
			_emit("wall_hit", f.index)


func _separate() -> void:
	var a := fighters[0]
	var b := fighters[1]
	if absf(a.pos.y - b.pos.y) > 0.8:
		return
	var d := b.planar() - a.planar()
	var gap := d.length()
	if gap >= 0.7:
		return
	var n := d / gap if gap > 0.001 else Vector2.RIGHT
	_shift(a, -n * (0.7 - gap) * 0.5)
	_shift(b, n * (0.7 - gap) * 0.5)
	for f in fighters:
		_contain(f)


func _check_round_end() -> void:
	var out_a := fighters[0].health <= 0.0
	var out_b := fighters[1].health <= 0.0
	if not (out_a or out_b) and clock > 0:
		return
	var a := fighters[0].health / Fighter.MAX_HEALTH
	var b := fighters[1].health / Fighter.MAX_HEALTH
	last_winner = -1 if is_equal_approx(a, b) else (0 if a > b else 1)
	phase = Phase.ROUND_END
	for f in fighters:
		f.power_ticks = 0
	if last_winner >= 0:
		wins[last_winner] += 1
		if wins[last_winner] >= 2:
			phase = Phase.MATCH_END
	_emit("round_end", last_winner, {"by": "ko" if out_a or out_b else "time"})
