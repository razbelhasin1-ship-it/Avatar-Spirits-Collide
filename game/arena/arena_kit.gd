extends Node3D
## Scenery toolkit shared by all eight courts. Static shapes are merged into one mesh with two surfaces,
## so a whole court costs a handful of draw calls. Each court overrides `_build` and `_answer`.

const SCENERY := preload("res://arena/scenery.gdshader")
const LIT := preload("res://arena/lit.gdshader")
const SKY := preload("res://arena/sky.gdshader")
const MOTE := preload("res://arena/mote.gdshader")
const NOISE := """
float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
varying vec3 world;
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
"""

var outline := PackedVector2Array()
var reduced := false  ## Fewer ambient particles on slower phones.
var rng := RandomNumberGenerator.new()
var scenery := ShaderMaterial.new()
var lit := ShaderMaterial.new()
var time := 0.0

## Triangles collected for one material. Members, not casts: `as PackedVector3Array` would edit a copy.
class Coat:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()


## A part being built: painted surface, glowing surface and the current placement.
class Part:
	var painted := Coat.new()
	var glowing := Coat.new()
	var at := Transform3D.IDENTITY


var _stack: Array[Part] = []
var _swing: Array[Dictionary] = []
var _turning: Array[Dictionary] = []
var _puffs: Array[CPUParticles3D] = []
var _next_puff := 0


func setup(floor_plan: PackedVector2Array, fewer := false) -> void:
	outline = floor_plan
	reduced = fewer
	rng.seed = 20
	scenery.shader = SCENERY
	lit.shader = LIT
	open()
	_build()
	close(self)
	for i in 6:
		var p := _emitter(Color.WHITE, 26, Vector3(0.35, 0.15, 0.35), Vector3.ZERO, Vector3.UP, 1.0, 1.0, 0.9)
		var m: ShaderMaterial = (p.mesh as QuadMesh).material
		m.set_shader_parameter("hard", 0.25)
		m.set_shader_parameter("clear", 2.0)
		p.preprocess = 0.0
		p.one_shot = true
		p.emitting = false
		p.explosiveness = 0.9
		p.spread = 55.0
		add_child(p)
		_puffs.append(p)


## Courts fill these in.
func _build() -> void:
	pass


## Loose material of this court: what the wind lifts and what stone breaks out of it.
var loose := Color("e8eef6")
var rubble := Color("9aa4b4")


func _answer(element: int, at: Vector3, force: float) -> void:
	match element:
		0: puff(at, loose, int(14 * force), 3.2, Vector3(0, -1.6, 0), 0.06)
		1: puff(at, Color("cdeef0"), int(18 * force), 3.4, Vector3(0, -8, 0), 0.055)
		2: puff(at, rubble, int(16 * force), 3.0, Vector3(0, -10, 0), 0.09)
		3: puff(at, Color("ffb050"), int(16 * force), 2.6, Vector3(0, 2.0, 0), 0.05)


func _process(delta: float) -> void:
	time += delta
	for s in _swing:
		s.kick = lerpf(float(s.kick), 0.0, 1.0 - exp(-1.6 * delta))
		(s.node as Node3D).rotation[int(s.axis)] = float(s.rest) + sin(time * float(s.speed) + float(s.phase)) * float(s.size) + sin(time * 7.0) * float(s.kick)
	for t in _turning:
		(t.node as Node3D).rotate_object_local(t.axis, float(t.speed) * delta)


## Where the camera is looking, so scenery in front of it can dissolve.
func look(at: Vector3) -> void:
	scenery.set_shader_parameter("focus", at)
	lit.set_shader_parameter("focus", at)


## An attack reached the edge or a heavy one landed here.
func respond(element: int, at: Vector3, force := 1.0) -> void:
	for s in _swing:
		var d := (s.node as Node3D).global_position.distance_to(at)
		if d < 4.5:
			s.kick = maxf(float(s.kick), force * 0.55 * (1.0 - d / 4.5))
	_answer(element, at, force)


# ---------------------------------------------------------------- mesh building

func open() -> void:
	_stack.append(Part.new())


## Finishes the current part and returns it as a node, so it can move on its own.
func close(parent: Node3D, at := Vector3.ZERO, shadows := true) -> MeshInstance3D:
	var part: Part = _stack.pop_back()
	var mesh := ArrayMesh.new()
	for skin: Coat in [part.painted, part.glowing]:
		if skin.points.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = skin.points
		arrays[Mesh.ARRAY_NORMAL] = skin.normals
		arrays[Mesh.ARRAY_COLOR] = skin.colors
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, scenery if skin == part.painted else lit)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func place(at: Vector3, yaw := 0.0, size := 1.0, tilt := 0.0) -> void:
	_stack[-1].at = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, tilt) * Basis.from_scale(Vector3.ONE * size), at)


func _emit(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, color: Color, glow: bool) -> void:
	var part := _stack[-1]
	var skin := part.glowing if glow else part.painted
	var turn := part.at.basis.orthonormalized()
	skin.points.push_back(part.at * a)
	skin.points.push_back(part.at * b)
	skin.points.push_back(part.at * c)
	skin.normals.push_back(turn * na)
	skin.normals.push_back(turn * nb)
	skin.normals.push_back(turn * nc)
	for i in 3:
		skin.colors.push_back(color)


## Flat quad. It is wound to face away from `inside`.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, inside: Vector3, glow := false) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		n = (c - a).cross(d - a)
	n = n.normalized()
	if n.dot((a + b + c + d) * 0.25 - inside) < 0.0:
		n = -n
		var t := b
		b = d
		d = t
	var tone := color if glow else color.lightened(rng.randf() * 0.05)
	tone.a = color.a
	_emit(a, c, b, n, n, n, tone, glow)
	_emit(a, d, c, n, n, n, tone, glow)


func box(size: Vector3, at: Vector3, color: Color, turn := Vector3.ZERO, glow := false, top := Color(0, 0, 0, 0)) -> void:
	var b := Basis.from_euler(turn)
	var p: Array[Vector3] = []
	for i in 8:
		p.append(at + b * (Vector3(-0.5 if i & 1 == 0 else 0.5, -0.5 if i & 2 == 0 else 0.5, -0.5 if i & 4 == 0 else 0.5) * size))
	for f: Array in [[0, 1, 3, 2], [4, 5, 7, 6], [0, 1, 5, 4], [2, 3, 7, 6], [0, 2, 6, 4], [1, 3, 7, 5]]:
		quad(p[f[0]], p[f[1]], p[f[2]], p[f[3]], top if top.a > 0.0 and f == [2, 3, 7, 6] else color, at, glow)


## Gabled roof: ridge along X.
func roof(size: Vector3, at: Vector3, color: Color, gable: Color, overhang := 0.0) -> void:
	var w := size.x * 0.5
	var d := size.z * 0.5
	var ridge := [at + Vector3(-w + overhang, size.y, 0), at + Vector3(w - overhang, size.y, 0)]
	var c := [at + Vector3(-w, 0, -d), at + Vector3(w, 0, -d), at + Vector3(w, 0, d), at + Vector3(-w, 0, d)]
	quad(c[0], c[1], ridge[1], ridge[0], color, at)
	quad(c[2], c[3], ridge[0], ridge[1], color, at)
	quad(c[1], c[2], ridge[1], ridge[1], gable, at)
	quad(c[3], c[0], ridge[0], ridge[0], gable, at)


## Turned shape. profile = [Vector2(radius, height)...], bottom to top.
func lathe(profile: Array, at: Vector3, color: Variant, sides := 10, glow := false, turn := Vector3.ZERO, squash := 1.0) -> void:
	var b := Basis.from_euler(turn)
	for r in profile.size() - 1:
		var p: Vector2 = profile[r]
		var q: Vector2 = profile[r + 1]
		var slope := Vector2(q.y - p.y, p.x - q.x).normalized()
		var tone: Color = color[mini(r, (color as Array).size() - 1)] if color is Array else color
		for s in sides:
			var pts: Array[Vector3] = []
			var nrm: Array[Vector3] = []
			for a: float in [TAU * s / sides, TAU * (s + 1) / sides]:
				var dir := Vector3(cos(a), 0, sin(a) * squash)
				pts.append_array([at + b * (dir * p.x + Vector3(0, p.y, 0)), at + b * (dir * q.x + Vector3(0, q.y, 0))])
				nrm.append(b * Vector3(dir.x * slope.x, slope.y, dir.z * slope.x).normalized())
			_emit(pts[0], pts[2], pts[3], nrm[0], nrm[1], nrm[1], tone, glow)
			_emit(pts[0], pts[3], pts[1], nrm[0], nrm[1], nrm[0], tone, glow)


## Straight beam between two points.
func beam(a: Vector3, b: Vector3, r: float, color: Color, sides := 4, tip := -1.0, glow := false) -> void:
	tube([a, b], [r, r if tip < 0.0 else tip], color, sides, glow)


## Smooth tube through points.
func tube(pts: Array, radii: Array, color: Color, sides := 8, glow := false) -> void:
	var rings: Array = []
	var side := Vector3.RIGHT
	for i in pts.size():
		var d: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized()
		var u := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized()
		if i > 0 and u.dot(side) < 0.0:
			u = -u
		side = u
		var ring: Array[Vector3] = []
		for k in sides + 1:
			ring.append(u * cos(TAU * k / sides) + u.cross(d) * sin(TAU * k / sides))
		rings.append(ring)
	for i in pts.size() - 1:
		for k in sides:
			var n0: Vector3 = rings[i][k]
			var n1: Vector3 = rings[i][k + 1]
			var m0: Vector3 = rings[i + 1][k]
			var m1: Vector3 = rings[i + 1][k + 1]
			var a: Vector3 = pts[i] + n0 * float(radii[i])
			var b: Vector3 = pts[i] + n1 * float(radii[i])
			var c: Vector3 = pts[i + 1] + m1 * float(radii[i + 1])
			var d: Vector3 = pts[i + 1] + m0 * float(radii[i + 1])
			_emit(a, c, b, n0, m1, n1, color, glow)
			_emit(a, d, c, n0, m0, m1, color, glow)


## Upright plate following a convex outline.
func slab(points: PackedVector2Array, y0: float, y1: float, side: Color, top: Variant = null) -> void:
	var mid := Vector3(0, (y0 + y1) * 0.5, 0)
	for i in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		quad(Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y), side, mid)
		if top is Color:
			quad(Vector3(0, y1, 0), Vector3(a.x, y1, a.y), Vector3(b.x, y1, b.y), Vector3(0, y1, 0), top, Vector3(0, y0 - 1.0, 0))


## Low-poly lump for boulders, bushes, snow caps and far hills.
func lump(at: Vector3, size: Vector3, color: Color, rough := 0.22, glow := false) -> void:
	var rows := 4
	var cols := 7
	var pts: Array = []
	for r in rows + 1:
		var row: Array[Vector3] = []
		var v := PI * r / rows
		for c in cols:
			var a := TAU * (c + 0.5 * (r % 2)) / cols
			var k := 1.0 + rng.randf_range(-rough, rough)
			row.append(at + Vector3(sin(v) * cos(a), cos(v), sin(v) * sin(a)) * size * (k if r > 0 and r < rows else 1.0))
		pts.append(row)
	for r in rows:
		for c in cols:
			var e := (c + 1) % cols
			quad(pts[r][c], pts[r][e], pts[r + 1][e], pts[r + 1][c], color, at, glow)


## Pointed boat hull lying along X.
func hull(at: Vector3, size: Vector3, color: Color, inner: Color) -> void:
	var rim: Array[Vector3] = []
	var keel: Array[Vector3] = []
	for i in 12:
		var a := TAU * i / 12.0
		var x := cos(a)
		var z := sin(a) * (1.0 - 0.55 * x * x)
		rim.append(at + Vector3(x * size.x * 0.5, size.y * (0.80 + 0.25 * x * x), z * size.z * 0.5))
		keel.append(at + Vector3(x * size.x * 0.40, 0, z * size.z * 0.24))
	for i in 12:
		var j := (i + 1) % 12
		quad(keel[i], keel[j], rim[j], rim[i], color, at + Vector3(0, size.y * 0.4, 0))
		quad(rim[i], rim[j], at + Vector3(0, size.y * 0.62, 0), at + Vector3(0, size.y * 0.62, 0), inner, at - Vector3(0, 3, 0))


## Timber house: plinth, framed walls, lit windows and an overhanging gable. `spec` colours: wall, beam, roof, gable, pane.
func house(at: Vector3, yaw: float, size: Vector3, roof_height: float, spec: Dictionary, windows := 3) -> void:
	place(at, yaw)
	box(size, Vector3(0, size.y * 0.5, 0), spec.wall)
	var w := size.x * 0.5
	var d := size.z * 0.5
	for x: float in [-w, w]:
		for z: float in [-d, d]:
			box(Vector3(0.22, size.y, 0.22), Vector3(x, size.y * 0.5, z), spec.beam)
	box(Vector3(size.x + 0.2, 0.2, size.z + 0.2), Vector3(0, size.y * 0.56, 0), spec.beam)
	roof(Vector3(size.x + 1.1, roof_height, size.z + 1.3), Vector3(0, size.y, 0), spec.roof, spec.gable, float(spec.get("hip", 0.0)))
	box(Vector3(size.x + 1.2 - 2.0 * float(spec.get("hip", 0.0)), 0.18, 0.22), Vector3(0, size.y + roof_height, 0), spec.beam)
	for i in windows:
		var x := lerpf(-w * 0.68, w * 0.68, (i + 0.5) / windows)
		var y := size.y * (0.33 if i % 2 == 0 else 0.76)
		for z: float in [d + 0.03, -d - 0.03]:
			var on := rng.randf() < float(spec.get("lit", 0.6))
			box(Vector3(0.62, 0.78, 0.05), Vector3(x, y, z), spec.beam)
			box(Vector3(0.44, 0.60, 0.09), Vector3(x, y, z), spec.pane if on else (spec.beam as Color).darkened(0.35), Vector3.ZERO, on)
	place(Vector3.ZERO)


## Jagged distant skyline all the way round, so the view holds up from every angle.
func skyline(radius: float, base: float, low: float, high: float, color: Color, count := 40, sharp := 1.0) -> void:
	var tops: Array[float] = []
	for i in count:
		tops.append(lerpf(low, high, pow(rng.randf(), sharp)))
	for i in count:
		var a := TAU * i / count
		var b := TAU * (i + 1) / count
		var p := Vector3(cos(a), 0, sin(a)) * radius
		var q := Vector3(cos(b), 0, sin(b)) * radius
		quad(p + Vector3(0, base, 0), q + Vector3(0, base, 0), q + Vector3(0, base + tops[(i + 1) % count], 0), p + Vector3(0, base + tops[i], 0), color, p * 2.0 + Vector3(0, base, 0))


## Closed ring, for wheels, hoops and instruments.
func hoop(radius: float, thick: float, color: Color, turn := Vector3.ZERO, at := Vector3.ZERO, sides := 28, glow := false) -> void:
	var pts: Array = []
	var radii: Array = []
	for i in sides + 1:
		var a := TAU * i / sides
		pts.append(at + Basis.from_euler(turn) * (Vector3(cos(a), sin(a), 0) * radius))
		radii.append(thick)
	tube(pts, radii, color, 6, glow)


## Thin upright blades that bend in the wind: reeds, grass, hanging leaves.
func blades(at: Vector3, count: int, spread: float, height: float, color: Color, down := false) -> void:
	for i in count:
		var p := at + Vector3(rng.randf_range(-spread, spread), 0, rng.randf_range(-spread, spread))
		var h := height * rng.randf_range(0.7, 1.15) * (-1.0 if down else 1.0)
		var side := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * PI) * rng.randf_range(0.012, 0.030)
		var lean := Vector3(rng.randf_range(-0.12, 0.12), 0, rng.randf_range(-0.12, 0.12)) * absf(h)
		var tone := color.lightened(rng.randf() * 0.16)
		var tip := Color(tone.lightened(0.10), 0.55)
		var n := side.cross(Vector3.UP).normalized()
		var part := _stack[-1]
		part.painted.points.append_array([part.at * (p - side), part.at * (p + side), part.at * (p + lean + Vector3(0, h, 0))])
		part.painted.normals.append_array([n, n, n])
		part.painted.colors.append_array([tone, tone, tip])


# ---------------------------------------------------------------- surfaces, sky and light

func shader(code: String, params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = code
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m


## The fighting floor, a little larger than the outline, with its own material.
func ground(points: PackedVector2Array, y: float, mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for i in points.size():
		for p: Vector2 in [Vector2.ZERO, points[i], points[(i + 1) % points.size()]] if (points[i]).cross(points[(i + 1) % points.size()]) > 0.0 else [Vector2.ZERO, points[(i + 1) % points.size()], points[i]]:
			st.set_normal(Vector3.UP)
			st.set_uv(p)
			st.add_vertex(Vector3(p.x, y, p.y))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func grown(by: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in outline:
		out.append(p + p.normalized() * by)
	return out


func disc(radius: float, sides := 40) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in sides:
		out.append(Vector2.from_angle(TAU * i / sides) * radius)
	return out


## Evenly spaced points just outside the boundary: [position, yaw facing the centre].
func edge(count: int, out: float) -> Array:
	var lengths := 0.0
	for i in outline.size():
		lengths += outline[i].distance_to(outline[(i + 1) % outline.size()])
	var spots: Array = []
	var walked := 0.0
	var want := lengths / count * 0.5
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var n := Vector2(b.y - a.y, a.x - b.x).normalized()
		if n.dot(a) < 0.0:
			n = -n
		while want <= walked + a.distance_to(b) and spots.size() < count:
			var p := a.lerp(b, (want - walked) / maxf(0.001, a.distance_to(b))) + n * out
			spots.append([Vector3(p.x, 0, p.y), atan2(-n.x, -n.y)])
			want += lengths / count
		walked += a.distance_to(b)
	return spots


func atmosphere(sky: Dictionary, ambient: Color, ambient_energy: float, fog: Color, density: float) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.sky.process_mode = Sky.PROCESS_MODE_QUALITY
	var m := ShaderMaterial.new()
	m.shader = SKY
	for k: String in sky:
		m.set_shader_parameter(k, sky[k])
	env.sky.sky_material = m
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = ambient
	env.ambient_light_energy = ambient_energy
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled = density > 0.0
	env.fog_light_color = fog
	env.fog_density = density
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


func sun(from: Vector3, color: Color, energy: float, shadows := true) -> void:
	var l := DirectionalLight3D.new()
	l.look_at_from_position(from, Vector3.ZERO)
	l.light_color = color
	l.light_energy = energy
	l.shadow_enabled = shadows
	l.directional_shadow_max_distance = 24.0
	l.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	l.shadow_blur = 1.2
	add_child(l)


func lamp(at: Vector3, color: Color, energy: float, reach: float, parent: Node3D = null) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = at
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	(parent if parent else self).add_child(l)
	return l


func swing(node: Node3D, axis := 2, size := 0.06, speed := 1.3) -> void:
	_swing.append({"node": node, "axis": axis, "rest": node.rotation[axis], "size": size, "speed": speed, "phase": rng.randf() * TAU, "kick": 0.0})


func turning(node: Node3D, axis: Vector3, speed: float) -> void:
	_turning.append({"node": node, "axis": axis, "speed": speed})


func water(points: PackedVector2Array, y: float, deep: Color, pale: Color, speed := 1.0, glint := Color(1, 1, 1)) -> MeshInstance3D:
	return ground(points, y, shader("shader_type spatial;" + NOISE + """
uniform vec3 deep : source_color; uniform vec3 pale : source_color; uniform vec3 glint : source_color; uniform float speed;
void fragment() {
	vec2 p = world.xz;
	float a = noise(p * 0.55 + vec2(TIME * 0.16, TIME * 0.09) * speed);
	float b = noise(p * vec2(1.3, 2.4) - vec2(TIME * 0.22, 0.0) * speed);
	float line = smoothstep(0.06, 0.0, abs(a - b) - 0.015) * smoothstep(34.0, 6.0, length(p));
	ALBEDO = mix(deep, pale, a * 0.55 + b * 0.25) + glint * line * 0.35;
	ROUGHNESS = 0.6; SPECULAR = 0.2;
}""", {"deep": deep, "pale": pale, "glint": glint, "speed": speed}))


## Slow ambient particles: snow, leaves, embers, spray, salt dust.
func drift(color: Color, amount: int, extent: Vector3, at: Vector3, dir: Vector3, speed: float, size := 0.035, life := 7.0, weight := Vector3.ZERO, glow := 0.0, leaf := false) -> CPUParticles3D:
	var p := _emitter(color, amount, extent, at, dir, speed, size, life, weight, glow, leaf)
	add_child(p)
	return p


## Configured but not yet in the scene, so nothing is emitted by accident.
func _emitter(color: Color, amount: int, extent: Vector3, at: Vector3, dir: Vector3, speed: float, size: float, life: float, weight := Vector3.ZERO, glow := 0.0, leaf := false) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	@warning_ignore("integer_division")
	p.amount = maxi(6, amount / 3) if reduced else amount
	p.lifetime = life
	p.preprocess = life
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = extent
	p.position = at
	p.direction = dir
	p.spread = 14.0
	p.gravity = weight
	p.initial_velocity_min = speed * 0.6
	p.initial_velocity_max = speed * 1.2
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.4
	p.color = color
	p.mesh = _mote(size, glow, leaf)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


func _mote(size: float, glow: float, leaf := false) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size * 1.5
	var m := ShaderMaterial.new()
	m.shader = MOTE
	m.set_shader_parameter("glow", glow)
	m.set_shader_parameter("leaf", 1.0 if leaf else 0.0)
	# Vapour is soft all through; flakes and sparks keep a readable core.
	m.set_shader_parameter("hard", 0.7 if leaf else 0.35 if size < 0.2 else 0.0)
	m.set_shader_parameter("clear", 2.6 + size * 2.0)
	q.material = m
	return q


## Puff that answers an attack: spray, dust, embers.
func puff(at: Vector3, color: Color, amount := 18, speed := 3.0, weight := Vector3(0, -6, 0), size := 0.07) -> void:
	var p := _puffs[_next_puff]
	_next_puff = (_next_puff + 1) % _puffs.size()
	p.position = at
	p.color = color
	p.gravity = weight
	p.initial_velocity_min = speed * 0.6
	p.initial_velocity_max = speed * 1.2
	p.scale_amount_min = size * (0.5 + 0.02 * amount)
	p.scale_amount_max = size * (1.4 + 0.02 * amount)
	p.restart()


func fire_bowl(at: Vector3, size: float) -> void:
	open()
	for i in 5:
		var a := TAU * i / 5.0
		beam(Vector3(cos(a), 0, sin(a)) * 0.16 * size, Vector3(cos(a + 0.5) * 0.05, 0.42 + 0.10 * (i % 2), sin(a + 0.5) * 0.05) * size, 0.085 * size, Color("ff8a3a") if i % 2 == 0 else Color("ffc25a"), 5, 0.004, true)
	swing(close(self, at, false), 0, 0.10, 5.0)
