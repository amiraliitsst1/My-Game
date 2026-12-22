class_name TrafficManager
extends Node3D
## Pool of traffic cars, spawning, spacing and simple lane-change AI.

const SPAWN_Z := GameConfig.TRAFFIC_SPAWN_Z

var pool: Array[TrafficCar] = []
var active_count := 0
var _spawn_timer := 0.4
var _type_weights: Array[float] = []
var _type_total := 0.0
var _models: Dictionary = {}
var _type_colors: Array = []


func build() -> void:
	_type_weights.clear()
	_type_total = 0.0
	for t in GameConfig.TRAFFIC_TYPES:
		_type_total += float(t["weight"])
		_type_weights.append(_type_total)
		_models[t["model"]] = load("res://assets/models/%s.gltf" % t["model"])

	for i in GameConfig.TRAFFIC_POOL_SIZE:
		var type_index := _pick_type_index()
		var spec: Dictionary = GameConfig.TRAFFIC_TYPES[type_index]
		var car := TrafficCar.new()
		car.name = "Traffic_%s_%d" % [spec["model"], i]
		car.type_index = type_index
		car.model_name = spec["model"]
		car.half_length = float(spec["length"]) * 0.5
		car.half_width = float(spec["width"]) * 0.5
		add_child(car)
		var visual: Node3D = (_models[car.model_name] as PackedScene).instantiate()
		var colors: Array = spec["colors"]
		var color: Color = colors[randi() % colors.size()]
		var mats := CarMaterials.new(color, 0.45, false)
		mats.apply(visual)
		car.setup_visual(visual, mats)
		car.deactivate()
		pool.append(car)


func _pick_type_index() -> int:
	var r := randf() * _type_total
	for i in _type_weights.size():
		if r <= _type_weights[i]:
			return i
	return _type_weights.size() - 1


func reset() -> void:
	for car in pool:
		car.deactivate()
	active_count = 0
	_spawn_timer = 0.5
	# Pre-fill the road ahead with spaced traffic, always leaving a free lane.
	var bands: Array[float] = [-55.0, -86.0, -118.0, -150.0, -184.0, -218.0, -250.0]
	for band_z in bands:
		var lanes: Array[int] = [0, 1, 2]
		lanes.shuffle()
		var spawn_count := 2 if randf() < 0.35 else 1
		var offset := 0.0
		for k in spawn_count:
			_spawn_in_lane(lanes[k], band_z - offset)
			offset += randf_range(6.0, 12.0)


func update_traffic(delta: float, player_speed: float) -> int:
	## Returns the number of active cars after recycling/spawning.
	for car in pool:
		if not car.active:
			continue
		car.ai_timer -= delta
		if car.ai_timer <= 0.0 and car.state == TrafficCar.State.CRUISE:
			car.ai_timer = randf_range(0.35, 0.6)
			_ai_think(car)
		car.update_car(delta, player_speed)
		if car.z > GameConfig.TRAFFIC_DESPAWN_BEHIND or car.z < GameConfig.TRAFFIC_DESPAWN_FRONT:
			car.deactivate()
	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		if _try_spawn():
			_spawn_timer = randf_range(0.42, 0.95)
		else:
			_spawn_timer = 0.25
	active_count = 0
	for car in pool:
		if car.active:
			active_count += 1
	return active_count


func _active_cars() -> Array[TrafficCar]:
	var out: Array[TrafficCar] = []
	for car in pool:
		if car.active:
			out.append(car)
	return out


func _spawn_in_lane(lane: int, z_pos: float) -> TrafficCar:
	var free: Array[TrafficCar] = []
	for car in pool:
		if not car.active:
			free.append(car)
	if free.is_empty():
		return null
	var car: TrafficCar = free[randi() % free.size()]
	var base_kmh := GameConfig.LANE_SPEED_KMH[lane]
	var speed_ms := base_kmh / 3.6 * randf_range(0.86, 1.14)
	var colors: Array = GameConfig.TRAFFIC_TYPES[car.type_index]["colors"]
	car.respawn(lane, GameConfig.lane_x(lane) + randf_range(-0.25, 0.25), z_pos, speed_ms, colors[randi() % colors.size()])
	return car


func _try_spawn() -> bool:
	if active_count >= GameConfig.TRAFFIC_POOL_SIZE - 2:
		return false
	for attempt in 8:
		var lane := randi() % 3
		var z_pos := SPAWN_Z - randf_range(0.0, 22.0)
		if not _lane_gap_free(lane, z_pos, 22.0):
			continue
		if _blocks_all_lanes(z_pos):
			continue
		if _spawn_in_lane(lane, z_pos) != null:
			return true
	return false


func _lane_gap_free(lane: int, z_pos: float, min_gap: float) -> bool:
	var lx := GameConfig.lane_x(lane)
	for car in pool:
		if not car.active:
			continue
		var in_lane := absf(car.x - lx) < 2.4 or car.target_lane == lane or car.lane == lane
		if in_lane and absf(car.z - z_pos) < min_gap:
			return false
	return true


func _blocks_all_lanes(z_pos: float) -> bool:
	var blocked := [false, false, false]
	for car in pool:
		if not car.active:
			continue
		if absf(car.z - z_pos) < 15.0:
			for l in 3:
				if absf(car.x - GameConfig.lane_x(l)) < 2.3:
					blocked[l] = true
	return blocked[0] and blocked[1] and blocked[2]


func _ai_think(car: TrafficCar) -> void:
	if car.lane_change_cooldown > 0.0:
		return
	# Find the closest car ahead in the same lane.
	var blocked_by: TrafficCar = null
	var best_gap := 1e9
	for other in pool:
		if other == car or not other.active:
			continue
		if absf(other.x - car.x) > 2.0:
			continue
		var gap := car.z - other.z
		if gap > 0.5 and gap < best_gap:
			best_gap = gap
			blocked_by = other
	var wants_change := false
	if blocked_by != null and best_gap < 24.0 and blocked_by.speed < car.desired_speed - 0.8:
		wants_change = true
	elif randf() < 0.06:
		# occasional courtesy move back to the right lane
		wants_change = car.lane < 2 or car.lane > 0
	if not wants_change:
		return
	var candidates: Array[int] = []
	if car.lane > 0:
		candidates.append(car.lane - 1)   # overtaking lane
	if car.lane < 2:
		candidates.append(car.lane + 1)
	for cand in candidates:
		if _lane_change_safe(car, cand):
			car.start_lane_change(cand)
			# Adapt cruising speed to the new lane's pace.
			car.desired_speed = (GameConfig.LANE_SPEED_KMH[cand] / 3.6) * randf_range(0.88, 1.12)
			return


func _lane_change_safe(car: TrafficCar, cand_lane: int) -> bool:
	var lx := GameConfig.lane_x(cand_lane)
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
