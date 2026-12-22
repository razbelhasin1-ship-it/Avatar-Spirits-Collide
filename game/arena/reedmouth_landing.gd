extends "res://arena/arena_kit.gd"
## Reedmouth Landing: a tidal stilt-village deck with a turning water mill, reed beds and wet sand.

const WOOD := Color("8a6a50")
const DARK := Color("54402f")
const THATCH := Color("c9a765")
const REED := Color("8fa85a")


func _build() -> void:
	loose = Color("dfe9b8")
	rubble = Color("a08262")
	atmosphere({"top": Color("6fa8c8"), "low": Color("f4ead0"), "ground": Color("a9c4bc"), "sun_dir": Vector3(0.52, 0.55, 0.65), "sun_color": Color("fffbe0"), "sun_edge": 0.9980, "halo": 8.0, "clouds": 0.68, "cloud_color": Color("fffaf0")},
		Color("a9bcd2"), 0.78, Color("dce6da"), 0.0125)
	sun(Vector3(5.0, 6.6, 6.0), Color("fff0cc"), 1.15)
	sun(Vector3(-5, 5, -5), Color("a9d0ff"), 0.24, false)
	ground(grown(0.6), 0.0, shader("shader_type spatial;" + NOISE + """
void fragment() {
	vec2 p = world.xz; float row = floor(p.x / 0.46); float cut = floor((p.y + hash(vec2(row, 9.0)) * 4.0) / 2.7);
	float v = hash(vec2(row, cut)); float grain = noise(vec2(p.x * 24.0, p.y * 1.5 + v * 40.0));
	vec3 col = mix(vec3(0.36, 0.27, 0.20), vec3(0.60, 0.49, 0.37), v * 0.5 + grain * 0.5);
	float gap = abs(fract(p.x / 0.46) - 0.5); float ends = abs(fract((p.y + hash(vec2(row, 9.0)) * 4.0) / 2.7) - 0.5);
	col = mix(col, vec3(0.09, 0.12, 0.13), max(smoothstep(0.455, 0.485, gap), smoothstep(0.492, 0.497, ends)));
	float wet = smoothstep(0.50, 0.70, noise(p * 0.55 + 3.0));
	col *= mix(1.0, 0.62, wet);
	float ripple = abs(length(p * vec2(0.72, 1.0)) - 3.0); col = mix(col, vec3(0.30, 0.55, 0.55), smoothstep(0.09, 0.05, ripple) * 0.6 + smoothstep(0.05, 0.02, abs(ripple - 0.25)) * 0.5);
	ALBEDO = col; ROUGHNESS = mix(0.95, 0.35, wet); SPECULAR = mix(0.1, 0.5, wet);
}"""))
	slab(grown(0.6), -0.32, -0.002, DARK)
	water(disc(90.0), -0.95, Color("2f6a70"), Color("b4d6c4"), 1.0, Color("ffffff"))
	var n := 0
	var spots := edge(20, 0.45)
	for spot: Array in spots:
		place(spot[0], spot[1])
		beam(Vector3(0, -2.2, 0), Vector3(0, 0.85 if n % 4 else 1.9, 0), 0.11, WOOD, 7, 0.09)
		if n % 4 == 0:
			beam(Vector3(0, 1.8, 0), Vector3(0, 1.8, -0.5), 0.03, DARK)
			lathe([Vector2(0.08, 1.30), Vector2(0.16, 1.42), Vector2(0.16, 1.62), Vector2(0.06, 1.74)], Vector3(0, 0, -0.5), Color("ffe2a4"), 6, true)
		n += 1
	place(Vector3.ZERO)
	for i in spots.size():
		var a: Vector3 = spots[i][0] + Vector3(0, 0.62, 0)
		var b: Vector3 = spots[(i + 1) % spots.size()][0] + Vector3(0, 0.62, 0)
		tube([a, a.lerp(b, 0.5) - Vector3(0, 0.20, 0), b], [0.030, 0.030, 0.030], Color("c9b184"), 4)
	_mill(Vector3(-3.0, 0, -9.6))
	for s: Array in [[Vector3(8.6, 0.3, -9.0), 0.4, Vector3(4.4, 2.3, 3.4)], [Vector3(-11.8, 0.5, 2.0), 1.7, Vector3(4.8, 2.4, 3.6)], [Vector3(-7.4, 0.2, 10.4), 2.7, Vector3(4.0, 2.2, 3.2)], [Vector3(6.4, 0.6, 11.0), -2.7, Vector3(5.0, 2.5, 3.6)], [Vector3(14.6, 0.4, 2.6), -1.7, Vector3(4.4, 2.3, 3.4)]]:
		_hut(s[0], s[1], s[2])
	for k in 9:
		var a := TAU * k / 9.0 + 0.35
		var r := rng.randf_range(19.0, 27.0)
		_hut(Vector3(cos(a) * r, rng.randf_range(0.2, 1.2), sin(a) * r), -a + PI / 2, Vector3(rng.randf_range(4, 5.6), 2.4, 3.4))
	for k in 30:
		var a := rng.randf() * TAU
		var r := rng.randf_range(9.6, 24.0)
		var at := Vector3(cos(a) * r, -1.0, sin(a) * r * 0.9)
		blades(at, 46, 1.0, 2.5, REED)
		if k % 2 == 0:
			for j in 5:
				var p := at + Vector3(rng.randf_range(-0.9, 0.9), 0, rng.randf_range(-0.9, 0.9))
				beam(p, p + Vector3(0.05, 2.5, 0), 0.012, REED)
				beam(p + Vector3(0.05, 2.4, 0), p + Vector3(0.06, 2.8, 0), 0.055, Color("7a4e34"), 6)
	for s: Array in [[2.2, 11.4, 2.6], [5.0, 10.8, 3.0], [0.7, 13.2, 2.2], [3.7, 15.0, 3.4]]:
		lump(Vector3(cos(s[0]) * s[1], -1.05, sin(s[0]) * s[1]), Vector3(s[2], 0.32, float(s[2]) * 0.7), Color("cdb98e"), 0.12)
		for j in 9:
			lump(Vector3(cos(s[0]) * s[1] + rng.randf_range(-1.6, 1.6), -0.80, sin(s[0]) * s[1] + rng.randf_range(-0.9, 0.9)), Vector3.ONE * rng.randf_range(0.08, 0.20), Color("8b8f92"))
	for s: Array in [[Vector3(4.4, -1.0, 7.6), 0.5], [Vector3(-9.6, -1.0, -4.6), 1.9]]:
		open()
		hull(Vector3.ZERO, Vector3(3.4, 0.7, 1.1), Color("6e5140"), WOOD)
		beam(Vector3(0.4, 0.5, -0.5), Vector3(-1.5, 1.0, 0.9), 0.03, Color("d9c49a"))
		var boat := close(self, s[0])
		boat.rotation.y = s[1]
		swing(boat, 0, 0.05, 0.9)
	for k in 10:
		var a := TAU * k / 10.0
		_willow(Vector3(cos(a) * 33, -0.5, sin(a) * 33), rng.randf_range(1.2, 1.8))
	skyline(60.0, -2.0, 4.0, 11.0, Color("9ab8ae"), 36)
	skyline(80.0, -2.0, 9.0, 19.0, Color("bcd0cc"), 30)
	drift(Color(1.0, 1.0, 0.86, 0.6), 30, Vector3(10, 1.5, 9), Vector3(0, 1.6, 0), Vector3(1, 0.15, 0.3), 0.4, 0.045, 8.0)
	drift(Color(1.0, 1.0, 1.0, 0.13), 12, Vector3(18, 0.3, 16), Vector3(0, -0.4, 0), Vector3(1, 0.02, 0.2), 0.35, 4.0, 9.0)


func _hut(at: Vector3, yaw: float, size: Vector3) -> void:
	place(at, yaw)
	for x: float in [-size.x * 0.42, size.x * 0.42]:
		for z: float in [-size.z * 0.42, size.z * 0.42]:
			beam(Vector3(x, -3.0, z), Vector3(x, 0.1, z), 0.10, DARK, 6)
	box(Vector3(size.x + 0.9, 0.16, size.z + 1.2), Vector3(0, 0.05, 0), WOOD)
	place(Vector3.ZERO)
	house(at + Vector3(0, 0.12, 0), yaw, size, 2.1, {"wall": Color("b99a74"), "beam": DARK, "roof": THATCH, "gable": Color("a08058"), "pane": Color("ffe2a4"), "lit": 0.45, "hip": 0.7}, 3)


## Mill house with a paddle wheel that never stops turning.
func _mill(at: Vector3) -> void:
	house(at + Vector3(0, -0.2, -2.2), 0.0, Vector3(6.4, 4.2, 3.6), 2.6, {"wall": Color("c9b08c"), "beam": DARK, "roof": THATCH, "gable": Color("a08058"), "pane": Color("ffe2a4"), "lit": 0.6, "hip": 0.6}, 4)
	place(at + Vector3(0, 0, -2.2))
	for x: float in [-2.8, 0.0, 2.8]:
		for z: float in [-1.6, 1.6]:
			beam(Vector3(x, -3.0, z), Vector3(x, 0, z), 0.14, DARK, 6)
	place(Vector3.ZERO)
	open()
	for z: float in [-0.42, 0.42]:
		hoop(2.15, 0.07, DARK, Vector3.ZERO, Vector3(0, 0, z), 24)
		hoop(1.55, 0.05, WOOD, Vector3.ZERO, Vector3(0, 0, z), 20)
		for k in 6:
			var d := Vector3(cos(k * PI / 6), sin(k * PI / 6), 0) * 2.15
			beam(Vector3(0, 0, z) - d, Vector3(0, 0, z) + d, 0.05, WOOD)
	for k in 12:
		box(Vector3(0.62, 0.06, 0.96), Vector3(cos(TAU * k / 12), sin(TAU * k / 12), 0) * 1.95, WOOD, Vector3(0, 0, TAU * k / 12))
	beam(Vector3(0, 0, -0.9), Vector3(0, 0, 0.7), 0.13, DARK, 8)
	turning(close(self, at + Vector3(0.4, 0.75, 0.55)), Vector3.BACK, -0.55)
	drift(Color(0.90, 0.98, 1.0, 0.55), 26, Vector3(0.5, 0.1, 0.4), at + Vector3(-1.4, -0.7, 0.6), Vector3(-0.4, 1, 0.2), 1.6, 0.10, 1.0, Vector3(0, -5, 0))


func _willow(at: Vector3, size: float) -> void:
	place(at, rng.randf() * TAU, size)
	tube([Vector3.ZERO, Vector3(0.2, 2.0, 0.1), Vector3(0.0, 3.6, 0.0)], [0.34, 0.24, 0.14], DARK, 7)
	for b: Array in [[Vector3(0, 4.2, 0), 1.7], [Vector3(1.1, 3.7, 0.4), 1.2], [Vector3(-1.1, 3.8, -0.3), 1.25]]:
		lump(b[0], Vector3(1, 0.62, 1) * float(b[1]), Color("93b06a"))
		blades((b[0] as Vector3) - Vector3(0, 0.2, 0), 30, float(b[1]) * 0.85, 2.0, Color("a4c07a"), true)
	place(Vector3.ZERO)
