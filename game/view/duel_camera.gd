extends Camera3D
## Three-quarter duel camera. It follows the line of combat, never the raw sides, so it cannot snap.

var shake := 0.0
var shake_scale := 1.0
var punch := 0.0  ## Closes in for a moment on a knockout.
var focus := Vector3(0, 1, 0)  ## What the scenery must not cover.
var _yaw := 0.0
var _mid := Vector3.ZERO
var _dist := 6.0
var _ready_once := false


func follow(a: Vector3, b: Vector3, big: float, delta: float) -> void:
	var line := Vector2(b.x - a.x, b.z - a.z)
	var sep := line.length()
	if sep > 0.2:
		# Two camera sides are valid; take the one nearer to where we already are.
		var want := atan2(-line.y, line.x)
		if absf(angle_difference(_yaw, want)) > PI / 2:
			want += PI
		_yaw = want if not _ready_once else lerp_angle(_yaw, want, 1.0 - exp(-4.2 * delta))
	var mid := (a + b) * 0.5
	mid.y = 0.98 + maxf(a.y, b.y) * 0.30
	punch = maxf(0.0, punch - delta * 0.9)
	# The pair has to fit between the stick and the buttons, which leaves about half the width.
	var goal := clampf(maxf(3.35 + sep * 0.75, (sep + 0.9) / 0.80) + big * 1.1, 4.1, 11.0) * (1.0 - 0.20 * smoothstep(0.0, 0.6, punch))
	var k := 1.0 if not _ready_once else 1.0 - exp(-5.5 * delta)
	_mid = _mid.lerp(mid, k)
	_dist = lerpf(_dist, goal, k * 0.7)
	_ready_once = true
	var out := Vector3(sin(_yaw), 0, cos(_yaw))
	shake = maxf(0.0, shake - delta * 2.6)
	var jolt := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * shake * shake * 0.09 * shake_scale
	h_offset = _dist * 0.075
	v_offset = -_dist * 0.060
	look_at_from_position(_mid + out * _dist + Vector3(0, 0.55 + _dist * 0.13, 0) + jolt, _mid + jolt * 0.4)
	focus = _mid


## Opening: an arc over the court, each ready motion up close, then exactly the duel framing.
## A shot is [target, yaw, distance, rise, horizontal offset].
func establish(a: Vector3, b: Vector3, tick: float) -> void:
	_ready_once = false
	follow(a, b, 0.0, 0.0)
	var duel := [_mid, _yaw, _dist, 0.55 + _dist * 0.13, h_offset, v_offset]
	var chest := Vector3(0, 1.10, 0)
	var wide := [_mid + Vector3(0, 0.6, 0), _yaw + 1.35 - tick * 0.012, 11.5 - tick * 0.05, 4.4 - tick * 0.03, 0.0, 0.0]
	var first := [a + chest, _yaw + 0.80 - tick * 0.0014, 3.5, 0.20, -0.55, 0.0]
	var second := [b + chest, _yaw - 0.95 + tick * 0.0014, 3.5, 0.20, 0.55, 0.0]
	var shot := wide
	for step: Array in [[first, 24.0, 52.0], [second, 112.0, 138.0], [duel, 192.0, 216.0]]:
		var k := smoothstep(step[1], step[2], tick)
		if k <= 0.0:
			break
		var next: Array = step[0]
		shot = [(shot[0] as Vector3).lerp(next[0], k), lerp_angle(shot[1], next[1], k), lerpf(shot[2], next[2], k), lerpf(shot[3], next[3], k), lerpf(shot[4], next[4], k), lerpf(shot[5], next[5], k)]
	h_offset = shot[4]
	v_offset = shot[5]
	var out := Vector3(sin(float(shot[1])), 0, cos(float(shot[1])))
	look_at_from_position((shot[0] as Vector3) + out * float(shot[2]) + Vector3(0, float(shot[3]), 0), shot[0])
	focus = shot[0]


## Close view of the winner, from slightly to one side. `fallen` points at the other fighter, who should not fill the lens.
func feature(at: Vector3, facing: Vector2, fallen: Vector2, delta: float) -> void:
	var want := atan2(facing.x, facing.y)
	want += 0.42 if angle_difference(want, atan2(fallen.x, fallen.y)) < 0.0 else -0.42
	var k := 1.0 - exp(-2.6 * delta)
	_yaw = lerp_angle(_yaw, want, k)
	_mid = _mid.lerp(at + Vector3(0, 1.05, 0), k)
	_dist = lerpf(_dist, 3.5, k)
	h_offset = lerpf(h_offset, 0.55, k)
	v_offset = lerpf(v_offset, 0.0, k)
	var out := Vector3(sin(_yaw), 0, cos(_yaw))
	look_at_from_position(_mid + out * _dist + Vector3(0, 0.25 + _dist * 0.06, 0), _mid)
	focus = _mid


func planar_right() -> Vector2:
	return Vector2(global_basis.x.x, global_basis.x.z).normalized()


func planar_forward() -> Vector2:
	return Vector2(-global_basis.z.x, -global_basis.z.z).normalized()
