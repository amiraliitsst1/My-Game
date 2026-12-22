class_name AudioManager
extends Node
## Engine, tyre, overtake, crash and UI sounds. All loops are configured at
## runtime so the WAV imports stay untouched.

var engine: AudioStreamPlayer
var tire: AudioStreamPlayer
var crash_player: AudioStreamPlayer
var overtake_player: AudioStreamPlayer
var click_player: AudioStreamPlayer


func _ready() -> void:
	engine = _loop_player("res://assets/audio/engine_loop.wav")
	tire = _loop_player("res://assets/audio/tire_loop.wav")
	crash_player = _one_shot("res://assets/audio/crash.wav")
	overtake_player = _one_shot("res://assets/audio/overtake.wav")
	click_player = _one_shot("res://assets/audio/ui_click.wav")
	engine.pitch_scale = 0.85
	engine.volume_db = -18.0
	tire.volume_db = -60.0
	engine.play()
	tire.play()


func _loop_player(path: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	var stream: AudioStreamWAV = (load(path) as AudioStreamWAV).duplicate()
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = int(stream.get_length() * stream.mix_rate) - 1
	p.stream = stream
	p.volume_db = -80.0
	add_child(p)
	return p


func _one_shot(path: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = load(path)
	p.volume_db = -6.0
	add_child(p)
	return p


func update_engine(kmh: float, throttle: float, rpm: float, active: bool = true) -> void:
	if not active:
		engine.volume_db = lerpf(engine.volume_db, -26.0, 0.08)
		engine.pitch_scale = lerpf(engine.pitch_scale, 0.62, 0.08)
		tire.volume_db = lerpf(tire.volume_db, -60.0, 0.1)
		return
	var pitch := 0.62 + rpm * 1.70 + throttle * 0.05
	engine.pitch_scale = clampf(pitch, 0.55, 2.9)
	var target_db := -19.0 + rpm * 11.0 + throttle * 2.5
	engine.volume_db = lerpf(engine.volume_db, target_db, 0.12)
	var speed_ratio := clampf(kmh / 235.0, 0.0, 1.0)
	if kmh > 6.0:
		tire.pitch_scale = 0.75 + speed_ratio * 0.55
		tire.volume_db = lerpf(tire.volume_db, lerpf(-34.0, -11.0, speed_ratio), 0.1)
	else:
		tire.volume_db = lerpf(tire.volume_db, -60.0, 0.15)


func play_crash(intensity: float = 1.0) -> void:
	crash_player.volume_db = lerpf(-10.0, 0.0, clampf(intensity, 0.0, 1.0))
	crash_player.play()


func play_overtake() -> void:
	overtake_player.volume_db = -9.0
	overtake_player.play()


func play_click() -> void:
	click_player.volume_db = -12.0
	click_player.play()
