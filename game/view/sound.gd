extends Node3D
## Pooled positional effects, looping music and the spoken start cue, each on its own bus.

const Moves := preload("res://sim/moves.gd")
const BUSES: Array[String] = ["Music", "Effects", "Voice"]

var _bank: Dictionary = {}
var _pool: Array[AudioStreamPlayer3D] = []
var _next := 0
var _music := AudioStreamPlayer.new()
var _voice := AudioStreamPlayer.new()


func _ready() -> void:
	for b in BUSES:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
	for n in ["air", "water", "earth", "fire", "hit_light", "hit_heavy", "block", "land", "power_up", "power_end", "begin", "music"]:
		_bank[n] = load("res://assets/audio/%s.ogg" % n)
	for i in 12:
		var p := AudioStreamPlayer3D.new()
		p.bus = "Effects"
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		add_child(p)
		_pool.append(p)
	_music.bus = "Music"
	_voice.bus = "Voice"
	add_child(_music)
	add_child(_voice)
	(_bank.music as AudioStreamOggVorbis).loop = true
	_music.stream = _bank.music
	_music.volume_db = -9.0
	_music.play()
	_voice.stream = _bank.begin


func set_volume(bus: String, amount: float) -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bus), linear_to_db(clampf(amount, 0.0001, 1.0)))


func play(sound: String, at: Vector3, volume := 0.0, pitch := 1.0) -> void:
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = _bank[sound]
	p.global_position = at
	p.volume_db = volume
	p.pitch_scale = pitch * randf_range(0.95, 1.05)
	p.play()


func begin_cue() -> void:
	_duck(-20.0, 0.9)
	_voice.play()


func _duck(level: float, hold: float) -> void:
	var t := create_tween()
	t.tween_property(_music, "volume_db", level, 0.08)
	t.tween_interval(hold)
	t.tween_property(_music, "volume_db", -9.0, 0.7)


## A miss is only the element's movement. A block adds a dull knock, a clean hit adds a thump.
func on_events(events: Array[Dictionary], positions: Array[Vector3]) -> void:
	for e in events:
		match String(e.type):
			"start":
				var m := Moves.get_move(e.move)
				play(Moves.ELEMENT_KEYS[int(m.element)], positions[int(e.who)], -10.0 if int(m.startup) < 14 else -5.0, 1.25 if int(m.startup) < 14 else 1.0)
			"contact":
				if e.outcome == "hit":
					play("hit_heavy" if float(Moves.get_move(e.move).damage) >= 65.0 else "hit_light", e.pos, 0.0)
				else:
					play("block", e.pos, -2.0)
			"land", "wall_hit", "throw_land":
				play("land", positions[clampi(int(e.who), 0, 1)], -2.0)
			"barrier", "barrier_break":
				play("earth", positions[int(e.who)], -4.0)
			"power_start":
				_duck(-34.0, 0.8)
				play("power_up", positions[int(e.who)], 0.0)
			"power_end":
				play("power_end", positions[int(e.who)], -4.0)
