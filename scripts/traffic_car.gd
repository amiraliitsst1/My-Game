class_name TrafficCar
extends Node3D
## One pooled traffic vehicle (car2.glb or car3.glb). Pooled nodes are
## recycled instead of freed. In two-way mode the car drives the opposite
## way: its speed is negative and the model is turned around.

enum State { CRUISE, CHANGING_LANE, HIT }

var active := false
var model_id := 2
var half_length := 2.0
var half_width := 0.86
var oncoming := false

var lane := 0
var target_lane := 0
var lane_xs: Array[float] = GameConfig.TRAFFIC_LANES
var x := GameConfig.TRAFFIC_LANES[0]
var z := -100.0
var prev_z := -100.0
var yaw := 0.0
var yaw_vel := 0.0
var drift_vel := 0.0

var speed := 25.0               # signed: + same direction as player, - oncoming
var desired_speed := 25.0
var cruise_speed := 25.0        # signed free-road speed
var state: int = State.CRUISE
var passed := false
var ai_timer := 0.0
var lane_change_cooldown := 0.0
var hit_timer := 0.0
var blink_time := 0.0
var hazard_on := false
var indicator_override := false
var _indicator_on := false

var model: CarModel


func setup_visual(car_model: CarModel) -> void:
	model = car_model
	model.name = "Model"
	add_child(model)


func respawn(lane_index: int, x_pos: float, z_pos: float, signed_speed: float, is_oncoming: bool, lane_centers: Array[float]) -> void:
	active = true
	visible = true
	lane = lane_index
	target_lane = lane_index
	lane_xs = lane_centers
	oncoming = is_oncoming
	x = x_pos
	z = z_pos
	prev_z = z_pos
	yaw = 0.0
	yaw_vel = 0.0
	drift_vel = 0.0
	speed = signed_speed
	desired_speed = signed_speed
	cruise_speed = signed_speed
	state = State.CRUISE
	passed = false
	ai_timer = randf_range(0.2, 0.9)
	lane_change_cooldown = randf_range(1.0, 3.5)
	hit_timer = 0.0
	hazard_on = false
	indicator_override = false
	_indicator_on = false
	blink_time = randf_range(0.0, 1.0)
	if model:
		model.set_indicator(false)
		model.set_brake(false)
	position = Vector3(x, 0.0, z)
	rotation = Vector3(0.0, PI if oncoming else 0.0, 0.0)


func deactivate() -> void:
	active = false
	visible = false
	indicator_override = false
	_indicator_on = false
	if model:
		model.set_indicator(false)


func update_car(delta: float, player_speed: float) -> void:
	prev_z = z
	blink_time += delta
	if state == State.HIT:
		hit_timer -= delta
		speed = move_toward(speed, 0.0, 7.0 * delta)
		yaw += yaw_vel * delta
		yaw_vel = move_toward(yaw_vel, 0.0, 1.3 * delta)
		x = clampf(x + drift_vel * delta, -10.2, 10.2)
		drift_vel = move_toward(drift_vel, 0.0, 1.8 * delta)
		z += (player_speed - speed) * delta
		_apply_indicator(hazard_on and fmod(blink_time, 0.86) < 0.43)
		position = Vector3(x, 0.0, z)
		rotation.y = yaw + (PI if oncoming else 0.0)
		if model:
			model.spin_wheels(absf(speed) * delta)
		return

	# Cruise / lane change
	speed = move_toward(speed, desired_speed, 2.6 * delta)
	lane_change_cooldown = maxf(0.0, lane_change_cooldown - delta)

	if state == State.CHANGING_LANE and not oncoming:
		var want_yaw := 0.0
		var tx: float = lane_xs[target_lane]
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
		indicator_override = true
		_apply_indicator(fmod(blink_time, 0.86) < 0.43)
	else:
		if state == State.CHANGING_LANE:
			# Oncoming cars never change lanes.
			state = State.CRUISE
			x = lane_xs[lane]
		yaw = lerp_angle(yaw, 0.0, 1.0 - exp(-delta * 5.0))
		indicator_override = false
		_apply_indicator(false)

	z += (player_speed - speed) * delta
	position = Vector3(x, 0.0, z)
	rotation.y = yaw + (PI if oncoming else 0.0)
	if model:
		# Oncoming cars are turned around, so they roll forward by |speed|.
		model.spin_wheels(absf(speed) * delta)


func start_lane_change(new_lane: int) -> void:
	if oncoming:
		return
	target_lane = new_lane
	state = State.CHANGING_LANE
	blink_time = 0.0
	indicator_override = true


func take_hit(push_dir: float) -> void:
	## Reaction to being hit by the player: lose control and spin out.
	state = State.HIT
	hit_timer = 4.5
	hazard_on = true
	blink_time = 0.0
	var sign_speed := signf(speed)
	if sign_speed == 0.0:
		sign_speed = 1.0
	speed = sign_speed * maxf(3.0, absf(speed) * 0.4)
	desired_speed = speed
	if absf(push_dir) < 0.1:
		push_dir = 1.0 if randf() > 0.5 else -1.0
	yaw_vel = push_dir * randf_range(1.4, 2.4)
	drift_vel = push_dir * randf_range(1.2, 2.4)


func _apply_indicator(on: bool) -> void:
	if model and on != _indicator_on:
		_indicator_on = on
		model.set_indicator(on)
