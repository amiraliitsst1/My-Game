class_name PlayerCar
extends Node3D
## The player's Peugeot 405. The car stays at z = 0; the world scrolls past.
## Handles throttle/brake, smooth lateral steering, body motion, wheels, lights
## and crash animation. Physics is kinematic and tuned for touch controls.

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

var visual: Node3D
var model: Node3D
var mats: CarMaterials
var wheel_fl: Node3D
var wheel_fr: Node3D
var wheel_rl: Node3D
var wheel_rr: Node3D
var dust: GPUParticles3D
var head_spots: Array[SpotLight3D] = []

var _wheel_spin := 0.0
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


func build(body_color: Color = GameConfig.PLAYER_CAR_COLOR) -> void:
	visual = Node3D.new()
	visual.name = "Visual"
	add_child(visual)
	model = (load("res://assets/models/peugeot405.gltf") as PackedScene).instantiate()
	model.name = "Peugeot405Model"
	visual.add_child(model)
	mats = CarMaterials.new(body_color, 0.55, false)
	mats.apply(model)
	wheel_fl = model.find_child("Wheel_FL", true, false)
	wheel_fr = model.find_child("Wheel_FR", true, false)
	wheel_rl = model.find_child("Wheel_RL", true, false)
	wheel_rr = model.find_child("Wheel_RR", true, false)
	_build_headlights()
	_build_dust()
	position = Vector3(x, 0.0, 0.0)
	set_lights(lights_on)


func _build_headlights() -> void:
	for side in [-1.0, 1.0]:
		var spot := SpotLight3D.new()
		spot.position = Vector3(side * 0.52, 0.72, -2.15)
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
	dust.position = Vector3(0.0, 0.10, 2.25)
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

	# --- longitudinal motion ---
	if crashed:
		speed = move_toward(speed, 0.0, 24.0 * delta)
	else:
		if brake:
			speed = maxf(0.0, speed - GameConfig.BRAKE_DECEL * delta)
		elif gas:
			var t := speed / GameConfig.MAX_SPEED
			var accel := 9.2 * (1.0 - pow(t, 1.45)) + 0.35
			speed = minf(GameConfig.MAX_SPEED, speed + accel * delta)
		else:
			speed = maxf(0.0, speed - (2.0 + 0.0007 * speed * speed) * delta)

	# --- lateral steering ---
	var steer_clamped := clampf(steer, -1.0, 1.0)
	steer_vis = move_toward(steer_vis, steer_clamped, delta * 7.5)
	_scrape_cooldown = maxf(0.0, _scrape_cooldown - delta)
	if not crashed:
		var speed_factor := clampf(speed / 15.0, 0.10, 1.0)
		var max_lat := lerpf(10.5, 13.8, clampf(speed / 55.0, 0.0, 1.0)) * speed_factor
		var target_lat := steer_clamped * max_lat
		var response := 26.0 if absf(steer_clamped) > 0.05 else 32.0
		lateral_vel = move_toward(lateral_vel, target_lat, response * delta)
		x += lateral_vel * delta
		if x <= GameConfig.PLAYER_MIN_X:
			x = GameConfig.PLAYER_MIN_X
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
		x = clampf(x + lateral_vel * delta, GameConfig.PLAYER_MIN_X, GameConfig.PLAYER_MAX_X)
		lateral_vel = move_toward(lateral_vel, 0.0, 5.5 * delta)
		_crash_yaw += _crash_yaw_vel * delta
		_crash_yaw_vel = move_toward(_crash_yaw_vel, 0.0, 1.9 * delta)
		_crash_roll = lerpf(_crash_roll, _crash_roll_vel, 1.0 - exp(-delta * 5.0))
		_crash_roll_vel = move_toward(_crash_roll_vel, 0.0, 0.5 * delta)
	position.x = x

	# --- visuals ---
	_wheel_spin -= (speed / GameConfig.WHEEL_RADIUS) * delta
	_wheel_spin = fposmod(_wheel_spin, TAU)
	var accel_est := (speed - prev_speed) / maxf(delta, 0.0001)
	var target_pitch := clampf(accel_est * 0.0017, -0.060, 0.030) if not crashed else 0.0
	_pitch = lerpf(_pitch, target_pitch, 1.0 - exp(-delta * 6.0))
	var target_roll := clampf(lateral_vel / 11.0, -1.0, 1.0) * 0.055 if not crashed else 0.0
	_roll = lerpf(_roll, target_roll, 1.0 - exp(-delta * 6.0))
	_bob_time += delta
	_bob = sin(_bob_time * 11.0) * 0.0035 * clampf(speed / 40.0, 0.0, 1.0)
	var yaw := 0.0
	if crashed:
		yaw = _crash_yaw
	else:
		yaw = -atan2(lateral_vel, maxf(speed, 7.0)) * 1.15
	visual.position = Vector3(0.0, _bob, 0.0)
	visual.rotation = Vector3(_pitch, yaw, _roll + _crash_roll)

	var wheel_steer := -steer_vis * 0.30 if not crashed else 0.0
	if wheel_fl:
		wheel_fl.rotation = Vector3(_wheel_spin, wheel_steer, 0.0)
	if wheel_fr:
		wheel_fr.rotation = Vector3(_wheel_spin, wheel_steer, 0.0)
	if wheel_rl:
		wheel_rl.rotation = Vector3(_wheel_spin, 0.0, 0.0)
	if wheel_rr:
		wheel_rr.rotation = Vector3(_wheel_spin, 0.0, 0.0)

	# --- lights ---
	_hazard_time += delta
	var blink := hazard_on and fmod(_hazard_time, 0.86) < 0.43
	mats.set_indicator(blink)
	if braking:
		mats.taillight.emission_energy_multiplier = 2.9
	else:
		mats.taillight.emission_energy_multiplier = 1.15 if lights_on else 0.45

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


func set_lights(on: bool) -> void:
	lights_on = on
	if mats:
		mats.set_lights(on)
	for spot in head_spots:
		spot.visible = on


func set_hazard(on: bool) -> void:
	hazard_on = on
	if not on and mats:
		mats.set_indicator(false)


func set_body_color(color: Color) -> void:
	## Keeps the body paint a separate material so recolouring is one call.
	if mats:
		mats.paint.albedo_color = color


func _scrape_barrier(side: float) -> void:
	if _scrape_cooldown > 0.0:
		return
	_scrape_cooldown = 0.35
	barrier_scraped.emit(int(side))
	_roll += side * -0.05


func apply_minor_hit(push_dir: float) -> void:
	## Small collision: the 405 is shoved sideways and keeps driving.
	lateral_vel = push_dir * 6.0
	_roll += push_dir * 0.08
	speed *= 0.55


func start_crash(push_dir: float, intensity: float) -> void:
	## Heavy collision: the car spins out and the run ends.
	crashed = true
	if absf(push_dir) < 0.15:
		push_dir = 1.0 if randf() > 0.5 else -1.0
	_crash_yaw_vel = push_dir * (2.2 + 1.4 * intensity)
	lateral_vel = push_dir * (5.0 + 3.0 * intensity)
	_crash_roll_vel = -push_dir * (0.35 + 0.25 * intensity)
	speed = minf(speed, maxf(speed * 0.72, 14.0))
	throttle = 0.0
	braking = false
	if dust:
		dust.emitting = false


func reset() -> void:
	x = GameConfig.LANE_CENTERS[1]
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
	if mats:
		mats.set_indicator(false)
		mats.set_lights(lights_on)
