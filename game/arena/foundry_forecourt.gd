extends "res://arena/arena_kit.gd"
## Foundry Forecourt: a symmetrical copper-roofed square with casting channels, rows of braziers and great drums.

const WALL := Color("5e3a44")
const BEAM := Color("35222c")
const COPPER := Color("c46f43")
const PATINA := Color("5fa08c")
const HOT := Color("ff8a36")


func _build() -> void:
	loose = Color("e8b98a")
	rubble = Color("8d6a5c")
	atmosphere({"top": Color("1d1c3e"), "low": Color("c9566a"), "ground": Color("3a2434"), "sun_dir": Vector3(0.55, 0.42, 0.72), "sun_color": Color("ffe9c4"), "sun_edge": 0.9985, "halo": 12.0, "clouds": 0.40, "cloud_color": Color("7a4468"), "stars": 0.5},
		Color("8f7cc0"), 0.58, Color("6e3a50"), 0.010)
	sun(Vector3(5.0, 7.0, 6.0), Color("ffd2b0"), 1.05)
	sun(Vector3(-5, 4, -6), Color("8f9cff"), 0.28, false)
	ground(grown(0.8), 0.0, shader("shader_type spatial;" + NOISE + """
void fragment() {
	vec2 p = world.xz; vec2 q = p / 1.5 + 0.5; vec2 c = floor(q); vec2 f = fract(q) - 0.5; float v = hash(c);
	vec3 col = mix(vec3(0.25, 0.17, 0.18), vec3(0.42, 0.27, 0.24), v * 0.5 + noise(p * vec2(1.0, 9.0) + v * 20.0) * 0.5);
	float gap = max(abs(f.x), abs(f.y));
	col = mix(col, vec3(0.08, 0.05, 0.07), smoothstep(0.475, 0.490, gap));
	vec2 e = abs(abs(f) - 0.41); col = mix(col, vec3(0.70, 0.46, 0.28), smoothstep(0.040, 0.028, length(e)));
	float ring = length(p); vec3 copper = vec3(0.72, 0.34, 0.17);
	col = mix(col, copper, smoothstep(0.06, 0.03, abs(ring - 1.9)) + smoothstep(0.06, 0.03, abs(ring - 2.15)));
	float dia = (abs(p.x) + abs(p.y)); col = mix(col, copper * 0.8, smoothstep(0.07, 0.03, abs(dia - 6.6)));
	float line = min(abs(abs(p.x) - 5.25), abs(abs(p.y) - 5.25)); float side = step(max(abs(p.x), abs(p.y)), 5.5) * step(min(abs(p.x), abs(p.y)), 4.0);
	float melt = smoothstep(0.10, 0.05, line) * side; float flow = noise(vec2((p.x + p.y) * 2.0 - TIME * 0.9, line * 9.0));
	ALBEDO = mix(col, vec3(0.9, 0.35, 0.08), melt); EMISSION = mix(vec3(0.9, 0.22, 0.03), vec3(1.0, 0.72, 0.28), flow) * melt * 1.2;
	ROUGHNESS = 0.55; SPECULAR = 0.45;
}"""))
	ground(disc(60.0), -0.05, shader("shader_type spatial;" + NOISE + "void fragment() { vec2 p = world.xz; ALBEDO = mix(vec3(0.17, 0.12, 0.15), vec3(0.28, 0.20, 0.22), noise(p * 0.9) * 0.5 + noise(p * 5.0) * 0.5); ROUGHNESS = 1.0; }"))
	for q in 4:
		var turn := q * PI / 2
		_hall(turn)
		_drum(Vector3(7.7, 0, 7.7).rotated(Vector3.UP, turn), turn + PI * 0.25 + PI)
		for x: float in [-4.6, -2.3, 2.3, 4.6]:
			_brazier(Vector3(x, 0, -7.3).rotated(Vector3.UP, turn), absf(x) < 3.0 and q % 2 == 0)
		for x: float in [-3.4, 3.4]:
			_banner(Vector3(x, 0, -8.4).rotated(Vector3.UP, turn), turn)
	for spot: Array in edge(28, 0.55):
		place(spot[0], spot[1])
		box(Vector3(0.96, 0.34, 0.34), Vector3(0, 0.14, 0), WALL, Vector3.ZERO, false, COPPER)
	place(Vector3.ZERO)
	for k in 10:
		var a := TAU * k / 10.0 + 0.3
		var at := Vector3(cos(a), 0, sin(a)) * rng.randf_range(27, 36)
		var h := rng.randf_range(9.0, 17.0)
		lathe([Vector2(1.5, 0), Vector2(1.0, h), Vector2(1.25, h + 0.5), Vector2(1.0, h + 0.6)], at, [WALL, BEAM, BEAM], 10)
		if k % 2 == 0:
			drift(Color(0.40, 0.28, 0.36, 0.40), 9, Vector3(0.3, 0.1, 0.3), at + Vector3(0, h + 0.8, 0), Vector3(0.45, 1, 0.1), 1.6, 3.6, 6.0)
	var spec := {"wall": Color("4a303c"), "beam": BEAM, "roof": PATINA, "gable": WALL, "pane": Color("ffb468"), "lit": 0.7, "hip": 0.8}
	for k in 16:
		var a := TAU * k / 16.0
		house(Vector3(cos(a), 0, sin(a)) * rng.randf_range(24.0, 28.0), -a + PI / 2, Vector3(rng.randf_range(5, 8), rng.randf_range(3.4, 6.0), 4.4), 2.0, spec, 4)
	skyline(64.0, -2.0, 9.0, 18.0, Color("3a2a48"), 36)
	drift(Color("ffa04a"), 44, Vector3(9, 0.6, 9), Vector3(0, 0.5, 0), Vector3(0.1, 1, 0.1), 0.9, 0.032, 4.5, Vector3.ZERO, 0.8)


## Two-tier hall with a glowing gate, repeated on all four sides.
func _hall(turn: float) -> void:
	place(Vector3(0, 0, -13.5).rotated(Vector3.UP, turn), turn)
	box(Vector3(13.0, 0.7, 6.4), Vector3(0, 0.35, 0), Color("77505a"))
	for k in 4:
		box(Vector3(5.0, 0.17, 0.42), Vector3(0, 0.09 + k * 0.17, 4.6 - k * 0.42), Color("8d626a"))
	box(Vector3(11.4, 4.0, 4.6), Vector3(0, 2.7, -0.4), WALL)
	for x: float in [-5.4, -3.2, -1.5, 1.5, 3.2, 5.4]:
		lathe([Vector2(0.27, 0.7), Vector2(0.23, 4.5)], Vector3(x, 0, 2.5), Color("a8443c"), 10)
		box(Vector3(0.70, 0.24, 0.70), Vector3(x, 4.55, 2.5), COPPER)
	box(Vector3(2.5, 3.1, 0.12), Vector3(0, 2.25, 1.94), BEAM)
	box(Vector3(1.9, 2.6, 0.12), Vector3(0, 2.0, 2.00), HOT, Vector3.ZERO, true)
	for x: float in [-0.48, 0.48]:
		box(Vector3(0.10, 2.6, 0.16), Vector3(x, 2.0, 2.03), BEAM)
	for x: float in [-4.3, -2.35, 2.35, 4.3]:
		box(Vector3(1.0, 1.3, 0.10), Vector3(x, 2.5, 1.94), Color("ffb060"), Vector3.ZERO, true)
		for g: float in [-0.25, 0.0, 0.25]:
			box(Vector3(0.06, 1.3, 0.14), Vector3(x + g, 2.5, 1.96), BEAM)
	_eaves(Vector3(0, 4.7, 0), Vector2(14.6, 8.0), 1.5, 4.2)
	box(Vector3(6.4, 1.5, 2.8), Vector3(0, 6.7, 0), WALL)
	for x: float in [-2.2, 0.0, 2.2]:
		box(Vector3(1.3, 0.8, 0.10), Vector3(x, 6.8, 1.42), Color("ffb060"), Vector3.ZERO, true)
	_eaves(Vector3(0, 7.4, 0), Vector2(9.2, 5.4), 1.9, 1.7)
	place(Vector3.ZERO)


## Copper roof with lifted corners and a patina edge.
func _eaves(at: Vector3, size: Vector2, h: float, ridge: float) -> void:
	var w := size.x * 0.5
	var d := size.y * 0.5
	var c := [Vector3(-w, 0.40, -d), Vector3(0, 0, -d), Vector3(w, 0.40, -d), Vector3(w, 0, 0), Vector3(w, 0.40, d), Vector3(0, 0, d), Vector3(-w, 0.40, d), Vector3(-w, 0, 0)]
	var t := [Vector3(-ridge, h, 0), Vector3(0, h, 0), Vector3(ridge, h, 0), Vector3(ridge, h, 0), Vector3(ridge, h, 0), Vector3(0, h, 0), Vector3(-ridge, h, 0), Vector3(-ridge, h, 0)]
	for i in 8:
		var j := (i + 1) % 8
		quad(at + c[i], at + c[j], at + t[j], at + t[i], COPPER, at - Vector3(0, 2, 0))
		quad(at + c[i], at + c[j], at + c[j] - Vector3(0, 0.22, 0), at + c[i] - Vector3(0, 0.22, 0), PATINA, at)
	box(Vector3(ridge * 2.0 + 0.4, 0.24, 0.26), at + Vector3(0, h + 0.06, 0), PATINA)


func _brazier(at: Vector3, glows: bool) -> void:
	place(at)
	for k in 3:
		var a := TAU * k / 3.0
		beam(Vector3(cos(a), 0, sin(a)) * 0.34, Vector3(cos(a), 0, sin(a)) * 0.16 + Vector3(0, 0.95, 0), 0.035, BEAM)
	lathe([Vector2(0.12, 0.86), Vector2(0.36, 1.02), Vector2(0.42, 1.20), Vector2(0.34, 1.18)], Vector3.ZERO, [COPPER, COPPER, HOT], 10)
	place(Vector3.ZERO)
	fire_bowl(at + Vector3(0, 1.10, 0), 1.35)
	if glows:
		lamp(at + Vector3(0, 1.6, 0), Color("ff9a50"), 1.5, 5.5)


func _drum(at: Vector3, yaw: float) -> void:
	place(at, yaw)
	for x: float in [-0.9, 0.9]:
		beam(Vector3(x, 0, -0.3), Vector3(x * 0.8, 2.0, 0), 0.09, BEAM, 6)
		beam(Vector3(x, 0, 0.5), Vector3(x * 0.8, 1.6, 0), 0.07, BEAM, 6)
	place(Vector3.ZERO)
	open()
	lathe([Vector2(0.0, -0.52), Vector2(0.86, -0.52), Vector2(1.04, 0.0), Vector2(0.86, 0.52), Vector2(0.0, 0.52)], Vector3.ZERO, [Color("ecd9b4"), Color("a8343a"), Color("a8343a"), Color("ecd9b4")], 18, false, Vector3(PI / 2, 0, 0))
	for z: float in [-0.50, 0.50]:
		hoop(0.88, 0.05, COPPER, Vector3.ZERO, Vector3(0, 0, z), 20)
	var drum := close(self, at + Vector3(0, 1.75, 0))
	drum.rotation.y = yaw
	swing(drum, 0, 0.012, 2.0)


func _banner(at: Vector3, yaw: float) -> void:
	place(at, yaw)
	beam(Vector3.ZERO, Vector3(0, 5.2, 0), 0.06, BEAM, 6)
	beam(Vector3(-0.1, 5.0, 0), Vector3(0.95, 5.0, 0), 0.04, COPPER)
	for k in 5:
		quad(Vector3(0.10, 4.95 - k * 0.6, 0.02), Vector3(0.88, 4.95 - k * 0.6, 0.02), Vector3(0.88, 4.35 - k * 0.6, 0.02), Vector3(0.10, 4.35 - k * 0.6, 0.02), Color(Color("b23a44") if k % 2 == 0 else Color("e6b45c"), 1.0 - k * 0.05), Vector3(0.5, 4.0, -4))
	place(Vector3.ZERO)
