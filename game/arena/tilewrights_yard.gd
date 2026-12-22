extends "res://arena/arena_kit.gd"
## Tilewright's Yard: a rectangular ceramic workshop court with beehive kilns and a glaze pool, late afternoon.

const CLAY := Color("c4714a")
const PLASTER := Color("ecd9b8")
const WOOD := Color("5a3b2c")
const GLAZE := Color("2c8f8a")


func _build() -> void:
	loose = Color("f3d9b0")
	rubble = Color("c4714a")
	atmosphere({"top": Color("4f8fc4"), "low": Color("ffe0a8"), "ground": Color("b98a60"), "sun_dir": Vector3(-0.72, 0.42, 0.55), "sun_color": Color("fff2cc"), "sun_edge": 0.9975, "halo": 14.0, "clouds": 0.42, "cloud_color": Color("fff0dc")},
		Color("b9b4d6"), 0.66, Color("f0cfa0"), 0.006)
	sun(Vector3(-6.4, 6.6, 4.8), Color("ffe2b0"), 1.28)
	sun(Vector3(6, 5, -5), Color("9fbcf0"), 0.24, false)
	ground(grown(0.7), 0.0, shader("shader_type spatial;" + NOISE + """
void fragment() {
	vec2 p = world.xz; vec2 q = p / 0.92; vec2 c = floor(q); vec2 f = fract(q) - 0.5;
	float m = mod(c.x + c.y, 2.0); float v = hash(c);
	vec3 clay = mix(vec3(0.58, 0.25, 0.14), vec3(0.74, 0.38, 0.22), v);
	vec3 teal = mix(vec3(0.05, 0.30, 0.32), vec3(0.12, 0.44, 0.42), v);
	float dia = abs(f.x) + abs(f.y);
	vec3 col = m > 0.5 ? clay : mix(vec3(0.84, 0.70, 0.48), clay, step(0.36, dia));
	float border = max(abs(p.x) / 6.9, abs(p.y) / 5.5);
	if (border > 0.80 && border < 0.90) col = mix(teal, vec3(0.90, 0.78, 0.52), smoothstep(0.18, 0.14, dia));
	vec2 e = abs(f); float gap = max(e.x, e.y);
	col = mix(col, vec3(0.24, 0.13, 0.10), smoothstep(0.465, 0.485, gap));
	ALBEDO = col * (0.88 + 0.20 * noise(p * 2.0)); ROUGHNESS = mix(0.45, 0.9, m); SPECULAR = 0.3;
}"""))
	ground(disc(60.0), -0.04, shader("shader_type spatial;" + NOISE + "void fragment() { vec2 p = world.xz; ALBEDO = mix(vec3(0.42, 0.26, 0.16), vec3(0.62, 0.44, 0.28), noise(p * 0.7) * 0.6 + noise(p * 4.0) * 0.4); ROUGHNESS = 1.0; }"))
	var n := 0
	for spot: Array in edge(26, 0.62):
		place(spot[0], spot[1])
		box(Vector3(1.02, 0.52, 0.42), Vector3(0, 0.26, 0), PLASTER, Vector3.ZERO, false, CLAY)
		if n % 3 == 1:
			var tone: Color = [GLAZE, CLAY, Color("e3b04a"), Color("3f5a8c")][(n / 3) % 4]
			lathe([Vector2(0.12, 0.52), Vector2(0.24, 0.66), Vector2(0.27, 0.86), Vector2(0.13, 1.04), Vector2(0.17, 1.12)], Vector3.ZERO, tone, 10)
		n += 1
	for s: Array in [[Vector3(-9.6, 0, -8.4), 1.0], [Vector3(-5.2, 0, -9.8), 1.25], [Vector3(-0.4, 0, -9.4), 1.05], [Vector3(10.6, 0, 6.8), 1.2]]:
		_kiln(s[0], s[1])
	var spec := {"wall": PLASTER, "beam": WOOD, "roof": Color("b5542f"), "gable": Color("d9bf96"), "pane": Color("ffd890"), "lit": 0.3}
	for s: Array in [[Vector3(6.6, 0, -11.5), 0.0, Vector3(8.5, 3.4, 4.2)], [Vector3(-13.5, 0, 0.5), PI / 2, Vector3(9.0, 3.8, 4.4)], [Vector3(-5.0, 0, 12.0), PI, Vector3(8.0, 3.2, 4.0)], [Vector3(6.0, 0, 12.6), PI, Vector3(7.0, 4.4, 4.2)], [Vector3(14.6, 0, -2.4), -PI / 2, Vector3(9.5, 3.6, 4.4)]]:
		house(s[0], s[1], s[2], 2.0, spec, 4)
	for k in 14:
		var a := TAU * k / 14.0 + 0.2
		house(Vector3(cos(a), 0, sin(a)) * rng.randf_range(24.0, 31.0), -a + PI / 2, Vector3(rng.randf_range(4.5, 7.0), rng.randf_range(2.8, 5.0), 4.0), rng.randf_range(1.6, 2.6), spec, 3)
	_glaze_pool(Vector3(9.9, 0, 2.0))
	_racks()
	for k in 18:
		var a := rng.randf() * TAU
		var r := rng.randf_range(17.0, 23.0)
		_tree(Vector3(cos(a) * r, 0, sin(a) * r), rng.randf_range(0.8, 1.3))
	skyline(56.0, -1.0, 5.0, 13.0, Color("8fa08a"), 34)
	skyline(74.0, -1.0, 10.0, 21.0, Color("a9b6c4"), 30)
	drift(Color(1.0, 0.90, 0.68, 0.45), 50, Vector3(9, 1.6, 8), Vector3(0, 1.8, 0), Vector3(0.6, 0.25, -0.2), 0.35, 0.045, 8.0)


func _kiln(at: Vector3, size: float) -> void:
	place(at, atan2(-at.x, -at.z), size)
	var brick := [Color("8f4a34"), Color("a65a3c"), Color("b06545"), Color("a65a3c"), Color("8f4a34"), Color("6e3a2c")]
	lathe([Vector2(1.95, 0), Vector2(1.95, 0.9), Vector2(1.72, 1.7), Vector2(1.20, 2.5), Vector2(0.55, 3.0), Vector2(0.45, 3.9), Vector2(0.52, 4.0)], Vector3.ZERO, brick, 14)
	for y: float in [0.55, 1.30]:
		lathe([Vector2(2.02 if y < 1.0 else 1.90, y), Vector2(2.02 if y < 1.0 else 1.90, y + 0.12)], Vector3.ZERO, Color("5e3226"), 14)
	box(Vector3(1.0, 1.15, 0.5), Vector3(0, 0.55, 1.82), Color("5e3226"))
	box(Vector3(0.66, 0.82, 0.08), Vector3(0, 0.46, 2.06), Color("ff9a48"), Vector3.ZERO, true)
	place(Vector3.ZERO)
	lamp(at + Vector3(0, 0.8, 2.6 * size).rotated(Vector3.UP, atan2(-at.x, -at.z)), Color("ff9a50"), 1.3, 4.5)
	drift(Color(0.85, 0.80, 0.80, 0.22), 9, Vector3(0.1, 0.1, 0.1), at + Vector3(0, 4.1 * size, 0), Vector3(0.35, 1, 0), 0.8, 1.1, 4.5)


func _glaze_pool(at: Vector3) -> void:
	place(at)
	lathe([Vector2(1.95, 0), Vector2(1.95, 0.46), Vector2(1.62, 0.46), Vector2(1.62, 0.20)], Vector3.ZERO, [PLASTER, CLAY, PLASTER], 18)
	place(Vector3.ZERO)
	var pool := water(disc(1.64, 18), 0.36, Color("0f6f70"), Color("66cfc0"), 0.8)
	pool.position = at


func _racks() -> void:
	for s: Array in [[Vector3(-8.7, 0, 3.6), PI / 2], [Vector3(2.4, 0, 7.7), 0.0], [Vector3(-2.6, 0, 7.9), 0.0]]:
		place(s[0], s[1])
		for x: float in [-1.4, 1.4]:
			beam(Vector3(x, 0, 0), Vector3(x, 2.3, 0), 0.06, WOOD)
		beam(Vector3(-1.6, 2.25, 0), Vector3(1.6, 2.25, 0), 0.05, WOOD)
		place(Vector3.ZERO)
		for k in 5:
			open()
			beam(Vector3.ZERO, Vector3(0, -0.42, 0), 0.010, Color("d8c39a"))
			box(Vector3(0.40, 0.46, 0.05), Vector3(0, -0.66, 0), [GLAZE, CLAY, Color("e3b04a")][k % 3])
			var tile := close(self, (s[0] as Vector3) + Vector3(-1.1 + k * 0.55, 2.22, 0).rotated(Vector3.UP, s[1]))
			tile.rotation.y = s[1]
			swing(tile, 0, 0.05, 1.6)


func _tree(at: Vector3, size: float) -> void:
	place(at, rng.randf() * TAU, size)
	beam(Vector3.ZERO, Vector3(0.1, 2.2, 0), 0.18, WOOD, 6, 0.10)
	for b: Array in [[Vector3(0, 2.9, 0), 1.2], [Vector3(0.8, 2.4, 0.3), 0.8], [Vector3(-0.7, 2.5, -0.3), 0.85]]:
		lump(b[0], Vector3.ONE * b[1] * Vector3(1, 0.75, 1), Color("7d9a4c"))
	place(Vector3.ZERO)
