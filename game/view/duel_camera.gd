extends Camera3D
## Three-quarter duel camera. It follows the line of combat, never the raw sides, so it cannot snap.

var shake := 0.0
var shake_scale := 1.0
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
	var goal := clampf(4.1 + sep * 0.78 + big * 1.3, 4.8, 9.5)
	var k := 1.0 if not _ready_once else 1.0 - exp(-5.5 * delta)
	_mid = _mid.lerp(mid, k)
	_dist = lerpf(_dist, goal, k * 0.7)
	_ready_once = true
	var out := Vector3(sin(_yaw), 0, cos(_yaw))
	shake = maxf(0.0, shake - delta * 2.6)
	var jolt := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * shake * shake * 0.09 * shake_scale
	h_offset = _dist * 0.055
	v_offset = -_dist * 0.060
	look_at_from_position(_mid + out * _dist + Vector3(0, 0.55 + _dist * 0.13, 0) + jolt, _mid + jolt * 0.4)


func planar_right() -> Vector2:
	return Vector2(global_basis.x.x, global_basis.x.z).normalized()


func planar_forward() -> Vector2:
	return Vector2(-global_basis.z.x, -global_basis.z.z).normalized()
