extends Node3D
## Owns one fighter model and drives its skeleton from a pose dictionary.
## Bone rotations are tracked as deltas from rest, which keeps the IK independent of bone roll.

const TOON := preload("res://view/toon.gdshader")
const OUTLINE := preload("res://view/outline.gdshader")
const GLOW := preload("res://view/glow.gdshader")
const ORDER: Array[String] = ["root", "hips", "spine", "chest", "neck", "head", "hair1", "hair2",
	"clavicle_l", "upperarm_l", "forearm_l", "hand_l", "clavicle_r", "upperarm_r", "forearm_r", "hand_r",
	"thigh_l", "shin_l", "foot_l", "toe_l", "thigh_r", "shin_r", "foot_r", "toe_r"]
const ANKLE := 0.09

var skeleton: Skeleton3D
var body_material: ShaderMaterial
var eye_material: ShaderMaterial
var mark_material: ShaderMaterial
var _model: Node3D
var _index: Dictionary = {}
var _parent: Dictionary = {}
var _rest: Dictionary = {}
var _turn: Dictionary = {}
var _at: Dictionary = {}


func setup(model: Node3D) -> void:
	_model = model
	add_child(model)
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	body_material = ShaderMaterial.new()
	body_material.shader = TOON
	var line := ShaderMaterial.new()
	line.shader = OUTLINE
	body_material.next_pass = line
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
	_place("hair1", _turn["head"])
	_place("hair2", _turn["head"])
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
	_commit()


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
