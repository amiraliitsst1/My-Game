class_name PlayerCar
extends Node3D
## The player's car (assets/cars/car1.glb). The car stays at z = 0; the world
## scrolls past. Handles throttle/brake, smooth speed-sensitive steering,
## body motion, wheels, lights and crash animation. Kinematic physics tuned
## for touch controls and fast lane weaving.

signal barrier_scraped(side: int)

var x := 5.4
var speed := GameConfig.START_SPEED
var lateral_vel := 0.0
var steer_vis := 0.0
var throttle := 0.0
var braking := false
var lights_on := true
var hazard_on := false
var crashed := false
var half_length := 2.05
var half_width := 0.86
var min_x := GameConfig.PLAYER_MIN_X

var visual: Node3D
var model: CarModel
var dust: GPUParticles3D
var head_spots: Array[SpotLight3D] = []

var _pitch := 0.0
var _roll := 0.0
var _bob := 0.0
var _bob_time := 0.0
var _crash_yaw := 0.0
var _crash_yaw_vel := 0.0
var _crash_roll := 0.0
var _crash_roll_vel := 0.0
var _hazard_time := 0.0
var _scrape_cooldown := 0.0
var _dust_mat: ParticleProcessMaterial
var _lat_grip := 8.0


func build() -> void:
	visual = Node3D.new()
	visual.name = "Visual"
	add_child(visual)
	model = CarModel.new()
	model.name = "Car1Model"
	visual.add_child(model)
	model.build(1)
	half_length = model.half_length - 0.10
	half_width = model.half_width
	_build_headlights()
	_build_dust()
	position = Vector3(x, 0.0, 0.0)
	model.set_lights(lights_on)


func _build_headlights() -> void:
	for side in [-1.0, 1.0]:
		var spot := SpotLight3D.new()
		spot.position = Vector3(side * 0.52, 0.70, -model.half_length + 0.25)
		spot.rotation_degrees = Vector3(-5.0, side * 2.0, 0.0)
		spot.light_color = Color(1.0, 0.93, 0.8)
		spot.light_energy = 3.0
		spot.spot_range = 42.0
		spot.spot_angle = 32.0
		spot.spot_attenuation = 1.2
		spot.shadow_enabled = false
		spot.light_specular = 0.4
		visual.add_child(spot)
		head_spots.append(spot)


func _build_dust() -> void:
	dust = GPUParticles3D.new()
	dust.name = "Dust"
	dust.amount = 26
	dust.lifetime = 0.8
	dust.local_coords = false
	dust.position = Vector3(0.0, 0.10, model.half_length + 0.05)
	dust.emitting = false
	dust.visibility_aabb = AABB(Vector3(-4, -1, -2), Vector3(8, 5, 12))
	_dust_mat = ParticleProcessMaterial.new()
	_dust_mat.direction = Vector3(0.0, 0.12, 1.0)
	_dust_mat.spread = 20.0
	_dust_mat.initial_velocity_min = 8.0
	_dust_mat.initial_velocity_max = 16.0
	_dust_mat.gravity = Vector3(0.0, 0.55, 0.0)
	_dust_mat.scale_min = 0.5
	_dust_mat.scale_max = 1.5
	_dust_mat.color = Color(0.80, 0.76, 0.68, 0.26)
	_dust_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_dust_mat.emission_box_extents = Vector3(0.72, 0.04, 0.12)
	dust.process_material = _dust_mat
	var quad := QuadMesh.new()
	quad.size = Vector2(0.95, 0.95)
	quad.material = Highway.make_particle_material(load("res://assets/fx/dust.png"), false, true)
	dust.draw_pass_1 = quad
	add_child(dust)


func update(delta: float, steer: float, gas: bool, brake: bool) -> void:
	throttle = 1.0 if gas and not crashed else 0.0
	braking = brake and not crashed
	var prev_speed := speed

	# --- longitudinal motion: smooth acceleration, strong controlled braking ---
	if crashed:
		speed = move_toward(speed, 0.0, 24.0 * delta)
	else:
		if brake:
			speed = maxf(0.0, speed - GameConfig.BRAKE_DECEL * delta)
		elif gas:
			var t := clampf(speed / GameConfig.MAX_SPEED, 0.0, 1.0)
			var accel := GameConfig.ACCEL_BASE * (1.0 - pow(t, 1.45)) + 0.45
			speed = minf(GameConfig.MAX_SPEED, speed + accel * delta)
		else:
			speed = maxf(0.0, speed - (1.8 + 0.00075 * speed * speed) * delta)

	# --- lateral steering: quick, smooth and speed sensitive ---
	var steer_clamped := clampf(steer, -1.0, 1.0)
	steer_vis = move_toward(steer_vis, steer_clamped, delta * 9.0)
	_scrape_cooldown = maxf(0.0, _scrape_cooldown - delta)
	if not crashed:
		# Lateral authority grows up to ~26 m/s, then tapers a little so the
		# car stays planted and never slides wildly at top speed.
		_lat_grip = lerpf(3.0, 8.2, clampf(speed / 26.0, 0.0, 1.0))
		_lat_grip *= lerpf(1.0, 0.80, clampf((speed - 40.0) / 26.0, 0.0, 1.0))
		var low_speed := clampf(speed / 4.0, 0.0, 1.0)
		var target_lat := steer_vis * _lat_grip * low_speed
		var speed_ratio := clampf(speed / GameConfig.MAX_SPEED, 0.0, 1.0)
		var response := lerpf(24.0, 15.0, speed_ratio)
		if absf(steer_clamped) <= 0.05:
			response = 34.0
		lateral_vel = move_toward(lateral_vel, target_lat, response * delta)
		x += lateral_vel * delta
		if x <= min_x:
			x = min_x
			if lateral_vel < -1.2:
				_scrape_barrier(-1.0)
			lateral_vel = maxf(lateral_vel, 0.0)
			speed = maxf(0.0, speed - 5.0 * delta)
		elif x >= GameConfig.PLAYER_MAX_X:
			x = GameConfig.PLAYER_MAX_X
			if lateral_vel > 1.2:
				_scrape_barrier(1.0)
			lateral_vel = minf(lateral_vel, 0.0)
			speed = maxf(0.0, speed - 5.0 * delta)
	else:
		x = clampf(x + lateral_vel * delta, min_x, GameConfig.PLAYER_MAX_X)
		lateral_vel = move_toward(lateral_vel, 0.0, 5.5 * delta)
		_crash_yaw += _crash_yaw_vel * delta
		_crash_yaw_vel = move_toward(_crash_yaw_vel, 0.0, 1.9 * delta)
		_crash_roll = lerpf(_crash_roll, _crash_roll_vel, 1.0 - exp(-delta * 5.0))
		_crash_roll_vel = move_toward(_crash_roll_vel, 0.0, 0.5 * delta)
	position.x = x

	# --- body motion (pitch from acceleration, roll from lateral load) ---
	var accel_est := (speed - prev_speed) / maxf(delta, 0.0001)
	var target_pitch := clampf(accel_est * 0.0016, -0.055, 0.028) if not crashed else 0.0
	_pitch = lerpf(_pitch, target_pitch, 1.0 - exp(-delta * 6.0))
	var target_roll := 0.0
	if not crashed:
		target_roll = clampf(lateral_vel / maxf(_lat_grip, 1.0), -1.0, 1.0) * 0.050
	_roll = lerpf(_roll, target_roll, 1.0 - exp(-delta * 6.0))
	_bob_time += delta
	_bob = sin(_bob_time * 11.0) * 0.0035 * clampf(speed / 40.0, 0.0, 1.0)
	var yaw := 0.0
	if crashed:
		yaw = _crash_yaw
	else:
		yaw = clampf(-atan2(lateral_vel, maxf(speed, 7.0)), -0.15, 0.15)
	visual.position = Vector3(0.0, _bob, 0.0)
	visual.rotation = Vector3(_pitch, yaw, _roll + _crash_roll)

	# --- wheels: spin with speed, front wheels steer ---
	model.spin_wheels(speed * delta)
	model.set_steer(-steer_vis * 0.42 if not crashed else 0.0)

	# --- lights ---
	_hazard_time += delta
	var blink := hazard_on and fmod(_hazard_time, 0.86) < 0.43
	model.set_indicator(blink)
	model.set_brake(braking)

	# --- dust trail ---
	if dust:
		var kmh := speed * 3.6
		var emitting := (not crashed) and kmh > 55.0
		dust.emitting = emitting
		if emitting:
			_dust_mat.initial_velocity_min = clampf(speed * 0.60, 10.0, 46.0)
			_dust_mat.initial_velocity_max = clampf(speed * 0.92, 14.0, 58.0)


func get_speed_kmh() -> float:
	return speed * 3.6


func get_gear() -> int:
	return GameConfig.gear_for_speed(get_speed_kmh()) + 1


func get_rpm_ratio() -> float:
	return GameConfig.rpm_ratio(get_speed_kmh())


func set_road_bounds(new_min_x: float) -> void:
	## Left road limit: the centre line in one-way, the left road edge in two-way.
	min_x = new_min_x
	x = clampf(x, min_x, GameConfig.PLAYER_MAX_X)
	position.x = x


func set_lights(on: bool) -> void:
	lights_on = on
	if model:
		model.set_lights(on)
	for spot in head_spots:
		spot.visible = on


func set_hazard(on: bool) -> void:
	hazard_on = on
	if not on and model:
		model.set_indicator(false)


func _scrape_barrier(side: float) -> void:
	if _scrape_cooldown > 0.0:
		return
	_scrape_cooldown = 0.35
	barrier_scraped.emit(int(side))
	_roll += side * -0.05


func apply_minor_hit(push_dir: float) -> void:
	## Small collision: the car is shoved sideways and keeps driving.
	lateral_vel = push_dir * 4.5
	_roll += push_dir * 0.07
	speed *= 0.62


func start_crash(push_dir: float, intensity: float) -> void:
	## Heavy collision: the car spins out and the run ends.
	crashed = true
	if absf(push_dir) < 0.15:
		push_dir = 1.0 if randf() > 0.5 else -1.0
	_crash_yaw_vel = push_dir * (1.9 + 1.1 * intensity)
	lateral_vel = push_dir * (4.5 + 2.5 * intensity)
	_crash_roll_vel = -push_dir * (0.26 + 0.18 * intensity)
	speed = minf(speed, maxf(speed * 0.72, 14.0))
	throttle = 0.0
	braking = false
	if model:
		model.set_brake(false)
	if dust:
		dust.emitting = false


func reset() -> void:
	x = GameConfig.lane_x(1)
	speed = GameConfig.START_SPEED
	lateral_vel = 0.0
	steer_vis = 0.0
	throttle = 0.0
	braking = false
	crashed = false
	hazard_on = false
	_crash_yaw = 0.0
	_crash_yaw_vel = 0.0
	_crash_roll = 0.0
	_crash_roll_vel = 0.0
	_pitch = 0.0
	_roll = 0.0
	_hazard_time = 0.0
	position.x = x
	visual.position = Vector3.ZERO
	visual.rotation = Vector3.ZERO
	if model:
		model.reset_state()
		model.set_lights(lights_on)
	if dust:
		dust.emitting = false
