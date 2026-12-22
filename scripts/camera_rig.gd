class_name CameraRig
extends Node3D
## Two reference camera modes with a smooth blend:
##   0 = chase camera behind / slightly above the roof of the 405
##   1 = high camera looking down at the car, showing the lanes clearly

const CHASE_POS := Vector3(0.0, 2.12, 5.60)
const CHASE_PITCH := 12.8                     # degrees below horizontal
const CHASE_FOV := 60.0
const HIGH_POS := Vector3(0.0, 13.6, 11.2)
const HIGH_LOOK := Vector3(0.0, 0.0, -7.0)
const HIGH_FOV := 52.0
const CHASE_FOLLOW := 0.96
const HIGH_FOLLOW := 0.90

var cam: Camera3D
var mode := 0                                 # 0 chase, 1 high
var _blend := 0.0                             # current blend 0..1
var _target_blend := 0.0
var _follow_x := 5.4
var _shake_time := 0.0
var _crash_shake := 0.0
var _fov_boost := 0.0


func build(start_x: float) -> void:
	_follow_x = start_x
	cam = Camera3D.new()
	cam.name = "GameCamera"
	cam.near = 0.08
	cam.far = 620.0
	cam.fov = CHASE_FOV
	add_child(cam)
	cam.current = true
	_apply(5.4, 0.0)


func toggle_mode() -> int:
	_target_blend = 0.0 if _target_blend > 0.5 else 1.0
	mode = 1 if _target_blend > 0.5 else 0
	return mode


func add_crash_shake(amount: float) -> void:
	_crash_shake = minf(0.55, _crash_shake + amount)


func reset(x_pos: float) -> void:
	_follow_x = x_pos
	_crash_shake = 0.0
	_fov_boost = 0.0
	_blend = _target_blend
	_apply(x_pos, 0.0)


func update_camera(delta: float, player_x: float, speed_ms: float, active: bool = true) -> void:
	_blend = move_toward(_blend, _target_blend, delta * 2.9)
	var kmh := speed_ms * 3.6
	var follow_k := lerpf(CHASE_FOLLOW, HIGH_FOLLOW, _blend)
	_follow_x = lerpf(_follow_x, player_x * follow_k, 1.0 - exp(-delta * 11.0))
	var target_boost := clampf((kmh - 95.0) / 140.0, 0.0, 1.0) * 8.5
	_fov_boost = lerpf(_fov_boost, target_boost, 1.0 - exp(-delta * 3.5))
	_apply(player_x, speed_ms, active)


func _apply(player_x: float, speed_ms: float, active: bool = true) -> void:
	if cam == null:
		return
	var b := smoothstep(0.0, 1.0, _blend)
	# --- chase pose ---
	var chase_pos := Vector3(_follow_x, CHASE_POS.y, CHASE_POS.z)
	var chase_dir := Vector3(0.0, -tan(deg_to_rad(CHASE_PITCH)), -1.0).normalized()
	var chase_look := chase_pos + chase_dir * 24.0
	# --- high pose ---
	var high_pos := Vector3(_follow_x, HIGH_POS.y, HIGH_POS.z)
	var high_look := Vector3(_follow_x, HIGH_LOOK.y, HIGH_LOOK.z)

	var pos := chase_pos.lerp(high_pos, b)
	var look := chase_look.lerp(high_look, b)
	var fov := lerpf(CHASE_FOV, HIGH_FOV, b) + _fov_boost * (1.0 - 0.45 * b)

	_shake_time += get_process_delta_time()
	_crash_shake = move_toward(_crash_shake, 0.0, get_process_delta_time() * 0.85)
	var kmh := speed_ms * 3.6
	var speed_shake := clampf((kmh - 105.0) / 130.0, 0.0, 1.0) * 0.020
	var amp := speed_shake + _crash_shake
	if amp > 0.0001:
		var sx := (sin(_shake_time * 47.3) + 0.6 * sin(_shake_time * 83.1 + 0.7)) * amp
		var sy := (sin(_shake_time * 53.7 + 1.3) + 0.5 * sin(_shake_time * 97.3)) * amp * 0.75
		pos += Vector3(sx, sy, 0.0)
		look += Vector3(sx * 0.4, sy * 0.5, 0.0)
	cam.position = pos
	if pos.distance_to(look) > 0.1:
		cam.look_at(look, Vector3.UP)
	if amp > 0.0001:
		cam.rotate_object_local(Vector3.FORWARD, sin(_shake_time * 39.0) * amp * 0.30)
	cam.fov = fov
