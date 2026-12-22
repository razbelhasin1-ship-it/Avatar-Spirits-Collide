extends RefCounted
## Authored key poses. Fighter space: +X left, +Y up, +Z toward the opponent.
## hip = pelvis offset, yaw/lean/roll = torso, h* = wrist targets, f* = foot targets.

const Moves := preload("res://sim/moves.gd")

const AIR := {hip = Vector3(0, -0.07, -0.02), yaw = -0.85, lean = 0.02, roll = 0.0,
	hl = Vector3(0.02, 1.42, 0.52), hr = Vector3(-0.06, 1.08, 0.28), fl = Vector3(0.03, 0, 0.27), fr = Vector3(-0.08, 0, -0.20)}
const WATER := {hip = Vector3(0, -0.13, -0.07), yaw = -0.50, lean = 0.05, roll = 0.0,
	hl = Vector3(0.12, 1.24, 0.46), hr = Vector3(-0.12, 1.00, 0.30), fl = Vector3(0.10, 0, 0.30), fr = Vector3(-0.17, 0, -0.27)}
const EARTH := {hip = Vector3(0, -0.27, 0), yaw = -0.12, lean = 0.10, roll = 0.0,
	hl = Vector3(0.24, 1.10, 0.40), hr = Vector3(-0.26, 1.02, 0.34), fl = Vector3(0.33, 0, 0.18), fr = Vector3(-0.36, 0, -0.14)}
const FIRE := {hip = Vector3(0, -0.17, 0.02), yaw = -0.60, lean = 0.10, roll = 0.0,
	hl = Vector3(0.12, 1.36, 0.46), hr = Vector3(-0.14, 1.18, 0.22), fl = Vector3(0.08, 0, 0.42), fr = Vector3(-0.13, 0, -0.42)}
const STANCES: Array = [AIR, WATER, EARTH, FIRE]

const GUARD := {hip = Vector3(0, -0.14, -0.06), lean = 0.12, hl = Vector3(0.09, 1.46, 0.30), hr = Vector3(-0.09, 1.40, 0.27)}
const CROUCH := {hip = Vector3(0, -0.50, -0.05), lean = 0.35, hl = Vector3(0.12, 0.82, 0.34), hr = Vector3(-0.12, 0.76, 0.32)}
const HIT_HIGH := {hip = Vector3(0, -0.10, -0.16), lean = -0.38, yaw = 0.25, hl = Vector3(0.38, 1.18, 0.20), hr = Vector3(-0.42, 1.10, 0.10)}
const HIT_LOW := {hip = Vector3(0, -0.24, -0.10), lean = 0.52, yaw = -0.2, hl = Vector3(0.28, 0.85, 0.36), hr = Vector3(-0.26, 0.80, 0.30)}
const AIRBORNE := {hip = Vector3(0, 0, 0), lean = -0.50, yaw = 0.2, hl = Vector3(0.52, 1.52, 0.18), hr = Vector3(-0.52, 1.46, 0.14), fl = Vector3(0.14, 0.34, 0.44), fr = Vector3(-0.16, 0.18, 0.34)}

## id -> [wind-up, contact]. Missing keys come from the stance.
const KEYS := {
	# Water: a small draw before every release, palms rounded, waist first.
	"water.L": [{hl = Vector3(0.28, 1.14, 0.16), yaw = -0.95}, {hl = Vector3(0.0, 1.42, 0.78), hr = Vector3(-0.18, 1.04, 0.08), yaw = -0.05, hip = Vector3(0, -0.13, 0.08)}],
	"water.L2": [{hr = Vector3(-0.34, 1.24, 0.02), yaw = -1.10}, {hr = Vector3(0.16, 1.26, 0.74), hl = Vector3(0.26, 1.02, 0.12), yaw = 0.60, hip = Vector3(0, -0.15, 0.10)}],
	"water.RL": [{hr = Vector3(-0.42, 0.95, -0.12), hip = Vector3(0, -0.28, -0.08), yaw = -0.9}, {hr = Vector3(0.14, 0.42, 0.66), hl = Vector3(0.30, 0.90, 0.05), hip = Vector3(0, -0.46, 0.06), lean = 0.55, yaw = 0.45}],
	"water.H": [{hl = Vector3(0.14, 1.86, 0.02), hr = Vector3(-0.14, 1.84, -0.02), hip = Vector3(0, -0.04, -0.12), lean = -0.16, yaw = -0.2}, {hl = Vector3(0.13, 0.94, 0.66), hr = Vector3(-0.13, 0.92, 0.66), hip = Vector3(0, -0.30, 0.10), lean = 0.40, yaw = 0.0}],
	"water.FH": [{hl = Vector3(0.18, 0.56, 0.26), hr = Vector3(-0.18, 0.52, 0.20), hip = Vector3(0, -0.40, -0.02), lean = 0.40}, {hl = Vector3(0.12, 1.78, 0.46), hr = Vector3(-0.12, 1.62, 0.52), hip = Vector3(0, -0.03, 0.10), lean = -0.12, yaw = 0.0}],
	"water.RH": [{hr = Vector3(-0.56, 1.22, -0.22), hl = Vector3(-0.22, 1.12, 0.10), yaw = -1.45}, {hr = Vector3(0.36, 1.14, 0.60), hl = Vector3(0.50, 1.08, 0.05), yaw = 0.85, hip = Vector3(0, -0.18, 0.04)}],
	"water.B": [{hl = Vector3(-0.14, 1.14, 0.18), hr = Vector3(-0.46, 1.10, -0.10), yaw = -1.25, hip = Vector3(0, -0.19, -0.17)}, {hl = Vector3(0.06, 1.26, 0.72), hr = Vector3(-0.10, 1.12, 0.60), yaw = -0.10, hip = Vector3(0, -0.18, 0.10)}],
	"water.FB": [{hl = Vector3(0.34, 0.74, -0.04), hr = Vector3(-0.34, 0.74, -0.04), hip = Vector3(0, -0.36, -0.12), lean = 0.3}, {hl = Vector3(0.24, 1.22, 0.68), hr = Vector3(-0.24, 1.22, 0.68), hip = Vector3(0, -0.20, 0.13), lean = 0.12, yaw = 0.0}],
	"water.RB": [{hl = Vector3(0.10, 1.42, 0.46)}, {hl = Vector3(0.38, 1.30, 0.34), hr = Vector3(-0.04, 1.14, 0.46), yaw = 0.40, hip = Vector3(0.06, -0.17, -0.14)}],
	"water.BX": [{hl = Vector3(0.40, 1.88, -0.10), hr = Vector3(-0.40, 1.88, -0.10), lean = -0.24, hip = Vector3(0, -0.10, -0.12)}, {hl = Vector3(0.22, 1.16, 0.72), hr = Vector3(-0.22, 1.16, 0.72), lean = 0.34, hip = Vector3(0, -0.28, 0.15), yaw = 0.0}],
	# Earth: square frame, low centre, heel first, then the forearm.
	"earth.L": [{hl = Vector3(0.34, 1.16, 0.10), yaw = -0.35}, {hl = Vector3(0.06, 1.40, 0.70), hr = Vector3(-0.28, 1.00, 0.10), yaw = 0.05, hip = Vector3(0, -0.27, 0.08)}],
	"earth.L2": [{hr = Vector3(-0.36, 1.06, 0.02), yaw = -0.55}, {hr = Vector3(-0.04, 1.24, 0.78), hl = Vector3(0.30, 1.02, 0.12), yaw = 0.55, hip = Vector3(0, -0.29, 0.12)}],
	"earth.RL": [{fr = Vector3(-0.30, 0.34, 0.05), hip = Vector3(0.06, -0.20, -0.02)}, {fr = Vector3(-0.22, 0, 0.36), hl = Vector3(0.24, 0.56, 0.44), hr = Vector3(-0.20, 0.50, 0.50), hip = Vector3(0, -0.46, 0.08), lean = 0.45}],
	"earth.H": [{hl = Vector3(-0.10, 1.16, 0.22), hr = Vector3(-0.42, 1.22, -0.08), yaw = -0.95, hip = Vector3(0, -0.31, -0.10)}, {hr = Vector3(-0.10, 1.26, 0.74), hl = Vector3(0.34, 1.06, 0.20), yaw = 0.60, lean = 0.24, hip = Vector3(0, -0.33, 0.18)}],
	"earth.FH": [{fl = Vector3(0.18, 0.30, 0.28), hl = Vector3(0.22, 0.86, 0.26), hr = Vector3(-0.22, 0.82, 0.22), hip = Vector3(-0.05, -0.18, -0.06)}, {fl = Vector3(0.24, 0, 0.40), hl = Vector3(0.12, 1.72, 0.46), hr = Vector3(-0.24, 1.02, 0.20), hip = Vector3(0, -0.36, 0.10), lean = 0.02, yaw = 0.10}],
	"earth.RH": [{hr = Vector3(-0.60, 1.04, -0.12), hl = Vector3(-0.08, 1.02, 0.30), yaw = -1.10, hip = Vector3(0, -0.32, -0.04)}, {hr = Vector3(0.28, 1.02, 0.62), hl = Vector3(0.52, 1.02, 0.10), yaw = 0.75, hip = Vector3(0, -0.36, 0.06)}],
	"earth.B": [{hl = Vector3(0.18, 0.66, 0.36), hr = Vector3(-0.18, 0.62, 0.34), hip = Vector3(0, -0.42, 0), lean = 0.42}, {hr = Vector3(-0.04, 1.32, 0.76), hl = Vector3(0.30, 1.10, 0.06), yaw = 0.50, hip = Vector3(0, -0.28, 0.12)}],
	"earth.FB": [{hl = Vector3(0.10, 1.22, 0.24), hr = Vector3(-0.10, 1.12, 0.20), yaw = 0.30, hip = Vector3(0, -0.36, -0.12), lean = 0.30}, {hl = Vector3(-0.04, 1.30, 0.34), hr = Vector3(-0.20, 1.06, 0.18), yaw = -1.05, hip = Vector3(0, -0.36, 0.22), lean = 0.22, fl = Vector3(0.12, 0, 0.52)}],
	"earth.RB": [{hl = Vector3(0.30, 0.62, 0.30), hr = Vector3(-0.30, 0.62, 0.30), hip = Vector3(0, -0.44, 0), lean = 0.35}, {hl = Vector3(0.20, 1.62, 0.40), hr = Vector3(-0.20, 1.62, 0.40), hip = Vector3(0, -0.24, -0.06), lean = -0.06}],
	"earth.BX": [{fl = Vector3(0.30, 0.42, 0.16), hl = Vector3(0.36, 1.70, 0.10), hr = Vector3(-0.36, 1.70, 0.10), hip = Vector3(0, -0.06, 0)}, {hl = Vector3(0.20, 0.44, 0.42), hr = Vector3(-0.20, 0.44, 0.42), hip = Vector3(0, -0.50, 0.04), lean = 0.55}],
	# Air: light feet, eyes then waist then palm, always finishing on a curve.
	"air.L": [{hl = Vector3(0.18, 1.36, 0.22), yaw = -1.15}, {hl = Vector3(-0.02, 1.46, 0.80), hr = Vector3(-0.22, 1.14, 0.02), yaw = -0.40, hip = Vector3(0, -0.06, 0.06)}],
	"air.L2": [{hr = Vector3(-0.30, 1.38, -0.06), yaw = -1.30}, {hr = Vector3(0.10, 1.34, 0.46), hl = Vector3(0.36, 1.26, -0.05), yaw = 0.85, hip = Vector3(0, -0.07, 0.12), roll = 0.12}],
	"air.RL": [{hip = Vector3(0, -0.34, -0.06), hl = Vector3(0.30, 0.95, 0.10), yaw = -1.2}, {hip = Vector3(0, -0.52, 0), fr = Vector3(0.10, 0.06, 0.72), hl = Vector3(0.40, 0.72, 0.0), hr = Vector3(-0.36, 0.60, -0.10), yaw = 0.7, lean = 0.25}],
	"air.H": [{hl = Vector3(0.16, 1.22, 0.10), hr = Vector3(-0.16, 1.18, 0.06), hip = Vector3(0, -0.14, -0.16), yaw = -0.5, lean = -0.08}, {hl = Vector3(0.10, 1.34, 0.76), hr = Vector3(-0.10, 1.30, 0.76), hip = Vector3(0, -0.10, 0.16), yaw = 0.0, lean = 0.16}],
	"air.FH": [{hr = Vector3(-0.10, 0.66, 0.22), hl = Vector3(0.30, 1.10, 0.05), hip = Vector3(0, -0.36, -0.02), yaw = -1.40, lean = 0.2}, {hr = Vector3(0.02, 1.90, 0.40), hl = Vector3(0.36, 0.98, -0.10), hip = Vector3(0, 0.02, 0.10), yaw = 0.70, lean = -0.14}],
	"air.RH": [{hr = Vector3(-0.62, 1.36, -0.14), hl = Vector3(-0.30, 1.28, 0.16), yaw = -1.70, hip = Vector3(0, -0.12, 0)}, {hr = Vector3(0.44, 1.30, 0.52), hl = Vector3(0.58, 1.40, -0.12), yaw = 1.10, roll = -0.14, fr = Vector3(0.06, 0, 0.16)}],
	"air.B": [{hr = Vector3(-0.28, 1.26, 0.04), hl = Vector3(0.14, 1.30, 0.26), yaw = -1.25, hip = Vector3(0, -0.10, -0.12)}, {hr = Vector3(-0.02, 1.38, 0.80), hl = Vector3(0.24, 1.10, 0.06), yaw = 0.35, hip = Vector3(0, -0.08, 0.12)}],
	"air.FB": [{hl = Vector3(-0.16, 1.40, 0.20), hr = Vector3(-0.30, 1.16, 0.0), yaw = -1.40}, {hl = Vector3(0.38, 1.44, 0.62), hr = Vector3(-0.30, 1.06, -0.20), yaw = 0.10, hip = Vector3(0.10, -0.12, 0.16), roll = -0.16}],
	"air.RB": [{hl = Vector3(0.12, 1.30, 0.30), yaw = -1.3, hip = Vector3(0.06, -0.12, -0.08)}, {hl = Vector3(0.56, 1.26, 0.30), hr = Vector3(0.10, 1.10, 0.38), yaw = 0.65, hip = Vector3(0.08, -0.14, -0.04), roll = -0.2}],
	"air.BX": [{hl = Vector3(0.50, 0.90, 0.0), hr = Vector3(-0.50, 0.90, 0.0), hip = Vector3(0, -0.26, 0), yaw = -1.6}, {hl = Vector3(0.26, 1.92, 0.30), hr = Vector3(-0.20, 1.86, 0.36), hip = Vector3(0, 0.03, 0.06), yaw = 0.9, lean = -0.18}],
	# Fire: long base, hip drives, limb snaps out straight.
	"fire.L": [{hl = Vector3(0.20, 1.34, 0.20), yaw = -0.85}, {hl = Vector3(0.0, 1.46, 0.84), hr = Vector3(-0.18, 1.24, 0.12), yaw = -0.30, hip = Vector3(0, -0.17, 0.12)}],
	"fire.L2": [{hr = Vector3(-0.24, 1.26, 0.04), yaw = -0.95}, {hr = Vector3(0.0, 1.38, 0.88), hl = Vector3(0.18, 1.28, 0.10), yaw = 0.60, hip = Vector3(0, -0.20, 0.18), lean = 0.16}],
	"fire.RL": [{fr = Vector3(-0.16, 0.30, -0.20), hip = Vector3(0, -0.30, -0.04)}, {fr = Vector3(0.06, 0.07, 0.80), hip = Vector3(0, -0.46, 0.0), hl = Vector3(0.34, 0.90, 0.10), hr = Vector3(-0.34, 0.80, -0.10), lean = -0.10, yaw = 0.5}],
	"fire.H": [{fr = Vector3(-0.30, 0.62, 0.16), hip = Vector3(0, -0.06, 0.02), yaw = -0.9, hl = Vector3(0.16, 1.40, 0.36)}, {fr = Vector3(0.08, 1.32, 0.72), hip = Vector3(0, -0.02, 0.06), yaw = 0.75, lean = -0.34, roll = 0.22, hl = Vector3(0.36, 1.22, 0.10), hr = Vector3(-0.44, 1.02, -0.12)}],
	"fire.FH": [{fr = Vector3(-0.12, 0.34, 0.06), hip = Vector3(0, -0.24, -0.02), lean = 0.22}, {fr = Vector3(-0.06, 1.44, 0.50), hip = Vector3(0, 0.0, 0.04), lean = -0.36, yaw = 0.3, hl = Vector3(0.32, 1.10, 0.06), hr = Vector3(-0.38, 1.00, -0.10)}],
	"fire.RH": [{fr = Vector3(-0.44, 0.52, -0.26), yaw = -1.5, hip = Vector3(0, -0.08, 0)}, {fr = Vector3(0.30, 1.00, 0.64), hip = Vector3(0, -0.04, 0.02), yaw = 1.15, roll = 0.26, lean = -0.18, hl = Vector3(0.44, 1.30, -0.10), hr = Vector3(-0.30, 1.16, 0.20)}],
	"fire.B": [{hr = Vector3(-0.20, 1.10, -0.04), hl = Vector3(0.10, 1.34, 0.50), yaw = -1.0, hip = Vector3(0, -0.22, -0.10)}, {hr = Vector3(0.0, 1.36, 0.90), hl = Vector3(0.22, 1.12, 0.0), yaw = 0.65, hip = Vector3(0, -0.24, 0.18), lean = 0.14}],
	"fire.FB": [{hl = Vector3(0.18, 1.22, 0.10), hr = Vector3(-0.18, 1.18, 0.06), hip = Vector3(0, -0.22, -0.08)}, {hl = Vector3(0.10, 1.38, 0.82), hr = Vector3(-0.10, 1.26, 0.78), hip = Vector3(0, -0.24, 0.20), yaw = 0.0, lean = 0.20}],
	"fire.RB": [{hl = Vector3(0.10, 1.20, 0.18), hip = Vector3(0, -0.14, -0.16), lean = -0.10}, {hl = Vector3(0.06, 1.30, 0.74), hr = Vector3(-0.28, 1.12, -0.06), hip = Vector3(0, -0.24, -0.12), yaw = -0.75}],
	"fire.BX": [{fr = Vector3(-0.40, 0.70, -0.20), yaw = -1.6, hip = Vector3(0, -0.12, 0), hl = Vector3(0.30, 1.50, 0.20)}, {fr = Vector3(0.10, 1.40, 0.60), hip = Vector3(0, 0.04, 0.04), yaw = 1.30, lean = -0.30, roll = 0.20, hl = Vector3(0.50, 1.46, 0.0), hr = Vector3(-0.50, 1.30, 0.0)}],
}


static func with(base: Dictionary, over: Dictionary) -> Dictionary:
	var out := base.duplicate()
	out.merge(over, true)
	return out


static func blend(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := {}
	for k: String in a:
		out[k] = lerp(a[k], b[k], t)
	return out


static func stance(element: int) -> Dictionary:
	return STANCES[element]


## Pose for a move at a (possibly fractional) tick, starting from whatever pose came before it.
static func sample(id: String, tick: float, from: Dictionary) -> Dictionary:
	var m := Moves.get_move(id)
	var base := stance(int(m.element))
	var wind := with(base, KEYS[id][0])
	var hit := with(base, KEYS[id][1])
	var startup := float(m.startup)
	var draw := startup * 0.55
	if tick < draw:
		return blend(from, wind, smoothstep(0.0, 1.0, tick / draw))
	if tick < startup:
		var k := (tick - draw) / (startup - draw)
		return blend(wind, hit, k * k * (2.2 - 1.2 * k))
	var held := startup + (int(m.hits) - 1) * int(m.gap) + int(m.active) + 4.0
	if tick < held:
		return hit
	return blend(hit, base, smoothstep(0.0, 1.0, (tick - held) / maxf(1.0, Moves.total_ticks(m) - held)))
