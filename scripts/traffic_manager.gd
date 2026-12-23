class_name TrafficManager
extends Node3D
## Pool of traffic cars (car2.glb / car3.glb), spawning, natural spacing and
## simple lane-change AI.
##   one-way: cars drive in the player's direction, two lanes.
##   two-way: cars drive against the player, the same two left lanes.

const SPAWN_Z := GameConfig.TRAFFIC_SPAWN_Z

var pool: Array[TrafficCar] = []
var active_count := 0
var two_way := false
var speed_level := 1
var density_level := 1
var _spawn_timer := 0.5
var _built := false
var _speed_paces: Array[float] = [24.0, 20.0]     # signed m/s per lane
var _lanes: Array[float] = GameConfig.TRAFFIC_LANES


func configure(p_two_way: bool, p_speed_level: int, p_density_level: int) -> void:
	two_way = p_two_way
	speed_level = clampi(p_speed_level, 0, 2)
	density_level = clampi(p_density_level, 0, 2)
	var table: Array[float] = GameConfig.TRAFFIC_SPEED_TWOWAY_KMH if two_way else GameConfig.TRAFFIC_SPEED_ONEWAY_KMH
	var scale: float = GameConfig.TRAFFIC_SPEED_SCALE[speed_level]
	var dir := -1.0 if two_way else 1.0
	_lanes = GameConfig.TRAFFIC_LANES_TWOWAY if two_way else GameConfig.TRAFFIC_LANES
	_speed_paces.clear()
	for lane in _lanes.size():
		_speed_paces.append(dir * table[lane] / 3.6 * scale)


func build() -> void:
	if _built:
		return
	_built = true
	for i in GameConfig.TRAFFIC_POOL_SIZE:
		var model_id: int = GameConfig.TRAFFIC_MODELS[i % GameConfig.TRAFFIC_MODELS.size()]
		var car := TrafficCar.new()
		car.name = "Traffic_Car%d_%d" % [model_id, i]
		car.model_id = model_id
		add_child(car)
		var model := CarModel.new()
		model.name = "Model"
		car.setup_visual(model)
		model.build(model_id)
		car.half_length = model.half_length - 0.10
		car.half_width = model.half_width
		car.deactivate()
		pool.append(car)


func reset() -> void:
	for car in pool:
		car.deactivate()
	active_count = 0
	_spawn_timer = 0.6
	var lanes_n := _lanes.size()
	# Pre-fill the road ahead with spaced traffic, always leaving the player's
	# carriageway (right side of the road) free in two-way mode.
	var band_count: int = GameConfig.TRAFFIC_DENSITY_PREFILL[density_level]
	for b in band_count:
		var band_z := -58.0 - b * 33.0
		var order: Array[int] = []
		for li in lanes_n:
			order.append(li)
		order.shuffle()
		_spawn_in_lane(order[0], band_z)
		# Fill both lanes on some bands when density allows it.
		if band_count >= 5 and b % 2 == 1:
			_spawn_in_lane(order[1], band_z - randf_range(7.0, 13.0))


func update_traffic(delta: float, player_speed: float) -> int:
	## Returns the number of active cars after recycling/spawning.
	var max_active: int = GameConfig.TRAFFIC_DENSITY_MAX[density_level]
	for car in pool:
		if not car.active:
			continue
		car.ai_timer -= delta
		if car.ai_timer <= 0.0 and car.state == TrafficCar.State.CRUISE:
			car.ai_timer = randf_range(0.30, 0.55)
			_ai_think(car)
		car.update_car(delta, player_speed)
		if car.z > GameConfig.TRAFFIC_DESPAWN_BEHIND or car.z < GameConfig.TRAFFIC_DESPAWN_FRONT:
			car.deactivate()
	active_count = _count_active()
	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		if active_count < max_active and _try_spawn():
			var interval: Vector2 = GameConfig.TRAFFIC_DENSITY_INTERVAL[density_level]
			_spawn_timer = randf_range(interval.x, interval.y)
		else:
			_spawn_timer = 0.25
	return active_count


func _count_active() -> int:
	var n := 0
	for car in pool:
		if car.active:
			n += 1
	return n


func _spawn_in_lane(lane: int, z_pos: float) -> TrafficCar:
	var free: Array[TrafficCar] = []
	for car in pool:
		if not car.active:
			free.append(car)
	if free.is_empty():
		return null
	var car: TrafficCar = free[randi() % free.size()]
	var pace: float = _speed_paces[lane]
	var spread := randf_range(0.92, 1.08) if two_way else randf_range(0.86, 1.14)
	var signed_speed := pace * spread
	car.respawn(lane, _lanes[lane] + randf_range(-0.18, 0.18), z_pos,
		signed_speed, two_way, _lanes)
	return car


func _try_spawn() -> bool:
	var max_gap := 0.0
	var attempts := 10
	for attempt in attempts:
		var lane := randi() % _lanes.size()
		var z_pos := SPAWN_Z - randf_range(0.0, 18.0)
		var min_gap := 24.0 if two_way else 20.0
		if not _lane_gap_free(lane, z_pos, min_gap):
			continue
		if _spawn_in_lane(lane, z_pos) != null:
			return true
	return max_gap > 0.0


func _lane_gap_free(lane: int, z_pos: float, min_gap: float) -> bool:
	for car in pool:
		if not car.active:
			continue
		var in_lane := car.lane == lane or car.target_lane == lane
		if in_lane and absf(car.z - z_pos) < min_gap:
			return false
	return true


func _ai_think(car: TrafficCar) -> void:
	# Reset to the lane pace first; following / lane-change logic may adjust it.
	car.desired_speed = car.cruise_speed
	var dir := -1.0 if car.oncoming else 1.0

	# Closest car ahead in the same lane (relative to this car's direction).
	var blocked_by: TrafficCar = null
	var best_gap := 1e9
	for other in pool:
		if other == car or not other.active:
			continue
		if other.oncoming != car.oncoming:
			continue
		var same_lane := other.lane == car.lane or other.target_lane == car.lane
		if not same_lane and absf(other.x - car.x) > 2.0:
			continue
		var gap := (other.z - car.z) * dir
		if gap > 0.5 and gap < best_gap:
			best_gap = gap
			blocked_by = other

	if blocked_by != null:
		var safe_gap := 10.0 + absf(car.speed) * 0.45
		if best_gap < safe_gap and absf(blocked_by.speed) < absf(car.desired_speed):
			# Slow down smoothly to keep a natural distance.
			car.desired_speed = dir * maxf(absf(blocked_by.speed) - 0.4, 2.0)

	# Oncoming cars never change lanes.
	if car.oncoming or car.lane_change_cooldown > 0.0:
		return

	var wants_change := false
	if blocked_by != null and best_gap < 22.0 and absf(blocked_by.speed) < absf(car.cruise_speed) - 0.8:
		wants_change = true
	elif randf() < 0.04:
		wants_change = true
	if not wants_change:
		return
	var cand := 1 - car.lane
	if _lane_change_safe(car, cand):
		car.start_lane_change(cand)
		var pace: float = _speed_paces[cand]
		car.cruise_speed = pace * (0.86 + randf() * 0.28)
		car.desired_speed = car.cruise_speed


func _lane_change_safe(car: TrafficCar, cand_lane: int) -> bool:
	var lx: float = _lanes[cand_lane]
	for other in pool:
		if other == car or not other.active:
			continue
		var other_lane := other.target_lane if other.state == TrafficCar.State.CHANGING_LANE else other.lane
		if other_lane == cand_lane or absf(other.x - lx) < 2.3:
			var dz := other.z - car.z
			# Behind: needs a 10 m buffer; ahead: needs a 26 m gap.
			if dz > -10.0 and dz < 26.0:
				return false
	return true
