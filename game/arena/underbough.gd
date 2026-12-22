extends "res://arena/arena_kit.gd"
## The Underbough: a plank platform slung beneath a colossal petrified root, hanging gardens, mist below.

const BARK := Color("6f6a70")
const WOOD := Color("7b5a42")
const ROPE := Color("cbb083")
const MOSS := Color("5f8f58")


func _build() -> void:
	loose = Color("a9cf72")
	rubble = Color("8d6a4c")
	atmosphere({"top": Color("2f6f74"), "low": Color("a9dcc0"), "ground": Color("8cc4b0"), "sun_dir": Vector3(0.35, 0.86, 0.36), "sun_color": Color("f6ffd8"), "sun_edge": 0.9990, "halo": 4.0, "clouds": 0.0},
		Color("8fc0b8"), 0.66, Color("8cc4b0"), 0.013)
	sun(Vector3(3.5, 8.6, 3.6), Color("f2ffd2"), 1.12)
	sun(Vector3(-5, 3, -6), Color("8fd0ff"), 0.26, false)
	ground(grown(0.55), 0.0, shader("shader_type spatial;" + NOISE + """
void fragment() {
	vec2 p = world.xz; float row = floor(p.y / 0.42); float cut = floor((p.x + hash(vec2(row, 4.0)) * 5.0) / 3.1);
	float v = hash(vec2(row, cut)); float grain = noise(vec2(p.x * 1.6 + v * 30.0, p.y * 22.0));
	vec3 col = mix(vec3(0.34, 0.21, 0.13), vec3(0.58, 0.40, 0.25), v * 0.55 + grain * 0.45);
	float gap = min(abs(fract(p.y / 0.42) - 0.5), 1.0);
	float ends = abs(fract((p.x + hash(vec2(row, 4.0)) * 5.0) / 3.1) - 0.5);
	col = mix(col, vec3(0.10, 0.09, 0.08), max(smoothstep(0.455, 0.485, gap), smoothstep(0.494, 0.498, ends)));
	float moss = smoothstep(0.55, 0.75, noise(p * 0.8 + 11.0)) * smoothstep(3.0, 6.0, length(p));
	col = mix(col, vec3(0.25, 0.42, 0.20), moss * 0.8);
	float ring = smoothstep(0.06, 0.03, abs(length(p) - 2.4)) + smoothstep(0.06, 0.03, abs(length(p) - 2.7));
	ALBEDO = mix(col, vec3(0.80, 0.72, 0.52), clamp(ring, 0.0, 1.0) * 0.55); ROUGHNESS = 0.95; SPECULAR = 0.1;
}"""))
	slab(grown(0.55), -0.42, -0.002, Color("5b4232"))
	for x in range(-5, 6, 2):
		box(Vector3(0.34, 0.36, 11.0), Vector3(x, -0.6, 0), Color("4d382c"))
	_mist()
	_root([Vector3(-26, -9, -15), Vector3(-17, 3.0, -12.5), Vector3(-7, 9.6, -9.0), Vector3(3, 11.6, -5.5), Vector3(13, 9.4, -3.0), Vector3(22, 2.5, 1.0), Vector3(30, -8, 5)], [3.4, 2.9, 2.5, 2.3, 2.4, 2.8, 3.4])
	_root([Vector3(-22, -10, 14), Vector3(-15, 0.5, 13), Vector3(-6, 7.2, 13.5), Vector3(5, 8.4, 14.5), Vector3(16, 3.0, 15), Vector3(25, -8, 15)], [2.2, 1.9, 1.5, 1.5, 1.8, 2.2])
	_root([Vector3(3, 11, -5.5), Vector3(5, 7.0, -9), Vector3(8.0, 2.0, -11.5), Vector3(9.5, -8, -14)], [1.1, 0.8, 0.7, 0.9])
	_root([Vector3(-7, 9.6, -9), Vector3(-9.5, 5, -10.5), Vector3(-10.5, -1, -11.5), Vector3(-11.0, -9, -12)], [1.0, 0.7, 0.6, 0.8])
	var n := 0
	var spots := edge(20, 0.42)
	for spot: Array in spots:
		place(spot[0], spot[1])
		beam(Vector3(0, -0.4, 0), Vector3(0, 0.98, 0), 0.07, WOOD, 6)
		lathe([Vector2(0.10, 0.96), Vector2(0.10, 1.06), Vector2(0.0, 1.12)], Vector3.ZERO, ROPE, 6)
		place(Vector3.ZERO)
		if n % 5 == 0:
			var from: Vector3 = spot[0]
			beam(from + Vector3(0, 0.9, 0), Vector3(from.x * 0.75, 10.2, from.z * 0.45 - 4.6), 0.05, ROPE, 5)
		n += 1
	for i in spots.size():
		var a: Vector3 = spots[i][0]
		var b: Vector3 = spots[(i + 1) % spots.size()][0]
		for y: float in [0.45, 0.86]:
			tube([a + Vector3(0, y, 0), a.lerp(b, 0.5) + Vector3(0, y - 0.10, 0), b + Vector3(0, y, 0)], [0.026, 0.026, 0.026], ROPE, 4)
	for s: Array in [[-7.6, 5.2, -5.0, 3.4], [7.6, 4.8, -5.4, 3.9], [-8.2, 5.4, 4.6, 3.0], [8.4, 5.0, 4.0, 3.2], [0.8, 6.2, -9.2, 4.2], [-2.6, 6.4, 9.2, 3.4], [4.6, 6.2, 9.0, 3.0]]:
		_garden(Vector3(s[0], s[1], s[2]), s[3])
	_shafts()
	for k in 12:
		var a := TAU * k / 12.0
		_root([Vector3(cos(a) * 38, -14, sin(a) * 38), Vector3(cos(a + 0.05) * 36, 4, sin(a + 0.05) * 36), Vector3(cos(a + 0.16) * 33, 20, sin(a + 0.16) * 33)], [2.6, 1.7, 1.1])
	drift(Color("bfe06a"), 34, Vector3(9, 0.5, 9), Vector3(0, 7.5, 0), Vector3(0.35, -1, 0.1), 0.7, 0.10, 9.0, Vector3.ZERO, 0.0, true)
	drift(Color(1.0, 1.0, 0.72, 0.9), 26, Vector3(9, 2.0, 9), Vector3(0, 2.2, 0), Vector3(0.2, 0.4, 0.1), 0.18, 0.05, 6.0, Vector3.ZERO, 0.6)


func _root(points: Array, radii: Array) -> void:
	var smooth: Array = []
	var thick: Array = []
	for i in points.size() - 1:
		var p0: Vector3 = points[maxi(0, i - 1)]
		var p3: Vector3 = points[mini(points.size() - 1, i + 2)]
		for k in 4:
			var t := k / 4.0
			smooth.append((points[i] as Vector3).cubic_interpolate(points[i + 1], p0, p3, t))
			thick.append(lerpf(radii[i], radii[i + 1], t) * (1.0 + 0.07 * sin(smooth.size() * 2.1)))
	smooth.append(points[-1])
	thick.append(radii[-1])
	tube(smooth, thick, BARK, 11)
	for i in range(1, smooth.size() - 1):
		var p: Vector3 = smooth[i]
		if p.y > 2.0 and float(thick[i]) > 1.0:
			lump(p + Vector3(rng.randf_range(-0.4, 0.4), float(thick[i]) * 0.86, rng.randf_range(-0.4, 0.4)), Vector3(1.5, 0.34, 1.1) * float(thick[i]) * 0.62, MOSS)
			if i % 2 == 0:
				blades(p - Vector3(0, float(thick[i]) * 0.9, 0), 9, 0.8, 1.7, MOSS, true)


## Planter hung on ropes, with trailing leaves.
func _garden(at: Vector3, drop: float) -> void:
	open()
	for x: float in [-0.55, 0.55]:
		beam(Vector3(x * 0.4, 1.5, 0), Vector3(x, -drop, 0), 0.022, ROPE)
	lathe([Vector2(0.42, -drop - 0.42), Vector2(0.72, -drop - 0.10), Vector2(0.78, -drop + 0.06)], Vector3.ZERO, WOOD, 9)
	lump(Vector3(0, -drop + 0.16, 0), Vector3(0.80, 0.42, 0.80), MOSS)
	for k in 6:
		var a := rng.randf() * TAU
		lump(Vector3(cos(a) * 0.5, -drop + 0.42, sin(a) * 0.5), Vector3.ONE * 0.13, [Color("f0a6b4"), Color("fff0b0"), Color("c9a6f0")][k % 3])
	blades(Vector3(0, -drop + 0.05, 0), 26, 0.72, 0.95, Color("7fb060"), true)
	swing(close(self, at), 2, 0.045, 0.8)


func _mist() -> void:
	for s: Array in [[-3.2, 0.50, 0.020], [-6.5, 0.72, -0.014]]:
		var m := ground(disc(70.0), s[0], shader("shader_type spatial; render_mode unshaded, shadows_disabled;" + NOISE + """
uniform float thick; uniform float speed;
void fragment() {
	vec2 p = world.xz; float n = noise(p * 0.13 + TIME * speed) * 0.6 + noise(p * 0.37 - TIME * speed * 1.7) * 0.4;
	ALBEDO = vec3(0.60, 0.83, 0.74); ALPHA = clamp(n * 1.5 - 0.15, 0.0, 1.0) * thick;
}""", {"thick": s[1], "speed": s[2]}))
		m.sorting_offset = -5.0


func _shafts() -> void:
	var mat := shader("""shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never;
void fragment() { ALBEDO = vec3(0.85, 1.0, 0.70) * (0.75 + 0.25 * sin(TIME * 0.4 + NODE_POSITION_WORLD.x)); ALPHA = sin(UV.x * 3.14159) * (1.0 - UV.y) * UV.y * 0.36; }""")
	for s: Array in [[-7.5, -7.5, 2.4], [4.5, -9.5, 3.0], [9.5, 3.5, 2.0], [-9.0, 6.0, 2.2]]:
		var q := MeshInstance3D.new()
		var plane := QuadMesh.new()
		plane.size = Vector2(s[2], 15.0)
		q.mesh = plane
		q.material_override = mat
		q.position = Vector3(s[0], 3.0, s[1])
		q.rotation = Vector3(0, atan2(-float(s[0]), -float(s[1])), 0.24)
		add_child(q)
