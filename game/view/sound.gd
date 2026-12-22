extends Node3D
## Pooled positional effects, music, court ambience and the spoken start cue, each on its own bus.

const Moves := preload("res://sim/moves.gd")
const Settings := preload("res://data/settings.gd")
const BUSES: Array[String] = ["Music", "Effects", "Voice"]
const BANK: Array[String] = ["air", "water", "earth", "fire", "hit_light", "hit_heavy", "block", "land", "power_up", "power_end", "begin",
	"tap", "confirm", "bell", "last_second", "steam", "crack", "knockout", "victory",
	"step_ice", "step_salt", "step_tile", "step_wood", "step_stone", "step_metal"]
const TRACKS := {"rink": "music", "saltpan": "music_4", "tilewright": "music_4", "underbough": "music_2", "bellcrest": "music_2", "cinder": "music_3", "foundry": "music_3", "reedmouth": "music"}
const MUSIC_LEVEL := -9.0

var _bank: Dictionary = {}
var _pool: Array[AudioStreamPlayer3D] = []
var _next := 0
var _music := AudioStreamPlayer.new()
var _place := AudioStreamPlayer.new()
var _voice := AudioStreamPlayer.new()
var _panel := AudioStreamPlayer.new()
var _floor := "stone"
var _fade: Tween
var _last_step := 0


func _ready() -> void:
	for b in BUSES:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
	for n in BANK:
		_bank[n] = load("res://assets/audio/%s.ogg" % n)
	for i in 14:
		var p := AudioStreamPlayer3D.new()
		p.bus = "Effects"
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		p.panning_strength = 0.6
		add_child(p)
		_pool.append(p)
	for pair: Array in [[_music, "Music"], [_place, "Effects"], [_voice, "Voice"], [_panel, "Effects"]]:
		(pair[0] as AudioStreamPlayer).bus = pair[1]
		add_child(pair[0])
	_voice.stream = _bank.begin
	_place.volume_db = -13.0
	apply_volumes()


func apply_volumes() -> void:
	for b in BUSES:
		var i := AudioServer.get_bus_index(b)
		var amount := float(Settings.read(b.to_lower()))
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(amount, 0.0001)))
		AudioServer.set_bus_mute(i, amount <= 0.001)


func _loop(player: AudioStreamPlayer, file: String) -> void:
	var stream: AudioStreamOggVorbis = load("res://assets/audio/%s.ogg" % file)
	stream.loop = true
	if player.stream == stream and player.playing:
		return
	player.stream = stream
	player.play()


func menu() -> void:
	_place.stop()
	_loop(_music, "theme")
	calm()


func enter_arena(id: String, floor_kind: String) -> void:
	_floor = floor_kind
	_loop(_music, TRACKS.get(id, "music"))
	_loop(_place, "amb_" + id)
	calm()


## Brings the music back to its resting level.
func calm() -> void:
	if _fade:
		_fade.kill()
	_music.volume_db = MUSIC_LEVEL


func play(sound: String, at: Vector3, volume := 0.0, pitch := 1.0) -> void:
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = _bank[sound]
	p.global_position = at
	p.volume_db = volume
	p.pitch_scale = pitch * randf_range(0.95, 1.05)
	p.play()


## Interface sounds have no place in the world.
func ui(sound: String) -> void:
	_panel.stream = _bank[sound]
	_panel.play()


func begin_cue() -> void:
	_duck(-20.0, 0.9)
	_voice.play()


func knockout() -> void:
	_duck(-30.0, 1.1)
	play("knockout", Vector3.ZERO, 1.0)


func victory() -> void:
	_duck(-26.0, 2.6)
	ui("victory")


func footstep(at: Vector3) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_step < 60:
		return
	_last_step = now
	play("step_" + _floor, at, -11.0)


func _duck(level: float, hold: float) -> void:
	if _fade:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(_music, "volume_db", level, 0.08)
	_fade.tween_interval(hold)
	_fade.tween_property(_music, "volume_db", MUSIC_LEVEL, 0.7)


## A miss is only the element's movement. A block adds a dull knock, a clean hit adds a thump.
func on_events(events: Array[Dictionary], positions: Array[Vector3]) -> void:
	for e in events:
		var at := positions[clampi(int(e.who), 0, 1)]
		match String(e.type):
			"start":
				var m := Moves.get_move(e.move)
				play(Moves.ELEMENT_KEYS[int(m.element)], at, -10.0 if int(m.startup) < 14 else -5.0, 1.25 if int(m.startup) < 14 else 1.0)
			"contact":
				if e.outcome == "hit":
					play("hit_heavy" if float(Moves.get_move(e.move).damage) >= 65.0 else "hit_light", e.pos, 0.0)
				else:
					play("block", e.pos, -2.0)
			"land", "wall_hit", "throw_land":
				play("land", at, -2.0)
			"throw":
				play("air", at, -6.0, 0.8)
			"throw_break":
				play("block", at, 0.0, 1.3)
			"barrier":
				play("earth", at, -4.0)
			"barrier_break":
				play("crack", at, -4.0)
			"wall_impact":
				play(Moves.ELEMENT_KEYS[int(Moves.get_move(e.move).element)], Vector3((e.pos as Vector2).x, 1.0, (e.pos as Vector2).y), -7.0, 0.85)
			"clash":
				var spot := Vector3((e.pos as Vector2).x, 1.0, (e.pos as Vector2).y)
				match String(e.kind):
					"steam": play("steam", spot, 0.0)
					"spray": play("water", spot, -2.0, 1.3)
					"kindle": play("fire", spot, 0.0, 0.85)
					"dust", "fracture": play("crack", spot, -1.0)
					_: play("block", spot, 0.0, 0.8)
			"switch":
				play(Moves.ELEMENT_KEYS[int(e.to)], at, -17.0, 1.5)
			"power_start":
				_duck(-34.0, 0.8)
				play("power_up", at, 0.0)
			"power_end":
				play("power_end", at, -4.0)
