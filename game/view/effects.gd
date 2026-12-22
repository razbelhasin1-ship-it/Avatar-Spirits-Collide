extends Node3D
## Elemental visuals. Everything here follows simulation state and never decides a hit.
## Flowing shapes are pooled tubes bent on the GPU: the script only supplies sixteen control points each.

const Moves := preload("res://sim/moves.gd")
const Fighter := preload("res://sim/fighter.gd")
const Duel := preload("res://sim/duel.gd")
const Poses := preload("res://view/fighter_poses.gd")
const FighterView := preload("res://view/fighter_view.gd")

const N := 16  ## Control points per strand, matching the shader.
const TINTS: Array[Color] = [Color("dcd2fa"), Color("8fe0dc"), Color("d9a45c"), Color("ffb04a")]
const BEND := """
uniform vec4 knots[16];
vec4 along(float t) {
	float f = clamp(t, 0.0, 1.0) * 15.0;
	int i = int(min(f, 14.0));
	float k = f - float(i);
	vec4 a = knots[max(i - 1, 0)]; vec4 b = knots[i]; vec4 c = knots[i + 1]; vec4 d = knots[min(i + 2, 15)];
	return 0.5 * (2.0 * b + (c - a) * k + (2.0 * a - 5.0 * b + 4.0 * c - d) * k * k + (3.0 * b - a - 3.0 * c + d) * k * k * k);
}
void vertex() {
	vec4 p = along(UV.y);
	vec3 dir = normalize(along(UV.y + 0.02).xyz - along(UV.y - 0.02).xyz + vec3(0.00001));
	vec3 u = normalize(cross(dir, abs(dir.y) < 0.96 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	vec3 n = u * cos(UV.x * TAU) + cross(dir, u) * sin(UV.x * TAU);
	VERTEX = p.xyz + n * max(p.w, 0.0);
	NORMAL = n;
}
"""
const GUST := """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;""" + BEND + """
void fragment() {
	float streak = smoothstep(0.25, 0.95, sin(UV.x * 18.85 + UV.y * 7.0 - TIME * 13.0));
	ALBEDO = mix(vec3(0.72, 0.68, 0.90), vec3(1.0), streak);
	ALPHA = (0.14 + 0.52 * streak) * sin(3.14159 * clamp(UV.y, 0.02, 0.98));
}"""
const WET := """
	float rim = pow(1.0 - abs(dot(normalize(NORMAL), VIEW)), 1.5);
	float band = smoothstep(0.55, 0.92, sin(UV.y * 22.0 - TIME * 11.0 + sin(UV.x * 6.28) * 1.6));
	ALBEDO = mix(vec3(0.004, 0.147, 0.214), vec3(0.68, 0.93, 0.95), clamp(rim * 0.95 + band * 0.45, 0.0, 1.0));
	EMISSION = ALBEDO * 0.28;
	ROUGHNESS = 0.15;
	SPECULAR = 0.7;
	ALPHA = 0.90;
}"""
const FLOW := """shader_type spatial;
render_mode cull_disabled, shadows_disabled;""" + BEND + "void fragment() {" + WET
const WAVE := """shader_type spatial;
render_mode cull_disabled, shadows_disabled;
void fragment() {""" + WET
const EMBER := """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;""" + BEND + """
void fragment() {
	float face = pow(abs(dot(normalize(NORMAL), VIEW)), 1.3);
	float lick = 0.5 + 0.5 * sin(UV.y * 17.0 - TIME * 23.0 + sin(UV.x * 12.56) * 1.8);
	vec3 col = mix(vec3(0.90, 0.16, 0.05), vec3(1.0, 0.56, 0.12), face);
	col = mix(col, vec3(1.0, 0.95, 0.70), smoothstep(0.55, 1.0, face * (0.75 + 0.35 * lick)));
	ALBEDO = col * 1.25;
	ALPHA = clamp((1.0 - UV.y * 0.75) * (0.55 + 0.6 * lick), 0.0, 0.95);
}"""
const STAR := """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_test_disabled;
// Cel impact mark: a spiked star for a hit, a bright arc for a block.
uniform float age = 1.0;
uniform float turn = 0.0;
uniform float ring = 0.0;
uniform vec3 tint : source_color = vec3(1.0);
void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size.x, INV_VIEW_MATRIX[1] * size.x, INV_VIEW_MATRIX[2] * size.x, MODEL_MATRIX[3]);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x) + turn;
	float spikes = 0.26 + 0.74 * pow(abs(cos(a * 3.5 + 0.8 * sin(a * 2.0 + turn))), 5.0);
	float outer = mix(spikes * mix(0.45, 1.0, smoothstep(0.0, 0.5, age)), 0.45 + 0.45 * age, ring);
	float inner = mix(outer * smoothstep(0.30, 1.0, age), outer - 0.16 * (1.0 - age), ring);
	if (r > outer || r < inner || age >= 1.0) discard;
	ALBEDO = mix(vec3(1.0), tint, smoothstep(outer * 0.35, outer, r));
}"""


## One bendable tube.
class Strand:
	var node := MeshInstance3D.new()
	var element := 0
	var knots := PackedVector4Array()
	var skins: Dictionary = {}


var duel: Duel
var views: Array[FighterView] = []
var orrery: Array[bool] = [false, false]
var arena: Node3D
var reduced := false
var _shaders: Array[Shader] = [Shader.new(), Shader.new(), null, Shader.new()]
var _tube: ArrayMesh
var _spare: Array[Strand] = []
var _stone := ShaderMaterial.new()
var _ice := StandardMaterial3D.new()
var _water := ShaderMaterial.new()
var _rock: Array[Mesh] = []
var _crest: Mesh
var _pools: Array[Dictionary] = []
var _clouds: Dictionary = {}
var _slabs: Array[MeshInstance3D] = []
var _next_slab := 0
var _stars: Array[MeshInstance3D] = []
var _next_star := 0
var _limb: Array[Dictionary] = []
var _extra: Array[Array] = []  ## Three strands per fighter for ribbons, streams and cones.
var _struck: Array[int] = [-1, -1]
var _shots: Dictionary = {}
var _walls: Dictionary = {}
var _halo: Array[Dictionary] = [{}, {}]
var _live: Array[Dictionary] = []
var _time := 0.0


func setup(d: Duel, v: Array[FighterView], orrery_flags: Array[bool], where: Node3D, fewer := false) -> void:
	duel = d
	views = v
	orrery = orrery_flags
	arena = where
	reduced = fewer
	_shaders[Moves.AIR].code = GUST
	_shaders[Moves.WATER].code = FLOW
	_shaders[Moves.FIRE].code = EMBER
	_water.shader = Shader.new()
	_water.shader.code = WAVE
	_stone.shader = preload("res://view/stone.gdshader")
	_stone.set_shader_parameter("tint", Color("938c98").lerp(arena.rubble, 0.55) if arena else Color("938c98"))
	_ice.albedo_color = Color("cfeef6")
	_ice.emission_enabled = true
	_ice.emission = Color("5fb4c8")
	_ice.emission_energy_multiplier = 0.35
	_ice.roughness = 0.2
	_tube = _tube_mesh()
	for i in 5:
		_rock.append(_rock_mesh(i * 7 + 3))
	_crest = _crest_mesh()
	for i in 2:
		_limb.append({"strand": _take(Moves.AIR), "marks": []})
		_extra.append([_take(Moves.WATER), _take(Moves.WATER), _take(Moves.WATER)])
	for e in 4:
		var pool: Array[CPUParticles3D] = []
		for i in 3:
			pool.append(_particles(e))
		_pools.append({"items": pool, "next": 0})
	_clouds = {"items": [_cloud_emitter(), _cloud_emitter(), _cloud_emitter()], "next": 0}
	for i in 18:
		var m := MeshInstance3D.new()
		m.mesh = _rock[i % _rock.size()]
		m.material_override = _stone
		m.visible = false
		add_child(m)
		_slabs.append(m)
	var star := Shader.new()
	star.code = STAR
	for i in 4:
		var m := MeshInstance3D.new()
		m.mesh = QuadMesh.new()
		m.material_override = ShaderMaterial.new()
		(m.material_override as ShaderMaterial).shader = star
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.custom_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
		m.visible = false
		add_child(m)
		_stars.append(m)


## Draws one of everything, too small to notice, so no first use stalls during a fight.
func warm_up() -> void:
	for e in 4:
		if e != Moves.EARTH:
			var s := _take(e)
			for k in N:
				s.knots[k] = Vector4(0.002 * k, 0.9 + 0.01 * e, 0, 0.001)
			_bend(s, Transform3D.IDENTITY)
			_run(0.3, func(_k: float) -> void: pass, _give.bind(s))
		var p: CPUParticles3D = _pools[e].items[0]
		p.scale = Vector3.ONE * 0.01
		burst(Vector3(0, 0.9, 0), e)
		_run(1.0, func(_k: float) -> void: pass, func() -> void: p.scale = Vector3.ONE)
		_pools[e].next = 1
	cloud(Vector3(0, 0.9, 0), Color(1, 1, 1, 0.004))
	impact(Vector3(0, 0.9, 0), Moves.AIR, 0.004)
	for kind in ["wave", "stone"]:
		var n := _solid(kind)
		n.position = Vector3(0, 0.9, 0)
		n.scale = Vector3.ONE * 0.003
		_run(0.3, func(_k: float) -> void: pass, func() -> void: n.visible = false)


# ---------------------------------------------------------------- building blocks

func _tube_mesh() -> ArrayMesh:
	var around := 6
	var rows := 26
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()
	for r in rows + 1:
		for k in around + 1:
			points.append(Vector3.ZERO)
			normals.append(Vector3.UP)
			uvs.append(Vector2(float(k) / around, float(r) / rows))
	for r in rows:
		for k in around:
			var a := r * (around + 1) + k
			index.append_array([a, a + around + 1, a + around + 2, a, a + around + 2, a + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _take(element: int) -> Strand:
	var s: Strand
	if _spare.is_empty():
		s = Strand.new()
		s.knots.resize(N)
		s.node.mesh = _tube
		s.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.node.custom_aabb = AABB(Vector3(-9, -3, -9), Vector3(18, 9, 18))
		s.node.visible = false
		add_child(s.node)
	else:
		s = _spare.pop_back()
	_dress(s, element)
	return s


func _dress(s: Strand, element: int) -> void:
	if not s.skins.has(element):
		var m := ShaderMaterial.new()
		m.shader = _shaders[element]
		s.skins[element] = m
	s.element = element
	s.node.material_override = s.skins[element]


func _give(s: Strand) -> void:
	s.node.visible = false
	_spare.append(s)


func _bend(s: Strand, at: Transform3D) -> void:
	s.node.transform = at
	s.node.visible = true
	(s.skins[s.element] as ShaderMaterial).set_shader_parameter("knots", s.knots)


## A timed effect. `done` always runs, also when a round is cleared early.
func _run(life: float, step: Callable, done := Callable()) -> void:
	_live.append({"age": 0.0, "life": life, "step": step, "done": done})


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
	p.amount = int(float([16, 26, 18, 24][element]) * (0.45 if reduced else 1.0))
	p.lifetime = [0.45, 0.65, 0.80, 0.55][element]
	p.spread = [70.0, 55.0, 60.0, 50.0][element]
	p.gravity = [Vector3(0, 0.5, 0), Vector3(0, -9.0, 0), Vector3(0, -12.0, 0), Vector3(0, 3.2, 0)][element]
	p.initial_velocity_min = 1.6
	p.initial_velocity_max = 4.6
	p.scale_amount_min = 0.35
	p.scale_amount_max = 1.0
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.scale_amount_curve = _fade_curve()
	if element == Moves.EARTH:
		p.mesh = _rock[1]
		p.scale_amount_min = 0.03
		p.scale_amount_max = 0.09
		p.angular_velocity_max = 400.0
		p.material_override = _stone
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


func _fade_curve() -> Curve:
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	return curve


## Soft puffs for steam, dust and breath.
func _cloud_emitter() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.explosiveness = 0.85
	p.amount = 6 if reduced else 13
	p.lifetime = 0.95
	p.spread = 80.0
	p.direction = Vector3.UP
	p.gravity = Vector3(0, 0.9, 0)
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 1.9
	p.damping_min = 1.0
	p.damping_max = 2.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	p.color_ramp = fade
	var q := QuadMesh.new()
	q.size = Vector2(1.05, 1.05)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	# Puffs that have not started yet have no size. Without this they show up as black discs.
	m.billboard_keep_scale = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	soft.gradient = Gradient.new()
	soft.gradient.colors = PackedColorArray([Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	m.albedo_texture = soft
	q.material = m
	p.mesh = q
	add_child(p)
	return p


func cloud(at: Vector3, color: Color) -> void:
	var p: CPUParticles3D = _clouds.items[_clouds.next]
	_clouds.next = (int(_clouds.next) + 1) % (_clouds.items as Array).size()
	p.global_position = at
	p.color = color
	p.restart()


func burst(at: Vector3, element: int, dir := Vector3.UP) -> void:
	var pool := _pools[element]
	var p: CPUParticles3D = pool.items[pool.next]
	pool.next = (int(pool.next) + 1) % (pool.items as Array).size()
	p.global_position = at
	p.direction = dir
	p.restart()


## Impact mark, readable at phone size. `ring` marks a block.
func impact(at: Vector3, element: int, size: float, ring := false) -> void:
	var m := _stars[_next_star]
	_next_star = (_next_star + 1) % _stars.size()
	var mat: ShaderMaterial = m.material_override
	m.position = at
	m.scale = Vector3.ONE * size
	m.visible = true
	mat.set_shader_parameter("tint", TINTS[element])
	mat.set_shader_parameter("turn", randf() * TAU)
	mat.set_shader_parameter("ring", 1.0 if ring else 0.0)
	_run(0.20, func(k: float) -> void: mat.set_shader_parameter("age", k), func() -> void: m.visible = false)


## A slab of the floor shoved upward, held, then lowered so footing is always restored.
func slab(at: Vector3, yaw: float, extent: Vector3, delay := 0.0, hold := 0.5) -> void:
	var m := _slabs[_next_slab]
	_next_slab = (_next_slab + 1) % _slabs.size()
	m.scale = extent
	m.rotation = Vector3(randf_range(-0.2, 0.2), yaw, randf_range(-0.2, 0.2))
	m.visible = false
	var life := delay + 0.07 + hold + 0.35
	var stamp := Time.get_ticks_usec()
	m.set_meta("stamp", stamp)
	var state := [false]
	_run(life, func(k: float) -> void:
		if int(m.get_meta("stamp")) != stamp:
			return
		var t := k * life - delay
		if t < 0.0:
			return
		if not state[0]:
			state[0] = true
			m.visible = true
			burst(Vector3(at.x, 0.1, at.z), Moves.EARTH, Vector3.UP)
		var up := minf(1.0, t / 0.07)
		var down := clampf((t - 0.07 - hold) / 0.35, 0.0, 1.0)
		m.position = Vector3(at.x, lerpf(-extent.y * 1.2, 0.0, up * (2.0 - up)) - extent.y * 1.3 * down * down, at.z),
		func() -> void:
			if int(m.get_meta("stamp")) == stamp:
				m.visible = false)


## Ring that runs outward along the floor.
func _ring(at: Vector3, element: int, from: float, to: float, life: float, thick := 0.05) -> void:
	if element == Moves.EARTH:
		cloud(at + Vector3(0, 0.15, 0), Color(0.80, 0.72, 0.62, 0.5))
		return
	var s := _take(element)
	_run(life, func(k: float) -> void:
		var r := lerpf(from, to, k * (2.0 - k))
		for j in N:
			var a := TAU * j / (N - 1.0) + _time * 2.0
			s.knots[j] = Vector4(cos(a) * r, 0.08 + 0.04 * sin(a * 3.0), sin(a) * r, thick * (1.0 - k))
		_bend(s, Transform3D(Basis.IDENTITY, at)), _give.bind(s))


# ---------------------------------------------------------------- events

func on_events(events: Array[Dictionary]) -> void:
	for e in events:
		var who := int(e.who)
		match String(e.type):
			"contact":
				_on_contact(e, who)
			"release":
				var f := duel.fighters[who]
				burst(views[who].bone_position("hand_r"), int(Moves.get_move(e.move).element), Vector3(f.facing.x, 0.1, f.facing.y))
			"wall_impact":
				var p: Vector2 = e.pos
				var m := Moves.get_move(e.move)
				burst(Vector3(p.x, 0.8, p.y), int(m.element), Vector3(-p.x, 5.0, -p.y).normalized())
				if arena:
					arena.respond(int(m.element), Vector3(p.x, 0.9, p.y), 1.0 + float(m.damage) / 90.0)
			"wall_hit":
				var at := duel.fighters[who].pos
				burst(at + Vector3(0, 0.9, 0), Moves.EARTH)
				if arena:
					arena.respond(Moves.EARTH, at + Vector3(0, 0.9, 0), 1.4)
			"land":
				cloud(duel.fighters[who].pos + Vector3(0, 0.15, 0), Color(0.86, 0.82, 0.80, 0.45))
			"throw_land":
				cloud(duel.fighters[1 - who].pos + Vector3(0, 0.15, 0), Color(0.86, 0.82, 0.80, 0.6))
			"pillar_mark":
				_vent(who, e.pos)
			"clash":
				_on_clash(e)
			"switch":
				_ring(duel.fighters[who].pos, int(e.to), 0.25, 0.80, 0.30, 0.035)
			"power_start":
				_raise_halo(who)
				_ring(duel.fighters[who].pos, Moves.AIR, 0.4, 3.4, 0.55, 0.12)
				if arena:
					arena.respond(duel.fighters[who].element, duel.fighters[who].pos + Vector3(0, 0.3, 0), 2.4)
			"power_end", "round_end":
				for i in 2:
					if e.type == "round_end" or i == who:
						_drop_halo(i)


func _on_contact(e: Dictionary, who: int) -> void:
	var m := Moves.get_move(e.move)
	var element := int(m.element)
	var f := duel.fighters[who]
	var foe := duel.fighters[1 - who]
	var height := 1.15
	if int(m.height) == Moves.Height.LOW:
		height = 0.35
	elif int(m.height) == Moves.Height.HIGH:
		height = 1.45
	if foe.state == Fighter.State.AIRBORNE:
		height = minf(height, 0.95)
	var at: Vector3 = (e.pos as Vector3) + Vector3(0, height, 0) - Vector3(f.facing.x, 0, f.facing.y) * 0.22
	var weight := clampf(float(m.damage) / 110.0, 0.2, 1.2)
	if e.outcome == "hit":
		burst(at, element, Vector3(f.facing.x, 0.5, f.facing.y))
		impact(at, element, 0.75 + weight * 0.95)
		if weight > 0.7 and arena:
			arena.respond(element, e.pos, weight)
		if foe.hold_ticks > 0:
			_cradle(1 - who)
	else:
		impact(at, element, 0.85, true)
		burst(at, Moves.AIR, Vector3(-f.facing.x, 0.4, -f.facing.y))
		# Fire on a water guard, or water on a fire guard, turns to steam.
		if (element == Moves.WATER and foe.element == Moves.FIRE) or (element == Moves.FIRE and foe.element == Moves.WATER):
			cloud(at, Color(0.95, 0.97, 1.0, 0.45))


## A caught body rides on turning air for as long as the simulation holds it up.
func _cradle(who: int) -> void:
	var f := duel.fighters[who]
	var rings: Array[Strand] = [_take(Moves.AIR), _take(Moves.AIR), _take(Moves.AIR)]
	var state := [1.0]
	_run(0.75, func(k: float) -> void:
		state[0] = move_toward(state[0], 0.0 if f.hold_ticks <= 0 else 1.0, 0.12)
		var up := float(state[0]) * (1.0 - smoothstep(0.8, 1.0, k))
		for r in 3:
			for j in N:
				var t := j / (N - 1.0)
				var a := t * 5.2 + _time * (13.0 + r * 2.0) + TAU * r / 3.0
				var wide := 0.50 + 0.16 * r
				rings[r].knots[j] = Vector4(cos(a) * wide, 0.55 + 0.30 * r + 0.10 * sin(a * 2.0), sin(a) * wide, 0.060 * sin(PI * clampf(t, 0.05, 0.95)) * up)
			_bend(rings[r], Transform3D(Basis.IDENTITY, views[who].position)),
		func() -> void:
			for s in rings:
				_give(s))


func _on_clash(e: Dictionary) -> void:
	var at := Vector3((e.pos as Vector2).x, 1.1, (e.pos as Vector2).y)
	match String(e.kind):
		"steam":
			cloud(at, Color(0.96, 0.98, 1.0, 0.75))
			cloud(at + Vector3(0, 0.4, 0), Color(0.96, 0.98, 1.0, 0.55))
		"spray":
			burst(at, Moves.WATER, Vector3.UP)
			burst(at + Vector3(0, 0.3, 0), Moves.WATER, Vector3.UP)
		"kindle":
			burst(at, Moves.FIRE, Vector3.UP)
		"dust":
			cloud(at, Color(0.82, 0.72, 0.58, 0.70))
		"fracture":
			burst(at, Moves.EARTH, Vector3.UP)
			burst(at + Vector3(0, 0.3, 0), Moves.EARTH, Vector3.UP)
			cloud(at, Color(0.72, 0.68, 0.66, 0.55))
		_:
			burst(at, Moves.AIR, Vector3.UP)
	impact(at, Moves.AIR, 1.2, true)


func clear() -> void:
	for i in 2:
		_drop_halo(i)
		(_limb[i].marks as Array).clear()
		_struck[i] = -1
		(_limb[i].strand as Strand).node.visible = false
		for s: Strand in _extra[i]:
			s.node.visible = false
	for uid: int in _shots.keys():
		_end_shot(uid, false)
	for uid: int in _walls.keys():
		(_walls[uid] as Node3D).visible = false
	_walls.clear()
	for l in _live:
		if (l.done as Callable).is_valid():
			(l.done as Callable).call()
	_live.clear()


func _process(delta: float) -> void:
	if duel == null:
		return
	# Hit-stop holds the shapes too, so contact reads as one clear picture.
	var held := duel.freeze > 0
	_time += delta * (0.12 if held else 1.0)
	for i in 2:
		if not held:
			_update_limb(i)
			_update_special(i)
			_strike_ground(i)
		_update_halo(i, delta)
	_update_shots()
	var going: Array[Dictionary] = []
	var batch := _live
	_live = []
	for l in batch:
		l.age += delta
		(l.step as Callable).call(minf(1.0, float(l.age) / float(l.life)))
		if float(l.age) < float(l.life):
			going.append(l)
		elif (l.done as Callable).is_valid():
			(l.done as Callable).call()
	_live.append_array(going)


# ---------------------------------------------------------------- techniques

## Where the technique leaves the body: a fist, a foot, or the far end of a staff.
func _striking_point(i: int) -> Vector3:
	var f := duel.fighters[i]
	if f.move_id in ["sig.oriel", "sig.corin", "air.RH"] and views[i].weapon.ends_with("staff"):
		return views[i].staff_tip()
	var hit := Poses.contact_pose(f.move_id, f.mtick)
	if (hit.fr as Vector3).y > 0.05:
		return views[i].bone_position("foot_r")
	return views[i].bone_position("hand_l" if (hit.hl as Vector3).z > (hit.hr as Vector3).z else "hand_r")


func _update_limb(i: int) -> void:
	var f := duel.fighters[i]
	var trail := _limb[i]
	var marks: Array = trail.marks
	var strand: Strand = trail.strand
	if duel.phase != Duel.Phase.FIGHT:
		marks.clear()
	var live := f.state == Fighter.State.ATTACK and f.move_id != "" and f.element != Moves.EARTH \
		and f.move_id not in ["water.B", "sig.bram", "sig.aldous", "sig.mirelle"]
	if live:
		live = f.mtick > int(f.move.startup) * 0.5 and f.mtick < int(f.move.startup) + Moves.last_beat(f.move) + int(f.move.active) + 5
	if live and (marks.is_empty() or int(marks[0][0]) != duel.sim_tick):
		if strand.element != f.element:
			marks.clear()
			_dress(strand, f.element)
		marks.push_front([duel.sim_tick, _striking_point(i)])
		trail.thick = (0.17 if float(f.move.damage) >= 74.0 else 0.13) * (1.35 if f.power_ticks > 0 else 1.0)
	while not marks.is_empty() and duel.sim_tick - int(marks[-1][0]) > (10 if live else 6):
		marks.pop_back()
	if marks.size() < 2:
		strand.node.visible = false
		return
	for k in N:
		var t := k / (N - 1.0)
		var at := t * (marks.size() - 1)
		var a := mini(int(at), marks.size() - 2)
		var p: Vector3 = (marks[a][1] as Vector3).lerp(marks[a + 1][1], at - a)
		strand.knots[k] = Vector4(p.x, p.y, p.z, lerpf(float(trail.thick), 0.008, t))
	_bend(strand, Transform3D.IDENTITY)


## Techniques with a shape of their own. They follow the move clock, so an interrupted move leaves nothing behind.
func _update_special(i: int) -> void:
	var f := duel.fighters[i]
	var used := 0
	if f.state == Fighter.State.ATTACK and duel.phase == Duel.Phase.FIGHT:
		match f.move_id:
			"water.B", "sig.bram":
				used = _ribbon(i, f)
			"sig.aldous":
				used = _stream(i, f)
			"sig.mirelle":
				used = _bell(i, f)
			_:
				used = _extent(i, f)
	for k in range(used, 3):
		(_extra[i][k] as Strand).node.visible = false


## The element carries a blow from the limb to the edge of its real reach, so what you see is what can hit.
func _extent(i: int, f: Fighter) -> int:
	var m := f.move
	var kind := int(m.kind)
	if f.element == Moves.EARTH or kind not in [Moves.Kind.STRIKE, Moves.Kind.SWEEP]:
		return 0
	var beat := maxi(0, Moves.active_index(m, f.mtick - int(m.startup) + 4))
	for b in int(m.hits):
		if f.mtick >= int(m.startup) + Moves.beat(m, b) - 4:
			beat = b
	var hit := int(m.startup) + Moves.beat(m, beat)
	var grow := clampf((f.mtick - hit + 4.0) / 4.0, 0.0, 1.0)
	var fade := 1.0 - clampf((f.mtick - hit - int(m.active)) / 8.0, 0.0, 1.0)
	if grow <= 0.0 or fade <= 0.0:
		return 0
	var one := Moves.stage(m, beat)
	var big := 1.15 if f.power_ticks > 0 else 1.0
	var reach := float(one.reach) * big
	var y := f.pos.y + clampf((float(one.lo) + float(one.hi)) * 0.5, 0.14, 1.5)
	var ahead := Vector3(f.facing.x, 0, f.facing.y)
	var body := (0.05 + float(one.damage) * 0.0009) * big * (1.25 if f.element == Moves.FIRE else 1.0) * fade
	var strand: Strand = _extra[i][0]
	_dress(strand, f.element)
	if kind == Moves.Kind.SWEEP:
		# The arc is swung from the side the fighter turns from, along its true edge.
		var half := deg_to_rad(float(m.arc)) * 0.5
		var turn := atan2(f.facing.x, f.facing.y)
		for k in N:
			var t := k / (N - 1.0)
			var a := turn + lerpf(-half, half, t * grow)
			var p := f.pos + Vector3(sin(a), 0, cos(a)) * reach * (0.90 + 0.05 * sin(t * 9.0 - _time * 12.0))
			strand.knots[k] = Vector4(p.x, y + 0.10 * sin(t * PI), p.z, body * 1.25 * sin(PI * clampf(t, 0.05, 0.97)))
		_bend(strand, Transform3D.IDENTITY)
		return 1
	var from := _striking_point(i)
	var to := f.pos + ahead * reach
	to.y = y
	var side := Vector3(-ahead.z, 0, ahead.x)
	for k in N:
		var t := k / (N - 1.0)
		var p := from.lerp(to, t * grow)
		var bow := sin(t * PI)
		match f.element:
			Moves.AIR:
				p += side * sin(t * 11.0 - _time * 30.0) * 0.07 * bow + Vector3(0, cos(t * 11.0 - _time * 30.0) * 0.07 * bow, 0)
			Moves.WATER:
				p += Vector3(0, 0.12 * bow, 0) + side * sin(t * 5.0 - _time * 14.0) * 0.06 * bow
			Moves.FIRE:
				p += Vector3(0, 0.07 * t * t, 0) + side * sin(t * 8.0 - _time * 26.0) * 0.04 * t
		var thick := (1.0 - 0.75 * t) if f.element == Moves.FIRE else (0.55 + 0.75 * t) if f.element == Moves.WATER else (0.45 + 0.55 * bow)
		strand.knots[k] = Vector4(p.x, p.y, p.z, body * thick * (1.0 if k < N - 1 else 0.2))
	_bend(strand, Transform3D.IDENTITY)
	return 1


## Undertow stays attached until the pull ends. Haul Line is heavier and hooks over the shoulder.
func _ribbon(i: int, f: Fighter) -> int:
	var opp := duel.fighters[1 - i]
	var heavy := f.move_id == "sig.bram"
	var startup := float(f.move.startup)
	var out := clampf((f.mtick - startup * 0.45) / (startup * 0.55), 0.0, 1.0)
	var fade := 1.0 - clampf((f.mtick - startup - 14.0) / 8.0, 0.0, 1.0)
	if out <= 0.0 or fade <= 0.0:
		return 0
	var line: Strand = _extra[i][0]
	var coil: Strand = _extra[i][1]
	_dress(line, Moves.WATER)
	_dress(coil, Moves.WATER)
	var hand := views[i].bone_position("hand_l")
	var ahead := Vector3(f.facing.x, 0, f.facing.y)
	var tip := hand + ahead * float(f.move.reach) * out * out
	tip.y = 1.15
	if f.contact_hit:
		tip = views[1 - i].bone_position("chest") + Vector3(0, 0.05, 0)
	var side := Vector3(-ahead.z, 0, ahead.x)
	var body := (0.105 if heavy else 0.055) * (1.35 if f.power_ticks > 0 else 1.0)
	for k in N:
		var t := k / (N - 1.0)
		var bow := sin(t * PI)
		var p := hand.lerp(tip, t) + Vector3(0, bow * (0.75 if heavy else 0.20), 0) + side * sin(t * 7.5 - _time * 11.0) * 0.12 * bow
		line.knots[k] = Vector4(p.x, p.y, p.z, (body + body * 0.8 * bow + (0.05 if k > 13 else 0.0)) * fade)
	_bend(line, Transform3D.IDENTITY)
	if not (f.contact_hit and opp.reel_ticks > 0):
		return 1
	for k in N:
		var a := TAU * k / (N - 1.0) * 1.2 + _time * 9.0
		coil.knots[k] = Vector4(cos(a) * 0.32, 0.018 * k - 0.1, sin(a) * 0.32, body * fade)
	_bend(coil, Transform3D(Basis.IDENTITY, tip))
	return 2


## Long Firing: one continuous stream with a brighter core.
func _stream(i: int, f: Fighter) -> int:
	var start := int(f.move.startup) - 3
	var stop := int(f.move.startup) + Moves.last_beat(f.move) + int(f.move.active)
	if f.mtick < start or f.mtick > stop + 8:
		return 0
	var length := (float(f.move.reach) + 0.2) * clampf((f.mtick - start) / 7.0, 0.0, 1.0)
	var fade := 1.0 - clampf((f.mtick - stop) / 8.0, 0.0, 1.0)
	var hand := (views[i].bone_position("hand_l") + views[i].bone_position("hand_r")) * 0.5
	var ahead := Vector3(f.facing.x, 0, f.facing.y)
	var side := Vector3(-ahead.z, 0, ahead.x)
	for s in 2:
		var strand: Strand = _extra[i][s]
		_dress(strand, Moves.FIRE)
		for k in N:
			var t := k / (N - 1.0)
			var p := hand + ahead * (0.1 + t * length) + side * sin(t * 9.0 - _time * 21.0 + s * 2.0) * 0.07 * t + Vector3(0, 0.10 * t * t, 0)
			strand.knots[k] = Vector4(p.x, p.y, p.z, (0.05 + 0.20 * sqrt(t)) * (1.0 if s == 0 else 0.55) * fade * (1.0 if t < 0.95 else 0.4))
		_bend(strand, Transform3D.IDENTITY)
	return 2


## Struck Bell: arcs are drawn inward on the breath, then ring outward across the whole cone.
func _bell(i: int, f: Fighter) -> int:
	var startup := float(f.move.startup)
	var reach := float(f.move.reach)
	var breath := clampf((f.mtick - 6.0) / (startup - 6.0), 0.0, 1.0)
	var ring := clampf((f.mtick - startup) / 15.0, 0.0, 1.0)
	if breath <= 0.0 or ring >= 1.0:
		return 0
	var half := deg_to_rad(float(f.move.arc)) * 0.5
	var turn := Basis(Vector3.UP, atan2(f.facing.x, f.facing.y))
	for s in 3:
		var strand: Strand = _extra[i][s]
		_dress(strand, Moves.AIR)
		var r := lerpf(reach, 0.45, fposmod(breath * 2.2 + s / 3.0, 1.0)) if ring <= 0.0 else clampf(ring * 1.25 - s * 0.12, 0.05, 1.0) * reach
		var thick := 0.035 * breath if ring <= 0.0 else 0.20 * (1.0 - ring) + 0.02
		for k in N:
			var t := k / (N - 1.0) * 2.0 - 1.0
			strand.knots[k] = Vector4(sin(t * half) * r, 1.05 + 0.32 * (s - 1) * (0.4 + r / reach), cos(t * half) * r, thick * sqrt(1.0 - t * t * 0.92))
		_bend(strand, Transform3D(turn, f.pos))
	return 3


## Earth techniques lift the floor whether or not they connect.
func _strike_ground(i: int) -> void:
	var f := duel.fighters[i]
	if f.state != Fighter.State.ATTACK or f.element != Moves.EARTH or f.mtick < int(f.move.startup) - 1:
		return
	var stamp := duel.sim_tick - f.mtick
	if _struck[i] == stamp:
		return
	_struck[i] = stamp
	var yaw := atan2(f.facing.x, f.facing.y)
	var big := 1.3 if f.power_ticks > 0 else 1.0
	var at := func(ahead: float, across: float) -> Vector3:
		return f.pos + Vector3(f.facing.x, 0, f.facing.y) * ahead + Vector3(-f.facing.y, 0, f.facing.x) * across
	match f.move_id:
		"earth.H":
			slab(at.call(1.25, 0.0), yaw, Vector3(0.50, 0.95, 0.30) * big, 0.0, 0.34)
			slab(at.call(1.75, 0.25), yaw + 0.3, Vector3(0.36, 0.62, 0.28) * big, 0.04, 0.30)
		"earth.FH":
			slab(at.call(1.15, 0.0), yaw, Vector3(0.52, 0.74, 0.40) * big, 0.0, 0.42)
		"earth.RL":
			for k in 5:
				slab(at.call(0.75 + k * 0.52, 0.10 * (1 if k % 2 else -1)), yaw, Vector3(0.26, 0.20 + 0.03 * k, 0.22) * big, k * 0.025, 0.22)
		"earth.RH":
			for k in 5:
				var a := lerpf(-1.05, 1.05, k / 4.0)
				slab(at.call(cos(a) * 1.75, sin(a) * 1.75), yaw - a, Vector3(0.36, 0.58, 0.24) * big, k * 0.022, 0.26)
		"earth.FB", "earth.L2":
			cloud(at.call(0.5, 0.0) + Vector3(0, 0.15, 0), Color(0.80, 0.72, 0.62, 0.45))
	if arena and float(f.move.damage) >= 80.0:
		arena.respond(Moves.EARTH, at.call(1.2, 0.0), 0.7)


## Fire Tornado rises from a warning ring. Spillway opens a seam from the heel first.
func _vent(who: int, at: Vector3) -> void:
	var f := duel.fighters[who]
	var spill := f.move_id == "sig.castor"
	var wait := float(int(f.move.startup) - int(f.move.lock)) / 60.0
	var tall := 2.0 if spill else 3.0
	var wide := 0.20 if spill else 0.30
	var ring := _take(Moves.FIRE)
	var columns: Array[Strand] = []
	for i in 3 if spill else 4:
		columns.append(_take(Moves.FIRE))
	var from := f.pos + Vector3(f.facing.x, 0, f.facing.y) * 0.4
	var move := f.move_id
	var life := wait + 0.75
	var stopped := [false]
	_run(life, func(k: float) -> void:
		var t := k * life
		# Interrupting the caster before the eruption cancels it.
		if t < wait and (f.state != Fighter.State.ATTACK or f.move_id != move):
			stopped[0] = true
		if stopped[0]:
			ring.node.visible = false
			return
		if spill:
			for j in N:
				var u := j / (N - 1.0) * clampf(t / (wait * 0.8), 0.0, 1.0)
				var p := from.lerp(at, u)
				ring.knots[j] = Vector4(p.x + sin(j * 2.3) * 0.07, 0.02, p.z + cos(j * 1.7) * 0.07, 0.055 * (1.0 - smoothstep(0.75, 1.0, k)))
			_bend(ring, Transform3D.IDENTITY)
		else:
			for j in N:
				var a := TAU * j / (N - 1.0) - t * 5.0
				ring.knots[j] = Vector4(cos(a) * 0.78, 0.04, sin(a) * 0.78, 0.045 * (1.0 - smoothstep(0.8, 1.0, k)))
			_bend(ring, Transform3D(Basis.IDENTITY, at))
		if t < wait:
			return
		var up := clampf((t - wait) / 0.75, 0.0, 1.0)
		for c in columns.size():
			for j in N:
				var h := j / (N - 1.0)
				var a := h * 6.0 - t * 15.0 + TAU * c / columns.size()
				columns[c].knots[j] = Vector4(cos(a) * (wide + wide * h), h * tall * minf(1.0, up * 5.0), sin(a) * (wide + wide * h), (0.19 if spill else 0.17) * (1.0 - h * 0.7) * (1.0 - smoothstep(0.6, 1.0, up)))
			_bend(columns[c], Transform3D(Basis.IDENTITY, at)),
		func() -> void:
			_give(ring)
			for c in columns:
				_give(c))


# ---------------------------------------------------------------- travelling attacks

func _solid(kind: String) -> MeshInstance3D:
	for c in get_children():
		if c is MeshInstance3D and c.has_meta("kind") and c.get_meta("kind") == kind and not c.visible:
			c.visible = true
			return c
	var m := MeshInstance3D.new()
	m.set_meta("kind", kind)
	match kind:
		"wave":
			m.mesh = _crest
			m.material_override = _water
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_:
			m.mesh = _rock[0 if kind == "stone" else 2]
			m.material_override = _stone
	add_child(m)
	return m


func _update_shots() -> void:
	var seen := {}
	var fighting := duel.phase == Duel.Phase.FIGHT
	if fighting:
		for p in duel.projectiles:
			var uid := int(p.uid)
			seen[uid] = true
			if not _shots.has(uid):
				_shots[uid] = _make_shot(p)
			_shots[uid].last = p
			_move_shot(_shots[uid], p)
	for uid: int in _shots.keys():
		if not seen.has(uid):
			_end_shot(uid)
	seen.clear()
	if fighting:
		for b in duel.barriers:
			var uid := int(b.uid)
			seen[uid] = true
			if not _walls.has(uid):
				var wall := _solid("wall")
				wall.scale = Vector3(float(b.half) * 1.05, 1.25, 0.26)
				wall.rotation = Vector3(-0.22, atan2((b.normal as Vector2).x, (b.normal as Vector2).y), 0)
				wall.position = Vector3((b.pos as Vector2).x, 0.35, (b.pos as Vector2).y)
				burst(wall.position, Moves.EARTH)
				_walls[uid] = wall
	for uid: int in _walls.keys():
		if not seen.has(uid):
			burst((_walls[uid] as Node3D).position + Vector3(0, 0.4, 0), Moves.EARTH)
			(_walls[uid] as Node3D).visible = false
			_walls.erase(uid)


func _make_shot(p: Dictionary) -> Dictionary:
	var m: Dictionary = p.move
	var id := String(p.id)
	var aim: Vector2 = p.aim
	var shot := {"id": id, "slabs": 0, "strands": [], "solid": null, "light": null, "yaw": atan2(aim.x, aim.y)}
	match id:
		"earth.B":
			shot.solid = _solid("stone")
			(shot.solid as Node3D).scale = Vector3.ONE * 0.30
		"water.FB", "water.BX":
			shot.solid = _solid("wave")
			(shot.solid as Node3D).scale = Vector3(float(m.half) + 0.25, float(m.hi) + 0.15, float(m.hi) * 0.9)
			(shot.solid as Node3D).rotation = Vector3(0, shot.yaw, 0)
		"earth.BX", "sig.hesta":
			pass
		_:
			for i in (4 if id == "air.BX" else 3 if id == "air.B" else 1):
				(shot.strands as Array).append(_take(int(m.element)))
	if int(m.element) == Moves.FIRE and not reduced:
		var glow := OmniLight3D.new()
		glow.light_color = Color("ff9a45")
		glow.light_energy = 1.6
		glow.omni_range = 3.2
		add_child(glow)
		shot.light = glow
	return shot


## A spent attack thins out over a few frames instead of blinking away.
func _end_shot(uid: int, soft := true) -> void:
	var shot: Dictionary = _shots[uid]
	_shots.erase(uid)
	if not soft or not shot.has("last"):
		_drop_shot(shot)
		return
	var p: Dictionary = (shot.last as Dictionary).duplicate()
	var push := float(p.move.speed) * 0.035
	_run(0.34 if String(shot.id) in ["water.BX", "water.FB", "air.BX"] else 0.22, func(k: float) -> void:
		p.front = float((shot.last as Dictionary).front) + push * k * (2.0 - k)
		_move_shot(shot, p, 1.0 - k),
		_drop_shot.bind(shot))


func _drop_shot(shot: Dictionary) -> void:
	for s: Strand in shot.strands:
		_give(s)
	if shot.solid:
		(shot.solid as Node3D).visible = false
	if shot.light:
		(shot.light as Node3D).queue_free()


## `left` runs from 1 to 0 while a spent attack fades.
func _move_shot(shot: Dictionary, p: Dictionary, left := 1.0) -> void:
	var at: Vector2 = (p.origin as Vector2) + (p.aim as Vector2) * float(p.front)
	var here := Vector3(at.x, float(p.y), at.y)
	var xf := Transform3D(Basis(Vector3.UP, float(shot.yaw)), here)
	if shot.light:
		(shot.light as Node3D).position = here + Vector3(0, 1.2, 0)
		(shot.light as OmniLight3D).light_energy = 1.6 * left
	var strands: Array = shot.strands
	match String(shot.id):
		"earth.B":
			(shot.solid as Node3D).position = here + Vector3(0, 1.0, 0)
			(shot.solid as Node3D).scale = Vector3.ONE * 0.30 * maxf(0.01, left)
			(shot.solid as Node3D).rotation = Vector3(_time * 9.0, _time * 4.0, 0)
		"water.FB", "water.BX":
			(shot.solid as Node3D).position = here - Vector3(0, (1.0 - left) * float(p.move.hi) * 0.9, 0)
		"earth.BX", "sig.hesta":
			var big := String(shot.id) == "earth.BX"
			var due := int(float(p.front) / 0.62) if left >= 1.0 else 0
			while int(shot.slabs) < due:
				shot.slabs = int(shot.slabs) + 1
				var k := int(shot.slabs)
				var aim: Vector2 = p.aim
				var s: Vector2 = (p.origin as Vector2) + aim * k * 0.62 + Vector2(-aim.y, aim.x) * ((0.30 if big else 0.08) if k % 2 == 0 else (-0.30 if big else -0.08))
				slab(Vector3(s.x, 0, s.y), float(shot.yaw), Vector3(0.44, 0.55 + 0.16 * (k % 3), 0.34) if big else Vector3(0.34, 0.52 + 0.12 * (k % 2), 0.30), 0.0, 0.32)
				if big and k % 3 == 0 and arena:
					arena.respond(Moves.EARTH, Vector3(s.x, 0.2, s.y), 1.2)
		"air.B":
			# Fire drawn along a gust turns one strand to flame.
			if bool(p.kindled) and (strands[0] as Strand).element != Moves.FIRE:
				_dress(strands[0], Moves.FIRE)
				_dress(strands[1], Moves.FIRE)
			for i in 3:
				var s: Strand = strands[i]
				for k in N:
					var t := k / (N - 1.0)
					var a := t * 6.6 + _time * 19.0 + TAU * i / 3.0
					var r := 0.05 + 0.21 * t
					s.knots[k] = Vector4(cos(a) * r, 1.25 + sin(a) * r, -t * 1.45, 0.060 * sin(PI * clampf(t, 0.05, 0.95)) * left)
				_bend(s, xf)
		"air.BX":
			for i in 4:
				var s: Strand = strands[i]
				for k in N:
					var h := k / (N - 1.0)
					var a := h * 7.0 - _time * 12.0 + TAU * i / 4.0
					var r := 0.26 + 0.62 * h
					s.knots[k] = Vector4(cos(a) * r, h * 2.7, sin(a) * r, (0.10 * sin(PI * clampf(h, 0.06, 0.94)) + 0.02) * left)
				_bend(s, xf)
		"fire.B":
			var s: Strand = strands[0]
			for k in N:
				var h := k / (N - 1.0)
				s.knots[k] = Vector4(0.03 * sin(_time * 30.0 + k), 1.2 + 0.10 * h * h, 0.18 - h * 1.15, 0.20 * sqrt(sin(PI * clampf(h * 0.94 + 0.05, 0.0, 1.0))) * (1.0 - h * 0.55) * left)
			_bend(s, xf)


# ---------------------------------------------------------------- the Fourfold State

func _swarm(mesh: Mesh, mat: Material, count: int) -> MultiMeshInstance3D:
	var mm := MultiMeshInstance3D.new()
	mm.multimesh = MultiMesh.new()
	mm.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	mm.multimesh.mesh = mesh
	mm.multimesh.instance_count = count
	mm.material_override = mat
	mm.custom_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 5, 6))
	add_child(mm)
	return mm


## Orrery Form builds four separate layers. Clear Form only gets rising wisps and light.
func _raise_halo(i: int) -> void:
	_drop_halo(i)
	var h := {"grow": 0.0, "at": views[i].position, "lean": Vector2.ZERO, "fill": [1.0, 1.0, 1.0, 1.0], "air": [], "water": [], "fire": [], "wisps": [], "rocks": null, "ice": null, "light": null}
	if not reduced:
		var glow := OmniLight3D.new()
		glow.light_color = Color("dbe8ff")
		glow.light_energy = 1.3
		glow.omni_range = 4.0
		add_child(glow)
		h.light = glow
	if orrery[i]:
		for k in 3:
			(h.air as Array).append(_take(Moves.AIR))
			(h.fire as Array).append(_take(Moves.FIRE))
		(h.water as Array).append(_take(Moves.WATER))
		(h.water as Array).append(_take(Moves.WATER))
		h.rocks = _swarm(_rock[3], _stone, 9)
		h.ice = _swarm(_rock[1], _ice, 7)
	else:
		for k in 5:
			(h.wisps as Array).append(_take(Moves.AIR))
	_halo[i] = h
	for k in 6:
		var a := TAU * k / 6.0
		burst(duel.fighters[i].pos + Vector3(cos(a), 0.2, sin(a)), Moves.AIR if k % 2 == 0 else Moves.WATER)


func _drop_halo(i: int) -> void:
	var h := _halo[i]
	if h.is_empty():
		return
	var at: Vector3 = (h.at as Vector3) + Vector3(0, 0.9, 0)
	for e in 4:
		burst(at, e, Vector3.DOWN if e in [Moves.WATER, Moves.EARTH] else Vector3.UP)
	for key in ["air", "water", "fire", "wisps"]:
		for s: Strand in h[key]:
			_give(s)
	for key in ["rocks", "ice", "light"]:
		if h[key]:
			(h[key] as Node3D).queue_free()
	_halo[i] = {}


func _orbit(a: float, radius: float, tilt: Basis) -> Vector3:
	return tilt * Vector3(cos(a) * radius, 0, sin(a) * radius)


func _layer(s: Strand, at: Transform3D, from: float, span: float, radius: float, tilt: Basis, thick: float, wobble: float, closed := false) -> void:
	for k in N:
		var t := k / (N - 1.0)
		var a := from + span * t
		var p := _orbit(a, radius + sin(a * 3.0 + _time * 4.0) * wobble, tilt)
		s.knots[k] = Vector4(p.x, p.y, p.z, thick * (0.75 + 0.25 * sin(a * 2.0 + _time * 3.0)) if closed else thick * sin(PI * clampf(t, 0.04, 0.96)))
	_bend(s, at)


func _update_halo(i: int, delta: float) -> void:
	var h := _halo[i]
	if h.is_empty():
		return
	var f := duel.fighters[i]
	h.grow = minf(1.0, float(h.grow) + delta * 2.4)
	var target := views[i].position
	var lag := target - (h.at as Vector3)
	h.at = (h.at as Vector3).lerp(target, 1.0 - exp(-16.0 * delta))
	h.lean = (h.lean as Vector2).lerp(Vector2(clampf(lag.z, -0.4, 0.4), -clampf(lag.x, -0.4, 0.4)) * 0.9, 1.0 - exp(-10.0 * delta))
	if h.light:
		(h.light as Node3D).position = (h.at as Vector3) + Vector3(0, 1.4, 0)
	var lean := Basis(Vector3.RIGHT, (h.lean as Vector2).x) * Basis(Vector3.BACK, (h.lean as Vector2).y)
	var pressed := 0.80 if f.state in [Fighter.State.GUARD, Fighter.State.BLOCKSTUN] else 1.0
	h.press = lerpf(float(h.get("press", 1.0)), pressed, 1.0 - exp(-14.0 * delta))
	var s := float(h.grow) * float(h.press)
	# The layer whose element is striking peels toward the blow, thins out, then refills.
	var striking := f.state == Fighter.State.ATTACK and not f.move.is_empty() and f.mtick > int(f.move.startup) * 0.5 and f.mtick < int(f.move.startup) + 14
	var core := (h.at as Vector3) + Vector3(0, 1.02, 0)
	var where: Array[Transform3D] = []
	for e in 4:
		h.fill[e] = move_toward(float(h.fill[e]), 0.12 if striking and f.element == e else 1.0, delta * (7.0 if striking and f.element == e else 1.5))
		var gone := 1.0 - float(h.fill[e])
		where.append(Transform3D(lean.scaled(Vector3.ONE * (1.0 - 0.35 * gone)), core + Vector3(f.facing.x, 0, f.facing.y) * 0.75 * gone))
	var fill: Array = h.fill
	for k in (h.air as Array).size():
		_layer(h.air[k], where[0], _time * 3.4 + TAU * k / 3.0, 1.75, 1.52 * s, Basis(Vector3.RIGHT, 0.20), 0.105 * float(fill[0]), 0.05)
	for k in (h.water as Array).size():
		_layer(h.water[k], where[1], -_time * 1.5 + PI * k, PI * 1.04, 1.20 * s, Basis(Vector3.BACK, -0.52) * Basis(Vector3.RIGHT, 0.12), 0.055 * float(fill[1]), 0.07, true)
	for k in (h.fire as Array).size():
		_layer(h.fire[k], where[3], _time * 2.5 + TAU * k / 3.0, 1.05, 1.36 * s, Basis(Vector3.RIGHT, 1.12) * Basis(Vector3.BACK, 0.3), 0.075 * float(fill[3]), 0.04)
	if h.rocks:
		var tilt := Basis(Vector3.BACK, 0.38) * Basis(Vector3.RIGHT, -0.16)
		var rocks: MultiMesh = (h.rocks as MultiMeshInstance3D).multimesh
		for k in rocks.instance_count:
			var a := _time * (0.85 + 0.06 * (k % 4)) + TAU * k / rocks.instance_count
			var size := (0.11 + 0.05 * (k % 3)) * float(fill[2]) * float(h.grow)
			var turn := Basis.from_euler(Vector3(_time * (0.9 + k * 0.13), _time * 0.7 + k, k * 0.6)).scaled(Vector3.ONE * maxf(size, 0.001))
			rocks.set_instance_transform(k, where[2] * Transform3D(turn, _orbit(a, (1.66 + 0.14 * sin(k * 1.7)) * s, tilt)))
		var ice: MultiMesh = (h.ice as MultiMeshInstance3D).multimesh
		var bank := Basis(Vector3.BACK, -0.52) * Basis(Vector3.RIGHT, 0.12)
		for k in ice.instance_count:
			var a := -_time * 1.5 + TAU * k / ice.instance_count
			var tangent := (bank * Vector3(-sin(a), 0, cos(a))).normalized()
			var side := tangent.cross(Vector3.UP).normalized()
			var size := maxf(0.001, float(fill[1]) * float(h.grow))
			ice.set_instance_transform(k, where[1] * Transform3D(Basis(side * 0.055 * size, side.cross(tangent) * 0.055 * size, tangent * 0.17 * size), _orbit(a, 1.20 * s + sin(a * 3.0 + _time * 4.0) * 0.07, bank)))
	for k in (h.wisps as Array).size():
		var strand: Strand = h.wisps[k]
		var phase := fposmod(_time * 0.8 + k * 0.2, 1.0)
		var a := TAU * k / 5.0 + 0.4
		for j in N:
			var t := j / (N - 1.0)
			strand.knots[j] = Vector4(cos(a + t * 0.5) * 0.46, phase * 1.5 + t * 0.7, sin(a + t * 0.5) * 0.46, 0.030 * sin(PI * clampf(t, 0.05, 0.95)) * sin(PI * phase))
		_bend(strand, Transform3D(lean, h.at))
