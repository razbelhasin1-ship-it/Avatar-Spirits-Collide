extends "res://arena/arena_kit.gd"
## Bellcrest Observatory: a round summit court above the cloud, brass star-wheel and wind bells, warm dawn.

const STONE := Color("cdbfae")
const DARK := Color("8d7f7c")
const BRASS := Color("d2a24a")


func _build() -> void:
	loose = Color("fff0e0")
	rubble = Color("cdbfae")
	atmosphere({"top": Color("4a62a8"), "low": Color("ffc9a0"), "ground": Color("f0b8a0"), "sun_dir": Vector3(-0.80, 0.20, -0.56), "sun_color": Color("fff0c0"), "sun_edge": 0.9966, "halo": 9.0, "clouds": 0.34, "cloud_color": Color("ffd6c4")},
		Color("a9a6d8"), 0.70, Color("f4c4ac"), 0.0075)
	sun(Vector3(-7.4, 4.2, -5.2), Color("ffdcae"), 1.25)
	sun(Vector3(5, 6, 5), Color("a8b8ff"), 0.26, false)
	ground(grown(0.7), 0.0, shader("shader_type spatial;" + NOISE + """
void fragment() {
	vec2 p = world.xz; float r = length(p); float a = atan(p.y, p.x) / 6.28318;
	float ring = floor(r / 1.24); float count = 12.0 * max(1.0, ring); float cell = floor(a * count + 0.5 * mod(ring, 2.0));
	vec3 col = mix(vec3(0.52, 0.45, 0.42), vec3(0.74, 0.66, 0.58), hash(vec2(ring, cell)) * 0.6 + noise(p * 4.0) * 0.4);
	float seam = min(abs(fract(r / 1.24) - 0.5) * -1.24 + 0.62, (0.5 - abs(fract(a * count + 0.5 * mod(ring, 2.0)) - 0.5)) * r * 6.28 / count);
	col = mix(vec3(0.26, 0.22, 0.24), col, smoothstep(0.010, 0.030, seam));
	vec3 brass = vec3(0.70, 0.46, 0.14);
	float star = abs(fract(a * 6.0) - 0.5) * 2.0; float point = mix(3.9, 1.15, star);
	col = mix(col, vec3(0.16, 0.22, 0.42), smoothstep(point + 0.02, point - 0.02, r) * 0.85);
	col = mix(col, brass, smoothstep(0.05, 0.02, abs(r - point)) + smoothstep(0.05, 0.02, abs(r - 4.55)) + smoothstep(0.04, 0.015, abs(r - 4.75)));
	for (int i = 0; i < 12; i++) { float t = float(i) / 12.0 * 6.28318; col = mix(col, brass, smoothstep(0.14, 0.11, length(p - vec2(cos(t), sin(t)) * 5.2))); }
	ALBEDO = col; ROUGHNESS = 0.85; SPECULAR = 0.2;
}"""))
	slab(grown(0.7), -1.4, -0.002, DARK)
	slab(grown(1.7), -3.4, -0.45, STONE, STONE)
	slab(grown(3.2), -7.0, -1.7, DARK, DARK)
	var cloud := ground(disc(110.0), -4.6, shader("shader_type spatial; render_mode unshaded, shadows_disabled;" + NOISE + """
void fragment() {
	vec2 p = world.xz; float n = noise(p * 0.10 + TIME * 0.012) * 0.55 + noise(p * 0.27 - TIME * 0.018) * 0.30 + noise(p * 0.8 + TIME * 0.02) * 0.15;
	vec3 col = mix(vec3(0.62, 0.50, 0.66), vec3(1.0, 0.86, 0.76), smoothstep(0.30, 0.72, n));
	ALBEDO = mix(col, vec3(0.96, 0.62, 0.48), smoothstep(20.0, 95.0, length(p)));
}"""))
	cloud.sorting_offset = -10.0
	var n := 0
	for spot: Array in edge(12, 1.05):
		if n % 2 == 0:
			_bell(spot[0], spot[1])
		else:
			_pillar(spot[0], spot[1], n)
		n += 1
	for i in 24:
		var a := TAU * i / 24.0
		place(Vector3(cos(a), 0, sin(a)) * 6.95, -a)
		box(Vector3(0.34, 0.42, 1.55), Vector3(0, 0.12, 0), STONE)
	place(Vector3.ZERO)
	_star_wheel(Vector3(-3.0, -0.4, -13.5))
	for s: Array in [[0.5, 26.0, 9.0], [1.35, 38.0, 15.0], [2.2, 30.0, 11.0], [3.3, 42.0, 18.0], [4.4, 34.0, 13.0], [5.3, 28.0, 8.0], [5.9, 46.0, 20.0]]:
		_peak(Vector3(cos(s[0]) * s[1], -7.0, sin(s[0]) * s[1]), s[2])
	skyline(84.0, -6.0, 6.0, 20.0, Color("c79aa6"), 40)
	drift(Color(1.0, 0.94, 0.88, 0.35), 26, Vector3(12, 1.0, 12), Vector3(0, 0.4, 0), Vector3(1, 0.1, 0.4), 1.1, 0.7, 6.0)


func _pillar(at: Vector3, yaw: float, n: int) -> void:
	place(at, yaw)
	var h: float = [2.6, 1.2, 3.4, 0.8, 2.9, 1.7][(n / 2) % 6]
	box(Vector3(0.86, 0.34, 0.86), Vector3(0, 0.10, 0), DARK)
	lathe([Vector2(0.32, 0.26), Vector2(0.28, 0.40), Vector2(0.26, h)], Vector3.ZERO, STONE, 10)
	if h > 2.0:
		lathe([Vector2(0.26, h), Vector2(0.40, h + 0.16), Vector2(0.40, h + 0.28), Vector2(0.0, h + 0.28)], Vector3.ZERO, BRASS, 10)
		lathe([Vector2(0.0, h + 0.28), Vector2(0.17, h + 0.40), Vector2(0.17, h + 0.56), Vector2(0.0, h + 0.68)], Vector3.ZERO, Color("ffd890"), 8, true)
	else:
		lump(Vector3(0.04, h, 0), Vector3(0.25, 0.12, 0.25), STONE)
	place(Vector3.ZERO)


func _bell(at: Vector3, yaw: float) -> void:
	place(at, yaw)
	for x: float in [-0.55, 0.55]:
		beam(Vector3(x * 1.15, -0.1, 0), Vector3(x, 2.75, 0), 0.075, Color("6a4038"), 6)
	beam(Vector3(-0.85, 2.72, 0), Vector3(0.85, 2.72, 0), 0.08, Color("6a4038"), 6)
	roof(Vector3(2.0, 0.34, 0.8), Vector3(0, 2.80, 0), Color("4a5c8c"), Color("3a4a74"))
	place(Vector3.ZERO)
	open()
	beam(Vector3.ZERO, Vector3(0, -0.20, 0), 0.02, DARK)
	lathe([Vector2(0.05, -0.18), Vector2(0.17, -0.24), Vector2(0.21, -0.48), Vector2(0.29, -0.68), Vector2(0.26, -0.70)], Vector3.ZERO, [BRASS, BRASS, Color("b98634"), Color("e6bd68")], 12)
	beam(Vector3(0, -0.5, 0), Vector3(0, -0.98, 0), 0.012, DARK)
	quad(Vector3(-0.09, -0.98, 0), Vector3(0.09, -0.98, 0), Vector3(0.09, -1.42, 0), Vector3(-0.09, -1.42, 0), Color(Color("e0694e"), 0.86), Vector3(0, -1.2, -3))
	var bell := close(self, at + Vector3(0, 2.66, 0))
	bell.rotation.y = yaw
	swing(bell, 0, 0.09, 1.1)


## Nested brass rings that turn slowly behind the court.
func _star_wheel(at: Vector3) -> void:
	place(at)
	lathe([Vector2(3.0, -4.0), Vector2(2.6, 0.2), Vector2(1.5, 0.6), Vector2(1.2, 1.6)], Vector3.ZERO, [DARK, STONE, STONE], 12)
	for x: float in [-1.0, 1.0]:
		beam(Vector3(x, 0.8, 0), Vector3(x * 4.7, 5.6, 0), 0.20, DARK, 6, 0.14)
	place(Vector3.ZERO)
	var parent: Node3D = self
	for k in 3:
		open()
		var r := 4.3 - k * 0.95
		hoop(r, 0.13 - k * 0.02, BRASS, Vector3.ZERO, Vector3.ZERO, 40)
		if k == 0:
			for i in 24:
				var d := Vector3(cos(TAU * i / 24), sin(TAU * i / 24), 0)
				beam(d * (r - 0.05), d * (r + (0.42 if i % 6 == 0 else 0.22)), 0.045, Color("e6bd68"))
		elif k == 2:
			for i in 3:
				var d := Vector3(cos(PI * i / 3), sin(PI * i / 3), 0) * r
				beam(-d, d, 0.05, BRASS)
			lathe([Vector2(0.0, -0.55), Vector2(0.42, -0.32), Vector2(0.55, 0.0), Vector2(0.42, 0.32), Vector2(0.0, 0.55)], Vector3.ZERO, Color("ffe2a0"), 12, true)
		var ring := close(parent, at + Vector3(0, 5.6, 0) if k == 0 else Vector3.ZERO)
		ring.rotation = [Vector3(0.1, 0.25, 0), Vector3(1.0, 0.3, 0), Vector3(0.4, 1.0, 0)][k]
		turning(ring, [Vector3.BACK, Vector3.UP, Vector3.RIGHT][k], [0.05, 0.11, -0.16][k])
		parent = ring


func _peak(at: Vector3, h: float) -> void:
	place(at, rng.randf() * TAU)
	lathe([Vector2(h * 0.85, 0), Vector2(h * 0.55, h * 0.42), Vector2(h * 0.30, h * 0.72), Vector2(0, h)], Vector3.ZERO, [Color("8d6f86"), Color("a7849a"), Color("ffe6da")], 7)
	place(Vector3.ZERO)
