extends Node3D
## Owns one fighter model and drives its skeleton from a pose dictionary.
## Bone rotations are tracked as deltas from rest, which keeps the IK independent of bone roll.

const TOON := preload("res://view/toon.gdshader")
const OUTLINE := preload("res://view/outline.gdshader")
const GLOW := preload("res://view/glow.gdshader")
const ORDER: Array[String] = ["root", "hips", "spine", "chest", "neck", "head", "hair1", "hair2", "skirt_f", "skirt_b", "cape",
	"clavicle_l", "upperarm_l", "forearm_l", "hand_l", "clavicle_r", "upperarm_r", "forearm_r", "hand_r",
	"thigh_l", "shin_l", "foot_l", "toe_l", "thigh_r", "shin_r", "foot_r", "toe_r"]
const ANKLE := 0.09

const GRIP := 0.50  ## Distance from the butt of a staff to the rear hand.

var skeleton: Skeleton3D
var weapon := ""
var guard_open := 0.0  ## How far the folding bucklers are fanned out.
var body_material: ShaderMaterial
var eye_material: ShaderMaterial
var mark_material: ShaderMaterial
var _model: Node3D
var _index: Dictionary = {}
var _parent: Dictionary = {}
var _rest: Dictionary = {}
var _turn: Dictionary = {}
var _at: Dictionary = {}
var _staff: Node3D
var _staff_dir := Vector3(0.1, 0.4, 0.9).normalized()
var _flip := {"l": 1.0, "r": 1.0}
var _plates: Array[Node3D] = []
var _fan := 0.0
var _last := Vector3.INF
var _swing := Vector2.ZERO
var _swing_speed := Vector2.ZERO
var _flare := 0.0
var _last_yaw := 0.0


## spec: {height, weapon, alt}. `alt` is the second palette for mirror matches.
func setup(model: Node3D, spec := {}) -> void:
	_model = model
	model.scale = Vector3.ONE * float(spec.get("height", 1.0))
	add_child(model)
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	body_material = ShaderMaterial.new()
	body_material.shader = TOON
	var line := ShaderMaterial.new()
	line.shader = OUTLINE
	body_material.next_pass = line
	body_material.set_shader_parameter("swap", 1.0 if spec.get("alt", false) else 0.0)
	body_material.set_shader_parameter("second", spec.get("second", Vector3(0.4, 0.8, 0.85)))
	eye_material = ShaderMaterial.new()
	eye_material.shader = GLOW
	mark_material = ShaderMaterial.new()
	mark_material.shader = GLOW
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			match mi.mesh.surface_get_material(s).resource_name:
				"eye":
					mi.set_surface_override_material(s, eye_material)
				"mark":
					mi.set_surface_override_material(s, mark_material)
				_:
					mi.set_surface_override_material(s, body_material)
	for b in ORDER:
		var i := skeleton.find_bone(b)
		_index[b] = i
		_rest[b] = skeleton.get_bone_global_rest(i)
		var p := skeleton.get_bone_parent(i)
		_parent[b] = skeleton.get_bone_name(p) if p >= 0 else ""
	weapon = spec.get("weapon", "")
	if weapon.ends_with("staff"):
		_staff = _prop(weapon)
	elif weapon == "bucklers":
		for side in 2:
			var plate := Node3D.new()
			skeleton.add_child(plate)
			for i in 7:
				var blade := _prop("slat", plate)
				blade.position.z = -0.003 * i
			_plates.append(plate)


func _prop(file: String, parent: Node3D = null) -> Node3D:
	var n: Node3D = (load("res://assets/fighters/%s.glb" % file) as PackedScene).instantiate()
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			mi.set_surface_override_material(s, body_material)
	(parent if parent else skeleton).add_child(n)
	return n


## Brief white flash on a clean hit.
func set_flash(amount: float) -> void:
	body_material.set_shader_parameter("flash", amount)


## World position of the far end of a staff, which is the end that strikes.
func staff_tip() -> Vector3:
	return _staff.global_transform * Vector3(0, 1.62, 0) if _staff else bone_position("hand_l")


## White light for the ultimate state. Fighters without markings simply have no mark surface.
func set_power(amount: float) -> void:
	eye_material.set_shader_parameter("power", amount)
	mark_material.set_shader_parameter("power", amount)


## Whole-body pitch for launches and knockdowns, lifted so the back rests on the floor.
func set_body_pitch(angle: float) -> void:
	_model.rotation.x = angle
	_model.position.y = 0.13 * clampf(absf(angle) / 1.48, 0.0, 1.0)


func bone_position(bone: String) -> Vector3:
	return skeleton.global_transform * (_at.get(bone, _rest[bone].origin) as Vector3)


## Call only while inside the scene tree; the skeleton ignores poses set before that.
func apply_pose(p: Dictionary, look_pitch := 0.0) -> void:
	var yaw: float = p.yaw
	var lean: float = p.lean
	var roll: float = p.roll
	_place("root", Basis.IDENTITY)
	_at["hips"] = (_rest["hips"].origin as Vector3) + (p.hip as Vector3)
	_turn["hips"] = Basis(Vector3.UP, yaw * 0.45) * Basis(Vector3.RIGHT, lean * 0.25)
	_at["hips"] = (_at["hips"] as Vector3) - Vector3(0, _reach_drop(p), 0)
	_place("spine", Basis(Vector3.UP, yaw * 0.70) * Basis(Vector3.RIGHT, lean * 0.60) * Basis(Vector3.BACK, roll * 0.5))
	_place("chest", Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, lean) * Basis(Vector3.BACK, roll))
	_place("neck", Basis(Vector3.UP, yaw * 0.45) * Basis(Vector3.RIGHT, lean * 0.55))
	_place("head", Basis(Vector3.UP, yaw * 0.12) * Basis(Vector3.RIGHT, look_pitch + lean * 0.15))
	var drag := clampf(_swing.x, -0.9, 0.9)
	var side_drag := Basis(Vector3.BACK, clampf(_swing.y, -0.6, 0.6))
	_place("hair1", (_turn["head"] as Basis) * Basis(Vector3.RIGHT, clampf(drag * 0.7, -0.15, 0.7)) * side_drag)
	_place("hair2", (_turn["hair1"] as Basis) * Basis(Vector3.RIGHT, clampf(drag * 0.6, -0.15, 0.6)) * side_drag)
	_place("cape", (_turn["chest"] as Basis) * Basis(Vector3.RIGHT, clampf(drag * 0.9 + _flare * 0.7 - lean * 0.5, -0.15, 1.1)) * side_drag)
	for side: String in ["l", "r"]:
		var k := 1.0 if side == "l" else -1.0
		_place("clavicle_" + side, _turn["chest"])
		_limb("upperarm_" + side, "forearm_" + side, "hand_" + side, p["h" + side], Vector3(0.65 * k, -1.0, -0.35))
		_turn["hand_" + side] = _turn["forearm_" + side]
		var foot: Vector3 = (p["f" + side] as Vector3) + Vector3(0, ANKLE, 0)
		_limb("thigh_" + side, "shin_" + side, "foot_" + side, foot, Vector3(0.30 * k, 0.1, 1.0))
		var lifted := smoothstep(0.10, 0.45, foot.y - ANKLE)
		var flat := Basis(Vector3.UP, (0.18 if side == "l" else -0.75) * (1.0 - lifted) * clampf(absf(yaw) + 0.3, 0.0, 1.0))
		_turn["foot_" + side] = Basis(Quaternion(flat).slerp(Quaternion((_turn["shin_" + side] as Basis).orthonormalized()), lifted))
		_place("toe_" + side, _turn["foot_" + side])
	# Thighs push the hem outward, so cloth opens around a lunge instead of being pierced by it.
	var hang := Basis(Vector3.UP, yaw * 0.45)
	var front := 0.0
	var back := 0.0
	for side: String in ["l", "r"]:
		var d: Vector3 = hang.inverse() * (((_at["shin_" + side] as Vector3) - (_at["thigh_" + side] as Vector3)).normalized())
		var pitch := atan2(d.z, -d.y)
		front = maxf(front, pitch)
		back = maxf(back, -pitch)
	_place("skirt_f", hang * Basis(Vector3.RIGHT, clampf(minf(drag * 0.6 - _flare, -front * 0.95), -1.5, 0.20)) * side_drag)
	_place("skirt_b", hang * Basis(Vector3.RIGHT, clampf(maxf(drag * 0.9 + _flare, back * 0.95), -0.20, 1.4)) * side_drag)
	if _staff:
		_hold_staff(float(p.get("spin", 0.0)))
	for i in _plates.size():
		_hold_plate(i)
	_commit()


## Cloth, hair and loose weapon parts follow the body with a damped spring. Call before apply_pose.
func sway(delta: float) -> void:
	if delta <= 0.0 or not is_inside_tree():
		return
	var now := bone_position("hips")
	if _last == Vector3.INF or now.distance_to(_last) > 2.0:
		_last = now
	var speed := (global_basis.inverse() * ((now - _last) / delta)).limit_length(7.0)
	_last = now
	var step := minf(delta, 0.033)
	var goal := Vector2(speed.z * 0.13, -speed.x * 0.10)
	_swing_speed += ((goal - _swing) * 130.0 - _swing_speed * 13.0) * step
	_swing += _swing_speed * step
	var yaw: float = (_turn.get("hips", Basis.IDENTITY) as Basis).get_euler().y + global_rotation.y
	var spun := absf(angle_difference(_last_yaw, yaw)) / delta
	_last_yaw = yaw
	_flare = lerpf(_flare, clampf(spun * 0.055 + maxf(0.0, -speed.y) * 0.10, 0.0, 0.55), 1.0 - exp(-10.0 * step))
	_fan = lerpf(_fan, guard_open, 1.0 - exp(-22.0 * step))
	if _staff:
		var reel := _staff.find_child("reel", true, false) as Node3D
		if reel:
			reel.rotation.y += step * (1.2 + speed.length() * 3.0 + spun * 1.5)


## Centre of the closed fist, in skeleton space.
func _palm(side: String) -> Vector3:
	return (_at["hand_" + side] as Vector3) + (_turn["hand_" + side] as Basis) * Vector3(0.066 if side == "l" else -0.066, -0.020, 0)


## The pole always runs through both fists, so every stance, block and stagger keeps a true two-handed grip.
## `spin` twirls it around the rear hand while the front hand lets go.
func _hold_staff(spin: float) -> void:
	var raw := (_at["hand_l"] as Vector3) - (_at["hand_r"] as Vector3)
	var trust := smoothstep(0.06, 0.26, raw.length())
	_staff_dir = _staff_dir.slerp(raw.normalized(), trust).normalized() if raw.length() > 0.02 else _staff_dir
	for pass_index in 2:
		for side: String in ["l", "r"]:
			var fore: Basis = _turn["forearm_" + side]
			var axis := fore * Vector3.BACK
			var along := axis.dot(_staff_dir)
			if along * float(_flip[side]) < -0.35:
				_flip[side] = signf(along)
			var bend := _arc(axis, _staff_dir * float(_flip[side]))
			_turn["hand_" + side] = Basis(Quaternion.IDENTITY.slerp(bend.get_rotation_quaternion(), minf(1.0, 1.2 / maxf(0.01, axis.angle_to(_staff_dir * float(_flip[side])))))) * fore
		var palms := _palm("l") - _palm("r")
		if palms.length() > 0.05:
			_staff_dir = _staff_dir.slerp(palms.normalized(), trust).normalized()
	var dir := _staff_dir
	var pivot := _palm("r")
	if absf(spin) > 0.001:
		dir = Basis((_turn["chest"] as Basis) * Vector3.BACK, spin) * dir
	var gap := _palm("l").distance_to(pivot)
	var hold := GRIP - maxf(0.0, gap - 0.95)
	var x := dir.cross(Vector3.BACK if absf(dir.z) < 0.9 else Vector3.UP).normalized()
	_staff.transform = Transform3D(Basis(x, dir, x.cross(dir)), pivot - dir * hold)


## Bucklers ride on the outside of each forearm and always face away from the body.
func _hold_plate(i: int) -> void:
	var side := "l" if i == 0 else "r"
	var k := 1.0 if i == 0 else -1.0
	var elbow: Vector3 = _at["forearm_" + side]
	var wrist: Vector3 = _at["hand_" + side]
	var along := (elbow - wrist).normalized()
	var out := (_turn["chest"] as Basis) * Vector3(0.75 * k, 0.25, 0.65)
	out = (out - along * out.dot(along)).normalized()
	_plates[i].transform = Transform3D(Basis(along.cross(-out), along, -out), wrist.lerp(elbow, 0.34) + out * 0.062)
	for n in _plates[i].get_child_count():
		var blade: Node3D = _plates[i].get_child(n)
		blade.rotation.z = lerpf((n - 3) * 0.05, (n - 3) * TAU / 7.0, _fan)
		blade.scale = Vector3.ONE * lerpf(0.82, 1.0, _fan)


## How far the pelvis must sink so both planted feet can touch the floor.
func _reach_drop(p: Dictionary) -> float:
	var drop := 0.0
	for side: String in ["l", "r"]:
		var foot: Vector3 = p["f" + side]
		if foot.y > 0.02:
			continue
		var thigh: Vector3 = _rest["thigh_" + side].origin
		var knee: Vector3 = _rest["shin_" + side].origin
		var ankle: Vector3 = _rest["foot_" + side].origin
		var leg := (thigh.distance_to(knee) + knee.distance_to(ankle)) * 0.99
		var joint: Vector3 = (_at["hips"] as Vector3) + (_turn["hips"] as Basis) * (thigh - (_rest["hips"].origin as Vector3))
		var flat := Vector2(foot.x - joint.x, foot.z - joint.z).length()
		drop = maxf(drop, joint.y - (foot.y + ANKLE + sqrt(maxf(0.0, leg * leg - flat * flat))))
	return drop


func _place(bone: String, turn: Basis) -> void:
	_turn[bone] = turn
	var parent: String = _parent[bone]
	if parent == "":
		_at[bone] = _rest[bone].origin
	else:
		_at[bone] = (_at[parent] as Vector3) + (_turn[parent] as Basis) * ((_rest[bone].origin as Vector3) - (_rest[parent].origin as Vector3))


func _arc(from: Vector3, to: Vector3) -> Basis:
	var axis := from.cross(to)
	if axis.length_squared() < 1e-9:
		return Basis.IDENTITY if from.dot(to) > 0.0 else Basis(Vector3.UP, PI)
	return Basis(axis.normalized(), from.angle_to(to))


func _limb(upper: String, lower: String, tip: String, target: Vector3, pole: Vector3) -> void:
	var base: Basis = _turn[_parent[upper]]
	_place(upper, base)
	var start: Vector3 = _at[upper]
	var bone_a: Vector3 = (_rest[lower].origin as Vector3) - (_rest[upper].origin as Vector3)
	var bone_b: Vector3 = (_rest[tip].origin as Vector3) - (_rest[lower].origin as Vector3)
	var la := bone_a.length()
	var lb := bone_b.length()
	var to := target - start
	var dist := clampf(to.length(), absf(la - lb) + 0.02, (la + lb) * 0.995)
	var dir := to.normalized()
	var bend := (pole - dir * pole.dot(dir)).normalized()
	var along := (la * la - lb * lb + dist * dist) / (2.0 * dist)
	var joint := start + dir * along + bend * sqrt(maxf(0.0, la * la - along * along))
	var finish := start + dir * dist
	_turn[upper] = _arc((base * bone_a).normalized(), (joint - start).normalized()) * base
	_at[lower] = joint
	_turn[lower] = _arc(((_turn[upper] as Basis) * bone_b).normalized(), (finish - joint).normalized()) * (_turn[upper] as Basis)
	_at[tip] = finish


func _commit() -> void:
	for bone in ORDER:
		var world: Basis = (_turn[bone] as Basis) * (_rest[bone].basis as Basis)
		var parent: String = _parent[bone]
		var frame := Basis.IDENTITY
		if parent != "":
			frame = (_turn[parent] as Basis) * (_rest[parent].basis as Basis)
		skeleton.set_bone_pose_rotation(_index[bone], (frame.inverse() * world).orthonormalized().get_rotation_quaternion())
		if bone == "hips":
			var origin: Vector3 = _at["root"]
			skeleton.set_bone_pose_position(_index[bone], frame.inverse() * ((_at[bone] as Vector3) - origin))
