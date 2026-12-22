extends "res://arena/arena_kit.gd"
## Lanternfrost Rink: a moonlit harbour court of cut ice, ringed by paper-glass lanterns, frozen boats and cranes.

const WOOD := Color("3a2a30")


func _build() -> void:
	loose = Color("eef6ff")
	rubble = Color("a9cbdc")
	atmosphere({"top": Color("0a0f2a"), "low": Color("46507c"), "ground": Color("1c2440"), "sun_dir": Vector3(-0.45, 0.42, -0.79), "sun_color": Color("fdf3d6"), "sun_edge": 0.9970, "halo": 30.0, "stars": 0.8, "veil": 0.55, "veil_color": Color("6fd6c8")},
		Color("8292c8"), 0.62, Color("36436a"), 0.011)
	sun(Vector3(-4.5, 6.4, -5.0), Color("c8d6ff"), 1.0)
	sun(Vector3(5, 4, 7), Color("ffcf9e"), 0.22, false)
	ground(grown(0.9), 0.0, shader("shader_type spatial;" + NOISE + """
void fragment() {
	vec2 p = world.xz; float r = length(p);
	float frost = noise(p * 1.3) * 0.6 + noise(p * 5.0) * 0.4;
	vec3 col = mix(vec3(0.15, 0.25, 0.36), vec3(0.56, 0.70, 0.78), smoothstep(0.30, 0.75, frost));
	float a = atan(p.y, p.x) * 1.90986;
	float seam = min(abs(fract(a) - 0.5) * r * 0.52, abs(fract(r / 2.17) - 0.5) * 2.17);
	col = mix(vec3(0.06, 0.12, 0.20), col, smoothstep(0.012, 0.035, seam));
	float glow = pow(max(0.0, 1.0 - abs(r - 6.4) * 0.5), 2.0) * (0.5 + 0.5 * cos(atan(p.y, p.x) * 9.0));
	col += vec3(0.42, 0.22, 0.08) * glow * 0.35;
	float scratch = smoothstep(0.84, 0.90, noise(vec2(p.x * 1.2 + p.y * 9.0, p.y * 1.4 - p.x * 7.0)));
	ALBEDO = col + scratch * 0.14; ROUGHNESS = mix(0.22, 0.8, frost); SPECULAR = 0.5;
}"""))
	water(disc(80.0), -0.45, Color("0b1424"), Color("20304c"), 0.5, Color("e8d9b0"))
	var i := 0
	for spot: Array in edge(34, 1.0):
		var h := rng.randf_range(0.36, 0.66)
		place(spot[0], spot[1])
		box(Vector3(1.22, h + 0.5, 0.56), Vector3(0, h * 0.5 - 0.25, 0), Color("6f9ab8"), Vector3(0, rng.randf_range(-0.06, 0.06), 0), false, Color("dcebf4"))
		i += 1
	place(Vector3.ZERO)
	var n := 0
	for spot: Array in edge(9, 1.75):
		_lantern(spot[0], spot[1], n % 3 == 0)
		n += 1
	for s: Array in [[0.55, 13.5, 0.4], [2.5, 14.5, 1.9], [3.7, 13.0, 2.6], [5.35, 14.0, 0.9]]:
		_boat(Vector3(cos(s[0]) * s[1], -0.5, sin(s[0]) * s[1]), s[2])
	for s: Array in [[0.15, 21.0, 1.0], [2.05, 22.0, 1.2], [4.35, 21.0, 0.95]]:
		_crane(Vector3(cos(s[0]) * s[1], -0.4, sin(s[0]) * s[1]), -float(s[0]) + 0.6, s[2])
	var spec := {"beam": Color("1b2136"), "roof": Color("b9cbe0"), "gable": Color("2a3350"), "pane": Color("ffc27a"), "lit": 0.62}
	for k in 24:
		var a := TAU * k / 24.0 + rng.randf_range(-0.05, 0.05)
		spec.wall = Color("28314e").lightened(rng.randf() * 0.08)
		house(Vector3(cos(a), 0, sin(a)) * rng.randf_range(27.0, 34.0) + Vector3(0, -0.5, 0), -a + PI / 2, Vector3(rng.randf_range(4.6, 7.4), rng.randf_range(2.8, 6.4), 4.4), rng.randf_range(1.8, 3.2), spec, rng.randi_range(3, 6))
	skyline(62.0, -2.0, 8.0, 19.0, Color("2b3558"), 36)
	drift(Color(0.92, 0.96, 1.0), 130, Vector3(11, 0.5, 11), Vector3(0, 7, 0), Vector3(0.3, -1, 0.1), 1.2)


func _lantern(at: Vector3, yaw: float, glows: bool) -> void:
	place(at, yaw)
	box(Vector3(0.15, 3.5, 0.15), Vector3(0, 1.45, 0), WOOD)
	box(Vector3(0.11, 0.11, 1.15), Vector3(0, 3.10, 0.42), WOOD)
	beam(Vector3(0, 2.5, 0.05), Vector3(0, 3.05, 0.55), 0.04, WOOD)
	lump(Vector3(0, 3.26, 0), Vector3(0.17, 0.10, 0.17), Color("e6f0f8"))
	place(Vector3.ZERO)
	open()
	lathe([Vector2(0.10, -0.72), Vector2(0.16, -0.68), Vector2(0.25, -0.42), Vector2(0.24, -0.20), Vector2(0.10, -0.12)], Vector3.ZERO, [Color("ff9d4a"), Color("ffbf70"), Color("ffd492"), Color("ffb765")], 6, true)
	for y: float in [-0.10, -0.74]:
		box(Vector3(0.40, 0.05, 0.40), Vector3(0, y, 0), WOOD, Vector3(0, 0.5, 0))
	beam(Vector3.ZERO, Vector3(0, -0.12, 0), 0.015, WOOD)
	var lantern := close(self, at + Vector3(0, 3.04, 0.86).rotated(Vector3.UP, yaw), false)
	swing(lantern)
	if glows:
		lamp(Vector3(0, -0.45, 0), Color("ffb066"), 1.7, 6.5, lantern)


func _boat(at: Vector3, yaw: float) -> void:
	place(at, yaw)
	hull(Vector3.ZERO, Vector3(5.2, 1.3, 1.9), Color("4a3140"), Color("6b4a4a"))
	beam(Vector3(0.3, 0.6, 0), Vector3(0.3, 5.6, 0), 0.08, WOOD, 5, 0.04)
	beam(Vector3(-1.5, 4.0, 0), Vector3(1.9, 4.5, 0), 0.05, WOOD)
	tube([Vector3(-1.4, 3.9, 0), Vector3(-0.2, 3.86, 0.06), Vector3(0.9, 4.18, -0.05), Vector3(1.8, 4.34, 0)], [0.09, 0.17, 0.15, 0.07], Color("c9d3e2"), 6)
	for x: float in [-1.6, -0.6, 0.9, 1.6]:
		lump(Vector3(x, 0.95, rng.randf_range(-0.3, 0.3)), Vector3(0.55, 0.20, 0.45), Color("dfeaf4"))
	place(Vector3.ZERO)


func _crane(at: Vector3, yaw: float, size: float) -> void:
	place(at, yaw, size)
	var iron := Color("20283f")
	for x: float in [-1.1, 1.1]:
		for z: float in [-0.6, 0.6]:
			beam(Vector3(x * 1.25, 0, z), Vector3(x * 0.72, 9.0, z * 0.8), 0.11, iron)
	for k in 6:
		var y := 0.9 + k * 1.45
		for z: float in [-0.6, 0.6]:
			beam(Vector3(-1.2, y, z), Vector3(1.1, y + 1.35, z), 0.06, iron)
	beam(Vector3(-3.0, 8.8, 0), Vector3(8.4, 11.4, 0), 0.20, iron, 4, 0.12)
	beam(Vector3(0, 11.0, 0), Vector3(6.5, 11.0, 0), 0.04, iron)
	box(Vector3(1.8, 1.4, 1.5), Vector3(-1.9, 8.9, 0), iron)
	box(Vector3(0.7, 0.6, 0.06), Vector3(-1.9, 9.0, 0.78), Color("ffc27a"), Vector3.ZERO, true)
	for k in 10:
		var x := -1.4 + k * 0.95
		beam(Vector3(x, 9.0 + x * 0.23, 0), Vector3(x, 8.5 + x * 0.23 - 0.7 * absf(sin(k * 2.3)), 0), 0.07, Color("a8cfe2"), 5, 0.005)
	place(Vector3.ZERO)
