extends "res://arena/arena_kit.gd"
## Cinder Shelf: a black basalt ledge over the sea with steam works and distant glowing channels, dusk.

const ROCK := Color("4a4552")
const IRON := Color("6b4a42")
const COPPER := Color("b9693f")
const HOT := Color("ff7a34")


func _build() -> void:
	loose = Color("b9aebc")
	rubble = Color("5a5462")
	atmosphere({"top": Color("2b2352"), "low": Color("ff8a5c"), "ground": Color("5a3048"), "sun_dir": Vector3(0.30, 0.075, 0.95), "sun_color": Color("ffd29a"), "sun_edge": 0.9955, "halo": 7.0, "clouds": 0.55, "cloud_color": Color("c05a68"), "stars": 0.25},
		Color("9a7fc0"), 0.64, Color("a85a5e"), 0.010)
	sun(Vector3(2.6, 3.6, 8.2), Color("ffb482"), 1.22)
	sun(Vector3(-4, 5, -6), Color("7f8cff"), 0.32, false)
	ground(grown(0.6), 0.0, shader("shader_type spatial;" + NOISE + """
float hex(vec2 p) { p = abs(p); return max(dot(p, vec2(0.8660254, 0.5)), p.y); }
void fragment() {
	vec2 p = world.xz * 1.25; vec2 s = vec2(1.7320508, 1.0);
	vec2 a = mod(p, s) - s * 0.5; vec2 b = mod(p - s * 0.5, s) - s * 0.5;
	vec2 g = dot(a, a) < dot(b, b) ? a : b; vec2 id = p - g; float v = hash(floor(id * 2.0 + 0.5));
	vec3 col = mix(vec3(0.105, 0.095, 0.130), vec3(0.24, 0.21, 0.26), v * 0.6 + noise(world.xz * 3.0) * 0.4);
	float rim = smoothstep(0.40, 0.49, hex(g.yx));
	float heat = smoothstep(0.62, 0.80, noise(world.xz * 0.42 + 5.0)) * smoothstep(2.6, 5.5, length(world.xz));
	col = mix(col, vec3(0.045, 0.035, 0.050), rim);
	ALBEDO = col; EMISSION = vec3(1.0, 0.30, 0.06) * rim * heat * (0.75 + 0.35 * sin(TIME * 1.3 + v * 6.0));
	ROUGHNESS = 0.8; SPECULAR = 0.3;
}"""))
	slab(grown(0.6), -3.2, -0.002, ROCK)
	water(disc(95.0), -2.4, Color("2a2148"), Color("c8605a"), 1.6, Color("ffd9a8"))
	_columns()
	_steam_works(Vector3(-9.4, 0, -8.0))
	_volcano(Vector3(16, -4, -46))
	var n := 0
	for spot: Array in edge(24, 0.55):
		place(spot[0], (spot[1] as float) + rng.randf_range(-0.3, 0.3))
		if (spot[0] as Vector3).z > -4.0:
			lathe([Vector2(0.44, -1.2), Vector2(0.42, rng.randf_range(0.18, 0.50)), Vector2(0.0, 0.36)], Vector3.ZERO, ROCK.lightened(rng.randf() * 0.12), 6)
		if n % 6 == 2:
			beam(Vector3(0, 0, -0.2), Vector3(0, 1.9, -0.2), 0.05, IRON, 6)
			lathe([Vector2(0.10, 1.86), Vector2(0.24, 2.02), Vector2(0.26, 2.12)], Vector3(0, 0, -0.2), IRON, 8)
			place(Vector3.ZERO)
			fire_bowl((spot[0] as Vector3) + Vector3(0, 2.04, 0), 1.1)
			lamp((spot[0] as Vector3) + Vector3(0, 2.3, 0), Color("ff9a55"), 1.4, 5.5)
		n += 1
	place(Vector3.ZERO)
	for s: Array in [[1.1, 24.0, 3.4], [1.9, 32.0, 5.0], [2.6, 27.0, 2.6], [0.4, 30.0, 4.2]]:
		var at := Vector3(cos(s[0]) * s[1], -2.6, sin(s[0]) * s[1])
		for k in 5:
			lathe([Vector2(0.9, 0), Vector2(0.8, float(s[2]) * rng.randf_range(0.5, 1.0)), Vector2(0, float(s[2]) * 0.8)], at + Vector3(rng.randf_range(-1.6, 1.6), 0, rng.randf_range(-1.6, 1.6)), ROCK, 6)
	skyline(86.0, -4.0, 3.0, 9.0, Color("5a3a5c"), 44)
	drift(Color("ff9a4a"), 46, Vector3(10, 1.0, 8), Vector3(0, 0.6, -2), Vector3(0.25, 1, 0.1), 0.8, 0.035, 5.0, Vector3.ZERO, 0.8)
	drift(Color(0.95, 0.82, 0.84, 0.20), 14, Vector3(9, 0.2, 0.6), Vector3(0, -1.0, 7.2), Vector3(0, 1, -0.1), 1.0, 1.5, 3.2)


func _columns() -> void:
	for row in 4:
		for i in 19:
			var x := -9.4 + i * 1.02 + (0.5 if row % 2 else 0.0)
			var z := -5.75 - row * 0.92
			var h := (0.6 + row * 1.25) * rng.randf_range(0.65, 1.25) + 1.3 * absf(sin(i * 0.55 + row))
			lathe([Vector2(0.56, -2.0), Vector2(0.55, h), Vector2(0.0, h + 0.04)], Vector3(x, 0, z), ROCK.lightened(rng.randf() * 0.10), 6)
	for s: Array in [[-7.9, -4.3, 1.4], [-8.5, -3.2, 0.8], [8.1, -4.2, 1.7], [8.5, -3.0, 0.9]]:
		lathe([Vector2(0.56, -2.0), Vector2(0.55, s[2]), Vector2(0.0, float(s[2]) + 0.04)], Vector3(s[0], 0, s[1]), ROCK, 6)
	for x: float in [-4.6, 0.4, 5.2]:
		box(Vector3(0.16, 3.4, 0.10), Vector3(x, 1.4, -5.22), HOT, Vector3(0, 0, 0.06), true)
		box(Vector3(0.70, 0.05, 0.60), Vector3(x + 0.08, 0.02, -4.95), Color("ff9a4a"), Vector3.ZERO, true)
		lamp(Vector3(x, 0.9, -4.6), Color("ff7a3a"), 1.2, 4.2)


func _steam_works(at: Vector3) -> void:
	place(at, 0.5)
	for x: float in [0.0, 2.6]:
		lathe([Vector2(1.0, 0), Vector2(1.05, 0.3), Vector2(1.05, 3.4), Vector2(0.7, 4.1), Vector2(0.25, 4.4), Vector2(0.25, 5.4)], Vector3(x, 1.5, 0), [IRON, COPPER, COPPER, IRON, IRON], 14)
		for y: float in [2.1, 3.3, 4.5]:
			lathe([Vector2(1.10, y), Vector2(1.10, y + 0.12)], Vector3(x, 0, 0), IRON, 14)
	tube([Vector3(0, 4.6, 1.0), Vector3(0, 4.6, 2.2), Vector3(1.6, 3.2, 3.0), Vector3(4.6, 3.2, 3.0), Vector3(5.2, 0.5, 3.2)], [0.18, 0.18, 0.18, 0.18, 0.18], COPPER, 8)
	place(Vector3.ZERO)
	open()
	hoop(0.62, 0.06, Color("d9a35c"), Vector3.ZERO, Vector3.ZERO, 18)
	for k in 4:
		var d := Vector3(cos(k * PI / 4), sin(k * PI / 4), 0) * 0.62
		beam(-d, d, 0.035, Color("d9a35c"))
	var wheel := close(self, at + Vector3(1.9, 3.0, 1.35))
	wheel.rotation.y = 0.5
	turning(wheel, Vector3.BACK, 0.7)
	for x: float in [0.0, 2.4]:
		drift(Color(0.98, 0.86, 0.84, 0.26), 12, Vector3(0.1, 0.1, 0.1), at + Vector3(x, 7.0, -x * 0.5), Vector3(0.5, 1, 0.2), 1.3, 1.6, 3.6)


func _volcano(at: Vector3) -> void:
	place(at, 0.3)
	lathe([Vector2(26, 0), Vector2(17, 7), Vector2(9, 15), Vector2(4.2, 21), Vector2(3.4, 20)], Vector3.ZERO, [Color("3b2a44"), Color("43304a"), Color("4a3450"), HOT], 14)
	for s: Array in [[0.9, 0.0], [1.5, 0.25], [2.1, -0.15]]:
		var a := float(s[0])
		var pts: Array = []
		for k in 7:
			var t := k / 6.0
			var r := lerpf(4.3, 24.0, t)
			var y := 21.0 - (r - 4.3) * (21.0 / 21.7)
			pts.append(Vector3(cos(a + sin(k * 1.4 + float(s[1]) * 9.0) * 0.07) * r, y + 0.35, sin(a + sin(k * 1.4 + float(s[1]) * 9.0) * 0.07) * r))
		tube(pts, [0.55, 0.60, 0.50, 0.55, 0.45, 0.40, 0.30], HOT, 5, true)
	place(Vector3.ZERO)
	drift(Color(0.45, 0.30, 0.40, 0.45), 14, Vector3(1.5, 0.5, 1.5), at + Vector3(0, 22, 0), Vector3(0.4, 1, 0), 2.4, 8.0, 8.0)


func _answer(element: int, at: Vector3, force: float) -> void:
	super(element, at, force)
	if element == 1:
		puff(at, Color(1.0, 0.95, 0.95, 0.35), 10, 1.6, Vector3(0, 1.5, 0), 0.9)
