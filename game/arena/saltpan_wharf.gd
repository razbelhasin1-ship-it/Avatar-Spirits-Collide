extends "res://arena/arena_kit.gd"
## Saltpan Wharf: an oval of packed salt at sunrise, wheeled sail-carts, brine channels and a very long horizon.

const WOOD := Color("7a5140")
const SALT := Color("f6ece8")


func _build() -> void:
	loose = Color("fff4ee")
	rubble = Color("f0dcd4")
	atmosphere({"top": Color("5f86b8"), "low": Color("ffd2a6"), "ground": Color("e8a98c"), "sun_dir": Vector3(0.62, 0.13, -0.77), "sun_color": Color("fff0c8"), "sun_edge": 0.9962, "halo": 10.0, "clouds": 0.62, "cloud_color": Color("ffc2ac")},
		Color("b9a9cc"), 0.74, Color("f6c6a4"), 0.0085)
	sun(Vector3(6.0, 3.4, -7.4), Color("ffd9a8"), 1.25)
	sun(Vector3(-5, 6, 5), Color("a9c4ff"), 0.24, false)
	ground(grown(1.0), 0.0, shader("shader_type spatial;" + NOISE + """
void fragment() {
	vec2 p = world.xz; vec2 q = p * 0.85; vec2 c = floor(q); float d1 = 9.0; float d2 = 9.0; float id = 0.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 g = c + vec2(float(x), float(y));
		vec2 o = g + 0.5 + 0.38 * vec2(sin(hash(g) * 6.28), cos(hash(g + 3.7) * 6.28));
		float d = length(q - o);
		if (d < d1) { d2 = d1; d1 = d; id = hash(g); } else if (d < d2) { d2 = d; }
	}
	float ridge = 1.0 - smoothstep(0.02, 0.13, d2 - d1);
	vec3 col = mix(vec3(0.80, 0.66, 0.62), vec3(0.93, 0.84, 0.80), id * 0.5 + noise(p * 3.0) * 0.5);
	col = mix(col, vec3(1.0, 0.98, 0.95), ridge * 0.9);
	float ring = smoothstep(0.05, 0.02, abs(length(p / vec2(7.8, 5.3)) - 0.62)) * 0.5;
	ALBEDO = mix(col, vec3(0.56, 0.36, 0.40), ring); ROUGHNESS = 0.95; SPECULAR = 0.15;
}"""))
	slab(grown(1.0), -0.6, -0.002, Color("d9b7ac"))
	water(disc(95.0), -0.22, Color("d08a78"), Color("ffdcb8"), 0.35, Color("fff6d8"))
	var n := 0
	var spots := edge(22, 0.7)
	for spot: Array in spots:
		place(spot[0], spot[1])
		beam(Vector3(0, -0.4, 0), Vector3(0, 0.82, 0), 0.055, WOOD, 5, 0.045)
		lump(Vector3(0, 0.02, 0), Vector3(0.20, 0.10, 0.20), SALT)
		if n % 4 == 0:
			beam(Vector3(0, 0.8, 0), Vector3(0, 2.7, 0), 0.035, WOOD, 5)
			var tone: Color = [Color("e0694e"), Color("2f8f98"), Color("e6b04a")][(n / 4) % 3]
			quad(Vector3(0, 2.65, 0), Vector3(0.85, 2.45, 0), Vector3(0.85, 2.25, 0), Vector3(0, 2.05, 0), Color(tone, 0.72), Vector3(0, 2.3, -5))
		n += 1
	place(Vector3.ZERO)
	for i in spots.size():
		var a: Vector3 = spots[i][0] + Vector3(0, 0.70, 0)
		var b: Vector3 = spots[(i + 1) % spots.size()][0] + Vector3(0, 0.70, 0)
		tube([a, a.lerp(b, 0.5) - Vector3(0, 0.16, 0), b], [0.022, 0.022, 0.022], Color("d8b98c"), 4)
	for k in 46:
		var a := rng.randf() * TAU
		var r := rng.randf_range(11.0, 34.0)
		var h := rng.randf_range(0.7, 1.9)
		lathe([Vector2(h * 0.95, -0.25), Vector2(h * 0.55, h * 0.45), Vector2(0.10, h), Vector2(0.0, h * 1.02)], Vector3(cos(a) * r * 1.15, 0, sin(a) * r), SALT, 9)
	for s: Array in [[0.9, 12.5, 0.5, 1.0], [2.3, 12.0, 2.4, 1.15], [3.9, 13.5, 3.6, 0.95], [5.5, 15.0, 5.2, 1.2]]:
		_cart(Vector3(cos(s[0]) * s[1] * 1.1, -0.1, sin(s[0]) * s[1]), s[2], s[3], self)
	# Two carts keep rolling along the horizon.
	for s: Array in [[0.4, 30.0, 0.010], [3.4, 38.0, -0.008]]:
		var orbit := Node3D.new()
		orbit.rotation.y = s[0]
		add_child(orbit)
		_cart(Vector3(s[1], -0.1, 0), PI / 2, 1.5, orbit)
		turning(orbit, Vector3.UP, s[2])
	_pier()
	skyline(88.0, -1.0, 1.2, 4.6, Color("c98f86"), 48)
	drift(Color(1.0, 0.96, 0.90, 0.5), 60, Vector3(12, 0.8, 9), Vector3(0, 0.9, 0), Vector3(1, 0.12, 0.2), 0.9, 0.05, 6.0)


func _cart(at: Vector3, yaw: float, size: float, parent: Node3D) -> void:
	open()
	place(Vector3.ZERO, 0.0, size)
	hull(Vector3(0, 0.45, 0), Vector3(3.4, 0.62, 1.3), Color("8d5a44"), Color("b98a62"))
	for x: float in [-0.95, 0.95]:
		for z: float in [-0.72, 0.72]:
			hoop(0.46, 0.05, Color("4b322c"), Vector3.ZERO, Vector3(x, 0.46, z), 14)
			for k in 3:
				var d := Vector3(cos(k * PI / 3), sin(k * PI / 3), 0) * 0.44
				beam(Vector3(x, 0.46, z) - d, Vector3(x, 0.46, z) + d, 0.025, WOOD)
	beam(Vector3(0.2, 0.9, 0), Vector3(0.2, 4.6, 0), 0.06, WOOD, 5, 0.035)
	place(Vector3.ZERO)
	var body := close(parent, at)
	body.rotation.y = yaw
	open()
	place(Vector3.ZERO, 0.0, size)
	var cloth := [Color("f3e2c8"), Color("e0694e"), Color("f3e2c8"), Color("2f8f98")]
	for k in 4:
		var y0 := 0.35 + k * 0.80
		var w0 := 1.9 - k * 0.42
		var w1 := 1.9 - (k + 1) * 0.42
		quad(Vector3(0.05, y0, 0), Vector3(w0, y0, 0.22), Vector3(w1, y0 + 0.78, 0.16), Vector3(0.05, y0 + 0.78, 0), cloth[k], Vector3(0, 1, -5))
	beam(Vector3(0, 0.30, 0), Vector3(2.0, 0.30, 0.22), 0.035, WOOD)
	place(Vector3.ZERO)
	var sail := close(body, Vector3(0.2, 0.9, 0) * size)
	swing(sail, 1, 0.16, 0.7)


func _pier() -> void:
	place(Vector3(-1.5, 0, -11.0), 0.12)
	for i in 14:
		box(Vector3(0.46, 0.10, 3.0), Vector3(-3.4 + i * 0.52, 0.42, 0), Color("9a6b52"))
	for x: float in [-3.2, 0.0, 3.2]:
		for z: float in [-1.3, 1.3]:
			beam(Vector3(x, -0.6, z), Vector3(x, 0.95, z), 0.10, WOOD, 6)
	for b: Array in [[-2.4, 0.5, 0.9], [-1.4, -0.4, 0.7], [-2.2, -0.6, 0.8], [2.1, 0.3, 0.9], [2.4, -0.7, 0.65]]:
		box(Vector3.ONE * b[2], Vector3(b[0], 0.47 + float(b[2]) * 0.5, b[1]), Color("b98a62"), Vector3(0, rng.randf(), 0))
		box(Vector3(float(b[2]) * 1.03, 0.09, float(b[2]) * 1.03), Vector3(b[0], 0.47 + float(b[2]) * 0.5, b[1]), WOOD, Vector3(0, 0, 0))
	place(Vector3.ZERO)
