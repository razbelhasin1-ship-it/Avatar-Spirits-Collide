extends Node3D
## Elemental visuals. Everything here follows simulation state and never decides a hit.

const Moves := preload("res://sim/moves.gd")
const Fighter := preload("res://sim/fighter.gd")
const Duel := preload("res://sim/duel.gd")
const Poses := preload("res://view/fighter_poses.gd")
const FighterView := preload("res://view/fighter_view.gd")

const FLOW := """shader_type spatial;
render_mode cull_disabled, shadows_disabled;
uniform vec3 deep : source_color = vec3(0.05, 0.42, 0.50);
uniform vec3 pale : source_color = vec3(0.84, 0.97, 0.98);
void fragment() {
	float rim = pow(1.0 - abs(dot(normalize(NORMAL), VIEW)), 1.5);
	float band = smoothstep(0.55, 0.92, sin(UV.y * 22.0 - TIME * 11.0 + sin(UV.x * 6.28) * 1.6));
	ALBEDO = mix(deep, pale, clamp(rim * 0.95 + band * 0.45, 0.0, 1.0));
	EMISSION = ALBEDO * 0.28;
	ROUGHNESS = 0.15;
	SPECULAR = 0.7;
	ALPHA = 0.90;
}"""
const EMBER := """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
void fragment() {
	float face = pow(abs(dot(normalize(NORMAL), VIEW)), 1.3);
	float lick = 0.5 + 0.5 * sin(UV.y * 17.0 - TIME * 23.0 + sin(UV.x * 12.56) * 1.8);
	vec3 col = mix(vec3(0.90, 0.16, 0.05), vec3(1.0, 0.56, 0.12), face);
	col = mix(col, vec3(1.0, 0.95, 0.70), smoothstep(0.55, 1.0, face * (0.75 + 0.35 * lick)));
	ALBEDO = col * 1.25;
	ALPHA = clamp((1.0 - UV.y * 0.75) * (0.55 + 0.6 * lick), 0.0, 0.95);
}"""
const GUST := """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
void fragment() {
	float streak = smoothstep(0.25, 0.95, sin(UV.x * 18.85 + UV.y * 7.0 - TIME * 13.0));
	ALBEDO = mix(vec3(0.72, 0.68, 0.90), vec3(1.0), streak);
	ALPHA = (0.14 + 0.52 * streak) * sin(3.14159 * clamp(UV.y, 0.02, 0.98));
}"""

var duel: Duel
var views: Array[FighterView] = []
var orrery: Array[bool] = [false, false]
var arena: Node3D
var _mats: Array[Material] = []
var _limb: Array[Dictionary] = []
var _ribbon: Array[MeshInstance3D] = []
var _shots: Dictionary = {}
var _walls: Dictionary = {}
var _halo: Array[Dictionary] = [{}, {}]
var _pools: Array = []
var _rock: Array[Mesh] = []
var _crest: Mesh
var _time := 0.0


func setup(d: Duel, v: Array[FighterView], orrery_flags: Array[bool], where: Node3D) -> void:
	duel = d
	views = v
	orrery = orrery_flags
	arena = where
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("6d6a78")
	stone.roughness = 0.95
	_mats = [_shader(GUST), _shader(FLOW), stone, _shader(EMBER)]
	for i in 5:
		_rock.append(_rock_mesh(i * 7 + 3))
	_crest = _crest_mesh()
	for i in 2:
		_limb.append({"node": _strip(_mats[0]), "points": PackedVector3Array(), "element": 0})
		_ribbon.append(_strip(_mats[1]))
	for e in 4:
		var pool: Array[CPUParticles3D] = []
		for i in 4:
			pool.append(_particles(e))
		_pools.append({"items": pool, "next": 0})


func _shader(code: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = code
	return m


func _strip(mat: Material, parent: Node3D = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = ImmediateMesh.new()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Rebuilds a round tube through `pts`. UV.x runs around it, UV.y along it.
func _tube(mi: MeshInstance3D, pts: PackedVector3Array, radii: PackedFloat32Array, seg := 7) -> void:
	var im: ImmediateMesh = mi.mesh
	im.clear_surfaces()
	var n := pts.size()
	if n < 2:
		return
	var rings: Array[PackedVector3Array] = []
	var side := Vector3.RIGHT
	for i in n:
		var d := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var u := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized()
		if i > 0 and u.dot(side) < 0.0:
			u = -u
		side = u
		var w := u.cross(d)
		var ring := PackedVector3Array()
		for k in seg + 1:
			var a := TAU * k / seg
			ring.append(u * cos(a) + w * sin(a))
		rings.append(ring)
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n - 1:
		for k in seg:
			for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var r := i + c.x
				var normal := rings[r][k + c.y]
				im.surface_set_normal(normal)
				im.surface_set_uv(Vector2(float(k + c.y) / seg, float(r) / (n - 1)))
				im.surface_add_vertex(pts[r] + normal * radii[r])
	im.surface_end()


func _rock_mesh(seed_value: int) -> Mesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var ball := SphereMesh.new()
	ball.radial_segments = 7
	ball.rings = 3
	ball.radius = 1.0
	ball.height = 2.0
	var arrays := ball.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var moved := {}
	for i in verts.size():
		var key := verts[i].snappedf(0.01)
		if not moved.has(key):
			moved[key] = verts[i] * rng.randf_range(0.74, 1.14)
		verts[i] = moved[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i: int in arrays[Mesh.ARRAY_INDEX]:
		st.add_vertex(verts[i])
	st.generate_normals()
	return st.commit()


## A curling wall of water: the profile is extruded sideways and falls away at both ends.
func _crest_mesh() -> Mesh:
	var profile := [Vector2(-1.3, 0), Vector2(-0.95, 0.24), Vector2(-0.55, 0.58), Vector2(-0.20, 0.90), Vector2(0.12, 1.04),
		Vector2(0.38, 1.0), Vector2(0.50, 0.84), Vector2(0.40, 0.72), Vector2(0.20, 0.74), Vector2(0.06, 0.58), Vector2(0.05, 0.30), Vector2(0.22, 0)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var cols := 14
	var at := func(c: int, r: int) -> void:
		var x := float(c) / cols * 2.0 - 1.0
		var fall := sqrt(maxf(0.0, 1.0 - pow(absf(x), 3.0)))
		var p: Vector2 = profile[r]
		st.set_uv(Vector2(float(c) / cols * 2.0, float(r) / (profile.size() - 1)))
		st.add_vertex(Vector3(x, p.y * (0.25 + 0.75 * fall) * (1.0 + 0.05 * sin(c * 2.1)), p.x * 0.62 + (fall - 1.0) * 0.5))
	for c in cols:
		for r in profile.size() - 1:
			for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				at.call(c + q.x, r + q.y)
	st.index()
	st.generate_normals()
	return st.commit()


func _particles(element: int) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.explosiveness = 0.92
	p.amount = [16, 26, 18, 24][element]
	p.lifetime = [0.45, 0.65, 0.80, 0.55][element]
	p.spread = [70.0, 55.0, 60.0, 50.0][element]
	p.gravity = [Vector3(0, 0.5, 0), Vector3(0, -9.0, 0), Vector3(0, -12.0, 0), Vector3(0, 3.2, 0)][element]
	p.initial_velocity_min = 1.6
	p.initial_velocity_max = 4.6
	p.scale_amount_min = 0.35
	p.scale_amount_max = 1.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	if element == Moves.EARTH:
		p.mesh = _rock_mesh(91)
		p.scale_amount_min = 0.03
		p.scale_amount_max = 0.09
		p.angular_velocity_max = 400.0
		p.material_override = _mats[Moves.EARTH]
	else:
		var dot := SphereMesh.new()
		dot.radius = [0.035, 0.040, 0.0, 0.050][element]
		dot.height = dot.radius * 2.0
		dot.radial_segments = 6
		dot.rings = 3
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = [Color("eae6fb"), Color("a9e6e6"), Color.WHITE, Color("ffb04a")][element]
		dot.material = m
		p.mesh = dot
	add_child(p)
	return p


func burst(at: Vector3, element: int, dir := Vector3.UP) -> void:
	var pool: Dictionary = _pools[element]
	var p: CPUParticles3D = pool.items[pool.next]
	pool.next = (int(pool.next) + 1) % (pool.items as Array).size()
	p.global_position = at
	p.direction = dir
	p.restart()


## A slab of the floor shoved upward, held, then lowered so footing is always restored.
func slab(at: Vector3, yaw: float, extent: Vector3, delay := 0.0, hold := 0.5) -> void:
	var m := MeshInstance3D.new()
	m.mesh = _rock[randi() % _rock.size()]
	m.material_override = _mats[Moves.EARTH]
	m.scale = extent
	m.rotation = Vector3(randf_range(-0.2, 0.2), yaw, randf_range(-0.2, 0.2))
	m.position = Vector3(at.x, -extent.y * 1.2, at.z)
	add_child(m)
	var t := create_tween()
	t.tween_interval(delay)
	t.tween_callback(burst.bind(Vector3(at.x, 0.1, at.z), Moves.EARTH, Vector3.UP))
	t.tween_property(m, "position:y", 0.0, 0.07).set_ease(Tween.EASE_OUT)
	t.tween_interval(hold)
	t.tween_property(m, "position:y", -extent.y * 1.3, 0.35).set_ease(Tween.EASE_IN)
	t.tween_callback(m.queue_free)


func on_events(events: Array[Dictionary]) -> void:
	for e in events:
		var who := int(e.who)
		match String(e.type):
			"contact":
				var element := int(Moves.get_move(e.move).element)
				var at: Vector3 = e.pos
				var f := duel.fighters[who]
				burst(at + Vector3(0, 1.15, 0), element if e.outcome == "hit" else Moves.AIR, Vector3(f.facing.x, 0.5, f.facing.y))
				if element == Moves.EARTH and e.outcome == "hit" and String(e.move) in ["earth.FH", "earth.H", "earth.RL"]:
					slab(at - Vector3(f.facing.x, 0, f.facing.y) * 0.15, atan2(f.facing.x, f.facing.y), Vector3(0.52, 0.62, 0.36))
			"release":
				var f := duel.fighters[who]
				burst(views[who].bone_position("hand_r"), int(Moves.get_move(e.move).element), Vector3(f.facing.x, 0.1, f.facing.y))
			"wall_impact":
				var p: Vector2 = e.pos
				burst(Vector3(p.x, 0.9, p.y), Moves.WATER, Vector3(-p.x, 5.0, -p.y).normalized())
				burst(Vector3(p.x, 0.6, p.y), int(Moves.get_move(e.move).element), Vector3.UP)
				if arena and arena.has_method("shove"):
					arena.shove(Vector3(p.x, 2.2, p.y))
			"wall_hit", "land":
				burst(duel.fighters[who].pos + Vector3(0, 0.15, 0), Moves.AIR, Vector3.UP)
			"pillar_mark":
				_pillar(e.pos)
			"power_start":
				_raise_halo(who)
			"power_end", "round_end":
				for i in 2:
					if e.type == "round_end" or i == who:
						_drop_halo(i)


func clear() -> void:
	for i in 2:
		_drop_halo(i)
	for d: Dictionary in [_shots, _walls]:
		for k: int in d.keys():
			(d[k] as Node3D).queue_free()
		d.clear()


func _process(delta: float) -> void:
	if duel == null:
		return
	_time += delta
	for i in 2:
		_update_limb(i)
		_update_ribbon(i)
		_update_halo(i, delta)
	_update_shots()


func _striking_bone(id: String) -> String:
	var hit := Poses.with(Poses.stance(int(Moves.get_move(id).element)), Poses.KEYS[id][1])
	if (hit.fr as Vector3).y > 0.05:
		return "foot_r"
	return "hand_l" if (hit.hl as Vector3).z > (hit.hr as Vector3).z else "hand_r"


func _update_limb(i: int) -> void:
	var f := duel.fighters[i]
	var trail := _limb[i]
	var pts: PackedVector3Array = trail.points
	var live := f.state == Fighter.State.ATTACK and f.move_id != "" and f.element != Moves.EARTH and f.move_id != "water.B" \
		and f.mtick > int(f.move.startup) * 0.5 and f.mtick < int(f.move.startup) + int(f.move.active) + 5
	if live:
		if int(trail.element) != f.element:
			pts = PackedVector3Array()
			trail.element = f.element
			(trail.node as MeshInstance3D).material_override = _mats[f.element]
		pts.insert(0, views[i].bone_position(_striking_bone(f.move_id)))
		if pts.size() > 11:
			pts.resize(11)
	elif pts.size() > 0:
		pts.resize(maxi(0, pts.size() - 2))
	trail.points = pts
	var radii := PackedFloat32Array()
	for k in pts.size():
		radii.append(lerpf(0.13, 0.012, float(k) / maxf(1.0, pts.size() - 1.0)) * (1.35 if f.power_ticks > 0 else 1.0))
	_tube(trail.node, pts, radii)


## Undertow: one continuous ribbon that stays attached until the pull ends.
func _update_ribbon(i: int) -> void:
	var f := duel.fighters[i]
	var opp := duel.fighters[1 - i]
	var pts := PackedVector3Array()
	var radii := PackedFloat32Array()
	if f.state == Fighter.State.ATTACK and f.move_id == "water.B":
		var startup := float(f.move.startup)
		var out := clampf((f.mtick - startup * 0.45) / (startup * 0.55), 0.0, 1.0)
		var fade := 1.0 - clampf((f.mtick - startup - 14.0) / 8.0, 0.0, 1.0)
		if out > 0.0 and fade > 0.0:
			var hand := views[i].bone_position("hand_l")
			var ahead := Vector3(f.facing.x, 0, f.facing.y)
			var tip := hand + ahead * float(f.move.reach) * out * out
			tip.y = 1.15
			if f.contact_hit:
				tip = views[1 - i].bone_position("chest") + Vector3(0, 0.05, 0)
			var side := Vector3(-ahead.z, 0, ahead.x)
			for k in 20:
				var t := k / 19.0
				var bow := sin(t * PI)
				pts.append(hand.lerp(tip, t) + Vector3(0, bow * 0.20, 0) + side * sin(t * 7.5 - _time * 11.0) * 0.12 * bow)
				radii.append((0.055 + 0.045 * bow + (0.05 if k > 16 else 0.0)) * fade)
			if f.contact_hit and opp.reel_ticks > 0:
				for k in 9:
					var a := TAU * k / 8.0 + _time * 9.0
					pts.append(tip + Vector3(cos(a) * 0.30, 0.02 * k, sin(a) * 0.30))
					radii.append(0.055 * fade)
	_tube(_ribbon[i], pts, radii)


func _update_shots() -> void:
	var seen := {}
	for p in duel.projectiles:
		var uid := int(p.uid)
		seen[uid] = true
		if not _shots.has(uid):
			_shots[uid] = _make_shot(p)
		_move_shot(_shots[uid], p)
	for uid: int in _shots.keys():
		if not seen.has(uid):
			(_shots[uid] as Node3D).queue_free()
			_shots.erase(uid)
	seen.clear()
	for b in duel.barriers:
		var uid := int(b.uid)
		seen[uid] = true
		if not _walls.has(uid):
			var wall := MeshInstance3D.new()
			wall.mesh = _rock[2]
			wall.material_override = _mats[Moves.EARTH]
			wall.scale = Vector3(float(b.half) * 1.05, 1.25, 0.26)
			wall.position = Vector3((b.pos as Vector2).x, 0.35, (b.pos as Vector2).y)
			wall.rotation = Vector3(-0.22, atan2((b.normal as Vector2).x, (b.normal as Vector2).y), 0)
			add_child(wall)
			burst(wall.position, Moves.EARTH)
			_walls[uid] = wall
	for uid: int in _walls.keys():
		if not seen.has(uid):
			burst((_walls[uid] as Node3D).position + Vector3(0, 0.4, 0), Moves.EARTH)
			(_walls[uid] as Node3D).queue_free()
			_walls.erase(uid)


func _make_shot(p: Dictionary) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	var aim: Vector2 = p.aim
	n.rotation.y = atan2(aim.x, aim.y)
	var m: Dictionary = p.move
	var id := String(p.id)
	n.set_meta("id", id)
	n.set_meta("slabs", 0)
	match id:
		"earth.B":
			var stone := MeshInstance3D.new()
			stone.mesh = _rock[0]
			stone.material_override = _mats[Moves.EARTH]
			stone.scale = Vector3.ONE * 0.30
			stone.position.y = 1.0
			n.add_child(stone)
		"water.FB", "water.BX":
			var wave := MeshInstance3D.new()
			wave.mesh = _crest
			wave.material_override = _mats[Moves.WATER]
			wave.scale = Vector3(float(m.half) + 0.25, float(m.hi) + 0.15, float(m.hi) * 0.9)
			wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.add_child(wave)
		"earth.BX":
			pass
		_:
			for i in (4 if id == "air.BX" else 3 if id == "air.B" else 1):
				_strip(_mats[int(m.element)], n)
	if int(m.element) == Moves.FIRE:
		var glow := OmniLight3D.new()
		glow.light_color = Color("ff9a45")
		glow.light_energy = 1.6
		glow.omni_range = 3.2
		glow.position.y = 1.2
		n.add_child(glow)
	return n


func _move_shot(n: Node3D, p: Dictionary) -> void:
	var at: Vector2 = (p.origin as Vector2) + (p.aim as Vector2) * float(p.front)
	n.position = Vector3(at.x, float(p.y), at.y)
	match String(n.get_meta("id")):
		"earth.B":
			(n.get_child(0) as Node3D).rotation = Vector3(_time * 9.0, _time * 4.0, 0)
		"earth.BX":
			var due := int(float(p.front) / 0.62)
			while int(n.get_meta("slabs")) < due:
				var k := int(n.get_meta("slabs")) + 1
				n.set_meta("slabs", k)
				var s: Vector2 = (p.origin as Vector2) + (p.aim as Vector2) * k * 0.62 + Vector2(-(p.aim as Vector2).y, (p.aim as Vector2).x) * (0.30 if k % 2 == 0 else -0.30)
				slab(Vector3(s.x, 0, s.y), n.rotation.y, Vector3(0.44, 0.55 + 0.16 * (k % 3), 0.34), 0.0, 0.35)
		"air.B":
			for i in 3:
				var pts := PackedVector3Array()
				var radii := PackedFloat32Array()
				for k in 13:
					var a := k * 0.55 + _time * 19.0 + TAU * i / 3.0
					var r := 0.05 + 0.017 * k
					pts.append(Vector3(cos(a) * r, 1.25 + sin(a) * r, -k * 0.12))
					radii.append(0.050 * sin(PI * (k + 0.6) / 13.2))
				_tube(n.get_child(i), pts, radii, 5)
		"air.BX":
			for i in 4:
				var pts := PackedVector3Array()
				var radii := PackedFloat32Array()
				for k in 20:
					var h := k / 19.0
					var a := h * 7.0 - _time * 12.0 + TAU * i / 4.0
					var r := 0.26 + 0.62 * h
					pts.append(Vector3(cos(a) * r, h * 2.7, sin(a) * r))
					radii.append(0.10 * sin(PI * clampf(h, 0.06, 0.94)) + 0.02)
				_tube(n.get_child(i), pts, radii, 5)
		"fire.B":
			var pts := PackedVector3Array()
			var radii := PackedFloat32Array()
			for k in 12:
				var h := k / 11.0
				pts.append(Vector3(0.03 * sin(_time * 30.0 + k), 1.2 + 0.10 * h * h, 0.18 - h * 1.15))
				radii.append(0.20 * sqrt(sin(PI * clampf(h * 0.94 + 0.05, 0.0, 1.0))) * (1.0 - h * 0.55))
			_tube(n.get_child(0), pts, radii, 8)


func _pillar(at: Vector3) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.70
	torus.outer_radius = 0.82
	ring.mesh = torus
	ring.scale.y = 0.15
	ring.material_override = _mats[Moves.FIRE]
	ring.position = Vector3(at.x, 0.03, at.z)
	add_child(ring)
	var strips: Array[MeshInstance3D] = []
	for i in 4:
		strips.append(_strip(_mats[Moves.FIRE], ring))
	var t := create_tween()
	t.tween_interval(22.0 / 60.0)
	t.tween_method(func(k: float) -> void:
		ring.scale.y = 1.0
		for i in 4:
			var pts := PackedVector3Array()
			var radii := PackedFloat32Array()
			for j in 16:
				var h := j / 15.0
				var a := h * 6.0 - _time * 15.0 + TAU * i / 4.0
				pts.append(Vector3(cos(a) * (0.30 + 0.30 * h), h * 3.0 * minf(1.0, k * 4.0), sin(a) * (0.30 + 0.30 * h)))
				radii.append(0.17 * (1.0 - h * 0.7) * (1.0 - smoothstep(0.7, 1.0, k)))
			_tube(strips[i], pts, radii, 6), 0.0, 1.0, 0.75)
	t.tween_callback(ring.queue_free)


## Orrery Form builds four separate layers. Clear Form only gets rising wisps and light.
func _raise_halo(i: int) -> void:
	_drop_halo(i)
	var root := Node3D.new()
	add_child(root)
	var h := {"root": root, "grow": 0.0, "air": [], "water": [], "fire": [], "rocks": [], "wisps": []}
	var glow := OmniLight3D.new()
	glow.light_color = Color("dbe8ff")
	glow.light_energy = 1.3
	glow.omni_range = 4.0
	glow.position.y = 1.4
	root.add_child(glow)
	if orrery[i]:
		for k in 3:
			(h.air as Array).append(_strip(_mats[Moves.AIR], root))
			(h.fire as Array).append(_strip(_mats[Moves.FIRE], root))
		(h.water as Array).append(_strip(_mats[Moves.WATER], root))
		for k in 9:
			var stone := MeshInstance3D.new()
			stone.mesh = _rock[k % _rock.size()]
			stone.material_override = _mats[Moves.EARTH]
			stone.scale = Vector3.ONE * (0.11 + 0.05 * (k % 3))
			root.add_child(stone)
			(h.rocks as Array).append(stone)
	else:
		for k in 5:
			(h.wisps as Array).append(_strip(_mats[Moves.AIR], root))
	_halo[i] = h
	for k in 6:
		var a := TAU * k / 6.0
		burst(duel.fighters[i].pos + Vector3(cos(a), 0.2, sin(a)), Moves.AIR if k % 2 == 0 else Moves.WATER)


func _drop_halo(i: int) -> void:
	if _halo[i].is_empty():
		return
	var at: Vector3 = (_halo[i].root as Node3D).position + Vector3(0, 0.9, 0)
	for e in 4:
		burst(at, e, Vector3.DOWN if e in [Moves.WATER, Moves.EARTH] else Vector3.UP)
	(_halo[i].root as Node3D).queue_free()
	_halo[i] = {}


func _orbit(a: float, radius: float, tilt: Basis) -> Vector3:
	return tilt * Vector3(cos(a) * radius, 0, sin(a) * radius) + Vector3(0, 1.02, 0)


func _arc(node: MeshInstance3D, from: float, span: float, radius: float, tilt: Basis, thick: float, wobble: float, closed := false) -> void:
	var pts := PackedVector3Array()
	var radii := PackedFloat32Array()
	var n := 34 if closed else 15
	for k in n:
		var t := float(k) / (n - 1)
		var a := from + span * t
		pts.append(_orbit(a, radius + sin(a * 3.0 + _time * 4.0) * wobble, tilt))
		radii.append(thick * (0.75 + 0.25 * sin(a * 2.0 + _time * 3.0)) if closed else thick * sin(PI * clampf(t, 0.04, 0.96)))
	_tube(node, pts, radii, 6)


func _update_halo(i: int, delta: float) -> void:
	var h := _halo[i]
	if h.is_empty():
		return
	var f := duel.fighters[i]
	var root: Node3D = h.root
	h.grow = minf(1.0, float(h.grow) + delta * 2.4)
	var pressed := 0.80 if f.state in [Fighter.State.GUARD, Fighter.State.BLOCKSTUN] else 1.0
	var target := views[i].global_position
	var drift := target - root.position
	root.position = root.position.lerp(target, 1.0 - exp(-16.0 * delta)) if float(h.grow) > 0.1 else target
	root.rotation = Vector3(clampf(drift.z, -0.4, 0.4) * 0.5, 0, -clampf(drift.x, -0.4, 0.4) * 0.5)
	var s := float(h.grow) * pressed
	for k in (h.air as Array).size():
		_arc(h.air[k], _time * 3.4 + TAU * k / 3.0, 1.75, 1.52 * s, Basis(Vector3.RIGHT, 0.20), 0.105, 0.05)
	for k in (h.water as Array).size():
		_arc(h.water[k], -_time * 1.5, TAU, 1.20 * s, Basis(Vector3.BACK, -0.52) * Basis(Vector3.RIGHT, 0.12), 0.050, 0.07, true)
	for k in (h.fire as Array).size():
		_arc(h.fire[k], _time * 2.5 + TAU * k / 3.0, 1.05, 1.36 * s, Basis(Vector3.RIGHT, 1.12) * Basis(Vector3.BACK, 0.3), 0.075, 0.04)
	for k in (h.rocks as Array).size():
		var stone: Node3D = h.rocks[k]
		var a := _time * (0.85 + 0.06 * (k % 4)) + TAU * k / 9.0
		stone.position = _orbit(a, (1.66 + 0.14 * sin(k * 1.7)) * s, Basis(Vector3.BACK, 0.38) * Basis(Vector3.RIGHT, -0.16))
		stone.rotation = Vector3(_time * (0.9 + k * 0.13), _time * 0.7 + k, 0)
	for k in (h.wisps as Array).size():
		var pts := PackedVector3Array()
		var radii := PackedFloat32Array()
		var phase := fposmod(_time * 0.8 + k * 0.2, 1.0)
		for j in 9:
			var t := j / 8.0
			var a := TAU * k / 5.0 + t * 0.9 + _time * 0.6
			pts.append(Vector3(cos(a) * 0.44, phase * 1.5 + t * 0.7, sin(a) * 0.44))
			radii.append(0.028 * sin(PI * clampf(t, 0.05, 0.95)) * sin(PI * phase))
		_tube(h.wisps[k], pts, radii, 5)
