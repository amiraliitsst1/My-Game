class_name CameraRig
extends Node3D
## Three reference camera modes with a smooth blend:
##   0 = third-person chase camera behind the car
##   1 = higher and further back, showing more of the road
##   2 = straight top-down view showing the lanes clearly

const MODES: Array[Dictionary] = [
	{"pivot_z": -4.0, "pivot_y": 0.0, "dist": 9.83, "pitch": 12.45, "fov": 60.0, "follow": 0.96},
	{"pivot_z": -6.0, "pivot_y": 0.0, "dist": 20.9, "pitch": 21.0, "fov": 58.0, "follow": 0.93},
	{"pivot_z": -3.0, "pivot_y": 0.0, "dist": 26.0, "pitch": 88.6, "fov": 55.0, "follow": 1.0},
]
const MODE_NAMES := ["نمای پشت ماشین", "نمای بالاتر و عقب‌تر", "نمای از بالا"]

var cam: Camera3D
var mode := 0                                 # 0 chase, 1 high, 2 top-down
var _follow_x := 9.0
var _pivot_z := -4.0
var _dist := 9.83
var _pitch := 12.45
var _fov := 60.0
var _shake_time := 0.0
var _crash_shake := 0.0
var _fov_boost := 0.0


func build(start_x: float) -> void:
	_follow_x = start_x
	cam = Camera3D.new()
	cam.name = "GameCamera"
	cam.near = 0.08
	cam.far = 620.0
	cam.fov = _fov
	add_child(cam)
	cam.current = true
	_snap_pose()
	_apply(start_x, 0.0)


func toggle_mode() -> int:
	mode = (mode + 1) % MODES.size()
	return mode


func set_mode(new_mode: int) -> void:
	mode = wrapi(new_mode, 0, MODES.size())


func mode_name() -> String:
	return MODE_NAMES[mode]


func add_crash_shake(amount: float) -> void:
	_crash_shake = minf(0.55, _crash_shake + amount)


func reset(x_pos: float) -> void:
	_follow_x = x_pos
	_crash_shake = 0.0
	_fov_boost = 0.0
	_snap_pose()
	_apply(x_pos, 0.0)


func _snap_pose() -> void:
	var m: Dictionary = MODES[mode]
	_pivot_z = float(m["pivot_z"])
	_dist = float(m["dist"])
	_pitch = float(m["pitch"])
	_fov = float(m["fov"])


func update_camera(delta: float, player_x: float, speed_ms: float, active: bool = true) -> void:
	var m: Dictionary = MODES[mode]
	var k := 1.0 - exp(-delta * 4.2)
	_pivot_z = lerpf(_pivot_z, float(m["pivot_z"]), k)
	_dist = lerpf(_dist, float(m["dist"]), k)
	_pitch = lerpf(_pitch, float(m["pitch"]), k)
	_fov = lerpf(_fov, float(m["fov"]), k)
	var follow_k := float(m["follow"])
	_follow_x = lerpf(_follow_x, player_x * follow_k, 1.0 - exp(-delta * 11.0))
	var kmh := speed_ms * 3.6
	var top_down := clampf((_pitch - 40.0) / 40.0, 0.0, 1.0)
	var target_boost := clampf((kmh - 95.0) / 140.0, 0.0, 1.0) * 8.5
	_fov_boost = lerpf(_fov_boost, target_boost, 1.0 - exp(-delta * 3.5))
	_apply(player_x, speed_ms, active, 1.0 - top_down)


func _apply(player_x: float, speed_ms: float, _active: bool = true, fov_scale: float = 1.0) -> void:
	if cam == null:
		return
	var theta := deg_to_rad(_pitch)
	var pivot := Vector3(_follow_x, float(MODES[mode]["pivot_y"]), _pivot_z)
	var pos := pivot + Vector3(0.0, sin(theta) * _dist, cos(theta) * _dist)
	# Camera basis from pitch only, so the top-down view keeps -Z as screen up.
	var fwd := Vector3(0.0, -sin(theta), -cos(theta))
	var up := Vector3(0.0, cos(theta), -sin(theta))
	var basis := Basis(Vector3.RIGHT, up, -fwd)

	_shake_time += get_process_delta_time()
	_crash_shake = move_toward(_crash_shake, 0.0, get_process_delta_time() * 0.85)
	var kmh := speed_ms * 3.6
	var speed_shake := clampf((kmh - 105.0) / 130.0, 0.0, 1.0) * 0.020
	var amp := speed_shake + _crash_shake
	if amp > 0.0001:
		var sx := (sin(_shake_time * 47.3) + 0.6 * sin(_shake_time * 83.1 + 0.7)) * amp
		var sy := (sin(_shake_time * 53.7 + 1.3) + 0.5 * sin(_shake_time * 97.3)) * amp * 0.75
		pos += Vector3.RIGHT * sx + up * sy
	cam.transform = Transform3D(basis, pos)
	if amp > 0.0001:
		cam.rotate_object_local(Vector3.FORWARD, sin(_shake_time * 39.0) * amp * 0.30)
	cam.fov = _fov + _fov_boost * fov_scale
