extends Node3D
## Lanternfrost Rink: a moonlit harbour court of cut ice, ringed by paper-glass lanterns and frozen cranes.

const RADIUS := 6.5

const SKY := """shader_type sky;
uniform vec3 moon_dir = vec3(-0.45, 0.42, -0.79);
float hash(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
void sky() {
	float h = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 col = mix(vec3(0.20, 0.24, 0.36), vec3(0.030, 0.040, 0.105), pow(h, 0.5));
	col = mix(vec3(0.045, 0.060, 0.105), col, smoothstep(-0.06, 0.02, EYEDIR.y));
	float d = dot(EYEDIR, normalize(moon_dir));
	col += vec3(0.24, 0.26, 0.36) * pow(max(d, 0.0), 26.0);
	col = mix(col, vec3(0.98, 0.94, 0.82), smoothstep(0.9968, 0.9973, d));
	vec3 cell = floor(EYEDIR * 95.0);
	col += vec3(0.8, 0.85, 1.0) * step(0.9972, hash(cell)) * smoothstep(0.08, 0.4, EYEDIR.y) * 0.7;
	COLOR = col;
}"""

const ICE := """shader_type spatial;
varying vec3 world;
float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = world.xz;
	float r = length(p);
	float frost = noise(p * 1.3) * 0.6 + noise(p * 5.0) * 0.4;
	vec3 col = mix(vec3(0.27, 0.40, 0.50), vec3(0.62, 0.74, 0.80), smoothstep(0.35, 0.75, frost));
	float a = atan(p.y, p.x) * 6.0 / 6.2831853 * 2.0;
	float seam = min(abs(fract(a) - 0.5) * r * 0.52, abs(fract(r / 2.17) - 0.5) * 2.17);
	col = mix(vec3(0.13, 0.22, 0.31), col, smoothstep(0.012, 0.035, seam));
	float scratch = smoothstep(0.86, 0.90, noise(vec2(p.x * 1.2 + p.y * 9.0, p.y * 1.4 - p.x * 7.0)));
	ALBEDO = col + scratch * 0.12;
	ROUGHNESS = mix(0.18, 0.75, frost);
	SPECULAR = 0.55;
}"""

const BLOCK := """shader_type spatial;
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	ALBEDO = mix(vec3(0.30, 0.47, 0.60), vec3(0.72, 0.86, 0.92), UV.y * 0.5 + rim * 0.5);
	EMISSION = vec3(0.10, 0.20, 0.28) * rim;
	ROUGHNESS = 0.35;
}"""

const SEA := """shader_type spatial;
varying vec3 world;
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float w = sin(world.x * 1.7 + TIME * 0.6) * sin(world.z * 2.3 - TIME * 0.45);
	float glint = smoothstep(0.86, 0.98, w) * smoothstep(34.0, 6.0, abs(world.x + world.z * -0.57 + 2.0));
	ALBEDO = vec3(0.035, 0.065, 0.10) + vec3(0.55, 0.55, 0.50) * glint * 0.7;
	ROUGHNESS = 0.4;
}"""

var _posts: Array[Node3D] = []
var _lamps: Array[Node3D] = []
var _time := 0.0


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	_lighting()
	_disc(RADIUS + 0.9, 0.0, _shader(ICE))
	_disc(90.0, -0.55, _shader(SEA))
	var ice := _shader(BLOCK)
	for i in 34:
		var a := TAU * i / 34.0
		var h := rng.randf_range(0.34, 0.62)
		_box(self, Vector3(1.20, h + 0.6, 0.55), Vector3(cos(a), 0, sin(a)) * (RADIUS + 1.0) + Vector3(0, h * 0.5 - 0.3, 0), -a + PI / 2 + rng.randf_range(-0.05, 0.05), ice)
	for i in 9:
		_lantern(TAU * (i + 0.5) / 9.0, i % 3 == 0)
	for spot in [[0.35, 19.0, 1.0], [2.25, 22.0, 1.25], [4.05, 18.0, 0.9], [5.25, 24.0, 1.35]]:
		_crane(spot[0], spot[1], spot[2])
	for i in 30:
		_warehouse(TAU * i / 30.0 + rng.randf_range(-0.05, 0.05), rng.randf_range(30.0, 38.0), rng)
	_snow()


func _process(delta: float) -> void:
	_time += delta
	for i in _lamps.size():
		_lamps[i].rotation.z = sin(_time * 1.3 + i * 1.9) * 0.07
	var cam := get_viewport().get_camera_3d()
	if cam:
		for p in _posts:
			p.visible = p.global_position.distance_to(Vector3(cam.global_position.x, 0, cam.global_position.z)) > 2.6


## A gust reached the wall: swing the nearest lanterns.
func shove(at: Vector3) -> void:
	for lamp in _lamps:
		var d := lamp.global_position.distance_to(at)
		if d < 4.0:
			var t := create_tween()
			t.tween_property(lamp, "rotation:x", 0.7 * (1.0 - d / 4.0), 0.12)
			t.tween_property(lamp, "rotation:x", 0.0, 1.4).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _shader(code: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = code
	return m


func _flat(color: Color, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = glow
	return m


func _lighting() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = _shader(SKY)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("7f90c4")
	env.ambient_light_energy = 0.55
	env.fog_enabled = true
	env.fog_light_color = Color("33405f")
	env.fog_density = 0.012
	env.fog_sky_affect = 0.0
	we.environment = env
	add_child(we)
	var moon := DirectionalLight3D.new()
	moon.look_at_from_position(Vector3(-4.5, 6.4, -5.0), Vector3.ZERO)
	moon.light_color = Color("c3d2ff")
	moon.light_energy = 0.95
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 22.0
	add_child(moon)
	var fill := DirectionalLight3D.new()
	fill.look_at_from_position(Vector3(5, 4, 7), Vector3.ZERO)
	fill.light_color = Color("ffcf9e")
	fill.light_energy = 0.20
	add_child(fill)


func _disc(radius: float, y: float, mat: Material) -> void:
	var m := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = 0.5
	c.radial_segments = 64
	c.material = mat
	m.mesh = c
	m.position.y = y - 0.25
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)


func _box(parent: Node3D, extent: Vector3, at: Vector3, yaw: float, mat: Material, tilt := 0.0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = extent
	b.material = mat
	m.mesh = b
	m.position = at
	m.rotation = Vector3(0, yaw, tilt)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	return m


func _lantern(a: float, lit: bool) -> void:
	var post := Node3D.new()
	post.position = Vector3(cos(a), 0, sin(a)) * (RADIUS + 1.75)
	post.rotation.y = -a
	add_child(post)
	_posts.append(post)
	var wood := _flat(Color("33262b"))
	_box(post, Vector3(0.14, 3.5, 0.14), Vector3(0, 1.45, 0), 0.0, wood)
	_box(post, Vector3(1.10, 0.10, 0.10), Vector3(-0.42, 3.10, 0), 0.0, wood)
	_box(post, Vector3(0.62, 0.08, 0.08), Vector3(-0.22, 2.86, 0), 0.0, wood, -0.7)
	var lamp := Node3D.new()
	lamp.position = Vector3(-0.86, 3.04, 0)
	post.add_child(lamp)
	_lamps.append(lamp)
	var glass := MeshInstance3D.new()
	var shape := CylinderMesh.new()
	shape.top_radius = 0.24
	shape.bottom_radius = 0.15
	shape.height = 0.52
	shape.radial_segments = 6
	shape.material = _flat(Color("ffb765"), 1.7)
	glass.mesh = shape
	glass.position.y = -0.42
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lamp.add_child(glass)
	_box(lamp, Vector3(0.50, 0.05, 0.50), Vector3(0, -0.14, 0), 0.5, wood)
	_box(lamp, Vector3(0.30, 0.04, 0.30), Vector3(0, -0.70, 0), 0.5, wood)
	if lit:
		var glow := OmniLight3D.new()
		glow.position.y = -0.45
		glow.light_color = Color("ffb066")
		glow.light_energy = 1.5
		glow.omni_range = 6.5
		lamp.add_child(glow)


func _crane(a: float, r: float, k: float) -> void:
	var c := Node3D.new()
	c.position = Vector3(cos(a) * r, -0.4, sin(a) * r)
	c.rotation.y = -a + 0.6
	c.scale = Vector3.ONE * k
	add_child(c)
	var iron := _flat(Color("1d2436"))
	var ice := _flat(Color("9cc3d6"), 0.12)
	for x in [-1.1, 1.1]:
		_box(c, Vector3(0.22, 9.0, 0.22), Vector3(x, 4.5, 0), 0.0, iron, -0.05 * signf(x))
	for i in 6:
		_box(c, Vector3(2.5, 0.12, 0.12), Vector3(0, 1.0 + i * 1.45, 0), 0.0, iron, 0.52 if i % 2 == 0 else -0.52)
	_box(c, Vector3(11.0, 0.42, 0.42), Vector3(2.6, 9.3, 0), 0.0, iron, 0.20)
	_box(c, Vector3(1.6, 1.3, 1.4), Vector3(-1.7, 8.7, 0), 0.0, iron)
	for i in 9:
		var len := 0.6 + 0.5 * absf(sin(i * 2.3))
		_box(c, Vector3(0.12, len, 0.12), Vector3(-1.5 + i * 1.05, 8.4 + i * 0.21 - len * 0.5, 0), 0.4, ice)


func _warehouse(a: float, r: float, rng: RandomNumberGenerator) -> void:
	var h := Node3D.new()
	h.position = Vector3(cos(a) * r, -0.5, sin(a) * r)
	h.rotation.y = -a + PI / 2
	add_child(h)
	var tall := rng.randf_range(3.0, 6.5)
	var wide := rng.randf_range(4.5, 7.0)
	_box(h, Vector3(wide, tall, 4.0), Vector3(0, tall * 0.5, 0), 0.0, _flat(Color("20283d").lightened(rng.randf() * 0.06)))
	var roof := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(wide + 0.6, rng.randf_range(1.6, 2.8), 4.4)
	prism.material = _flat(Color("71859f"))
	roof.mesh = prism
	roof.position.y = tall + prism.size.y * 0.5
	roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	h.add_child(roof)
	var pane := _flat(Color("ffc27a"), 1.2)
	for i in rng.randi_range(1, 4):
		_box(h, Vector3(0.45, 0.65, 0.1), Vector3(rng.randf_range(-wide, wide) * 0.4, rng.randf_range(0.3, 0.8) * tall, 2.02 if rng.randf() < 0.5 else -2.02), 0.0, pane)


func _snow() -> void:
	var p := CPUParticles3D.new()
	p.amount = 130
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(11, 0.5, 11)
	p.position.y = 7.0
	p.direction = Vector3(0.3, -1, 0.1)
	p.spread = 12.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 1.5
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.3
	var q := QuadMesh.new()
	q.size = Vector2(0.035, 0.035)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = Color(0.92, 0.96, 1.0)
	q.material = mat
	p.mesh = q
	add_child(p)
