class_name TrafficCar
extends Node3D
## One pooled traffic vehicle. Pooled nodes are recycled instead of freed.

enum State { CRUISE, CHANGING_LANE, HIT }

var active := false
var type_index := 0
var model_name := ""
var half_length := 2.0
var half_width := 0.85

var lane := 1
var target_lane := 1
var x := 5.4
var z := -100.0
var prev_z := -100.0
var yaw := 0.0
var yaw_vel := 0.0
var drift_vel := 0.0

var speed := 25.0
var desired_speed := 25.0
var state: int = State.CRUISE
var passed := false
var ai_timer := 0.0
var lane_change_cooldown := 0.0
var hit_timer := 0.0
var blink_time := 0.0
var hazard_on := false
var _indicator_on := false

var visual: Node3D
var mats: CarMaterials


func setup_visual(visual_node: Node3D, materials: CarMaterials) -> void:
	visual = visual_node
	mats = materials
	add_child(visual)


func respawn(lane_index: int, x_pos: float, z_pos: float, speed_ms: float, color: Color) -> void:
	active = true
	visible = true
	lane = lane_index
	target_lane = lane_index
	x = x_pos
	z = z_pos
	prev_z = z_pos
	yaw = 0.0
	yaw_vel = 0.0
	drift_vel = 0.0
	speed = speed_ms
	desired_speed = speed_ms
	state = State.CRUISE
	passed = false
	ai_timer = randf_range(0.2, 0.9)
	lane_change_cooldown = randf_range(1.0, 3.5)
	hit_timer = 0.0
	hazard_on = false
	_indicator_on = false
	blink_time = randf_range(0.0, 1.0)
	if mats:
		mats.paint.albedo_color = color
		mats.set_indicator(false)
	position = Vector3(x, 0.0, z)
	rotation = Vector3(0.0, 0.0, 0.0)


func deactivate() -> void:
	active = false
	visible = false


func update_car(delta: float, player_speed: float) -> void:
	prev_z = z
	blink_time += delta
	if state == State.HIT:
		hit_timer -= delta
		speed = move_toward(speed, 0.0, 8.0 * delta)
		yaw += yaw_vel * delta
		yaw_vel = move_toward(yaw_vel, 0.0, 1.2 * delta)
		x = clampf(x + drift_vel * delta, 0.8, 10.2)
		drift_vel = move_toward(drift_vel, 0.0, 1.6 * delta)
		z += (player_speed - speed) * delta
		var blink := hazard_on and fmod(blink_time, 0.86) < 0.43
		_apply_indicator(blink)
		position = Vector3(x, 0.0, z)
		rotation.y = yaw
		return

	# Cruise / lane change
	speed = move_toward(speed, desired_speed, 2.6 * delta)
	lane_change_cooldown = maxf(0.0, lane_change_cooldown - delta)

	if state == State.CHANGING_LANE:
		var want_yaw := 0.0
		var tx := GameConfig.lane_x(target_lane)
		var dx := tx - x
		if absf(dx) > 0.04:
			var step := 1.55 * delta
			x += clampf(dx, -step, step)
			want_yaw = -signf(dx) * 0.05
		else:
			x = tx
			lane = target_lane
			state = State.CRUISE
			lane_change_cooldown = 4.0
		yaw = lerp_angle(yaw, want_yaw, 1.0 - exp(-delta * 5.0))
		_apply_indicator(fmod(blink_time, 0.86) < 0.43)
	else:
		yaw = lerp_angle(yaw, 0.0, 1.0 - exp(-delta * 5.0))
		_apply_indicator(false)

	z += (player_speed - speed) * delta
	position = Vector3(x, 0.0, z)
	rotation.y = yaw


func start_lane_change(new_lane: int) -> void:
	target_lane = new_lane
	state = State.CHANGING_LANE
	blink_time = 0.0


func take_hit(push_dir: float) -> void:
	## Reaction to being hit by the player: lose control and spin out.
	state = State.HIT
	hit_timer = 4.5
	hazard_on = true
	blink_time = 0.0
	speed = maxf(3.0, speed * 0.4)
	if absf(push_dir) < 0.1:
		push_dir = 1.0 if randf() > 0.5 else -1.0
	yaw_vel = push_dir * randf_range(1.6, 3.0)
	drift_vel = push_dir * randf_range(1.5, 3.0)


func _apply_indicator(on: bool) -> void:
	if mats and on != _indicator_on:
		_indicator_on = on
		mats.set_indicator(on)
