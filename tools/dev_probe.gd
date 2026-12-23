extends Node
## Development probe: drives the real game through its HUD buttons, checks
## settings, both traffic modes, camera modes, handling, pause, crash and
## menu flows, and captures screenshots. Only loaded with `-- --probe`.
##   godot --path . -- --probe [--shots=/tmp/shots]

const STATE_MENU := 0
const STATE_PLAYING := 1
const STATE_PAUSED := 2
const STATE_CRASHED := 3
const OV_NONE := 0
const OV_MENU := 1
const OV_SETTINGS := 2
const OV_CONTROLS := 3
const OV_PAUSE := 4
const OV_CRASH := 5
const CHUNK_SPAN := float(GameConfig.CHUNK_COUNT - 1) * GameConfig.CHUNK_LENGTH

var main: Node
var hud: Node
var shot_dir := "/tmp/shots"
var shots_enabled := true
var _fail := 0


func _ready() -> void:
	main = get_parent()
	hud = main.hud
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shot_dir = a.substr(8)
	shots_enabled = DisplayServer.get_name() != "headless"
	DirAccess.make_dir_recursive_absolute(shot_dir)
	call_deferred("_run")


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _sleep(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(name: String) -> void:
	if not shots_enabled:
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img:
		img.save_png("%s/%s.png" % [shot_dir, name])
		print("PROBE shot ", name)


func _check(label: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PROBE PASS ", label, " ", detail)
	else:
		_fail += 1
		print("PROBE FAIL ", label, " ", detail)


func _tap_rect(r: Rect2) -> void:
	var pos := r.get_center()
	hud._pointer_down("probe", pos)
	hud._pointer_up("probe")


func _tap_btn(id: String) -> bool:
	hud._layout()
	if not hud._overlay_buttons.has(id):
		print("PROBE FAIL missing button ", id)
		_fail += 1
		return false
	_tap_rect(hud._overlay_buttons[id])
	return true


func _tap_option(group: String, idx: int) -> bool:
	hud._layout()
	for row in hud._option_rows:
		if str(row["group"]) == group:
			var chips: Array = row["chips"]
			if idx < chips.size():
				_tap_rect(chips[idx])
				return true
	print("PROBE FAIL missing option ", group, " ", idx)
	_fail += 1
	return false


func _active() -> Array:
	var out: Array = []
	for car in main.traffic.pool:
		if car.active:
			out.append(car)
	return out


func _avg_abs_speed() -> float:
	var arr := _active()
	if arr.is_empty():
		return 0.0
	var total := 0.0
	for car in arr:
		total += absf(car.speed)
	return total / arr.size()


func _cars_in_lanes(min_x: float, max_x: float) -> bool:
	for car in _active():
		if car.x < min_x or car.x > max_x:
			return false
	return true


func _run() -> void:
	await _sleep(0.8)
	print("PROBE start state=", main.state, " overlay=", hud.overlay, " cars=", _active().size())
	print("PROBE models player_len=", snappedf(main.player.model.length, 0.01), " wheels=", main.player.model.wheels.size(),
		" traffic_model_ids=", main.traffic.pool[0].model_id, ",", main.traffic.pool[1].model_id,
		" traffic_len=", snappedf(main.traffic.pool[0].model.length, 0.01), ",", snappedf(main.traffic.pool[1].model.length, 0.01))
	_check("starts_in_menu", main.state == STATE_MENU and hud.overlay == OV_MENU)
	_check("player_is_car1", main.player.model.car_id == 1)
	# car1 nose check: headlights (WhiteGlass) must sit in front of the car (z < 0).
	var head_z := 0.0
	var head_found := false
	for e in main.player.model._mesh_entries():
		var mi: MeshInstance3D = e["mi"]
		if mi.mesh == null:
			continue
		if main.player.model._has_material(mi, ["WhiteGlass"]):
			var ab: AABB = (e["xf"] as Transform3D) * mi.get_aabb()
			head_z = ab.get_center().z
			head_found = true
			break
	_check("player_nose_forward", head_found and head_z < -1.0, "headlights_z=%.2f" % head_z)
	_check("traffic_is_car2_car3", main.traffic.pool[0].model.car_id == 2 and main.traffic.pool[1].model.car_id == 3)
	_check("prefill_oneway", _active().size() > 0 and _cars_in_lanes(2.0, 8.0), "cars=" + str(_active().size()))
	await _shot("01_menu")

	# --- one-way traffic check ---
	var all_forward := true
	for car in _active():
		if car.oncoming or car.speed <= 0.0:
			all_forward = false
	_check("oneway_direction", all_forward)

	# --- settings: two-way mode ---
	_tap_option("mode", 1)
	await _wait(2)
	var all_oncoming := _active().size() > 0
	for car in _active():
		# Oncoming: negative (signed) speed, nose turned toward the player (+Z),
		# and placed on the left carriageway (x < 0).
		var heading_ok := absf(wrapf(absf(car.rotation.y) - PI, -PI, PI)) < 0.2
		if not car.oncoming or car.speed >= 0.0 or car.x > -2.0 or not heading_ok:
			all_oncoming = false
	_check("twoway_direction", main.traffic_two_way and all_oncoming, "cars=" + str(_active().size()))
	_check("twoway_lanes", _cars_in_lanes(-8.0, -2.0))
	await _shot("02_menu_twoway")

	# --- settings: traffic speed (low vs high) ---
	_tap_option("speed", 0)
	await _wait(2)
	var low_speed := _avg_abs_speed()
	_tap_option("speed", 2)
	await _wait(2)
	var high_speed := _avg_abs_speed()
	_check("speed_setting", high_speed > low_speed * 1.4, "low=%.1f high=%.1f" % [low_speed, high_speed])
	print("PROBE speeds km/h low=", snappedf(low_speed * 3.6, 0.1), " high=", snappedf(high_speed * 3.6, 0.1))

	# --- settings: traffic density (low vs high) ---
	_tap_option("density", 0)
	await _wait(2)
	var low_density := _active().size()
	_tap_option("density", 2)
	await _wait(2)
	var high_density := _active().size()
	_check("density_setting", high_density > low_density, "low=%d high=%d" % [low_density, high_density])
	await _shot("03_menu_high_density")

	# Back to default settings for gameplay: one-way, medium speed, medium density.
	_tap_option("mode", 0)
	_tap_option("speed", 1)
	_tap_option("density", 1)
	await _wait(2)

	# --- controls overlay ---
	_tap_btn("controls")
	await _wait(3)
	_check("controls_overlay", hud.overlay == OV_CONTROLS)
	await _shot("04_controls")
	_tap_btn("back")
	await _wait(2)
	_check("controls_back", hud.overlay == OV_MENU)

	# --- start button ---
	_tap_btn("start")
	await _wait(4)
	_check("start_button", main.state == STATE_PLAYING and hud.overlay == OV_NONE)

	# --- road & environment after the start: the GLB road model, no guard
	# rails, no invisible blockers, four lanes, joined sections, MultiMesh
	# trees/bushes/grass that stay off the carriageway. ---
	var hw: Highway = main.highway
	var surf_names: Array[String] = []
	for si in hw.road_mesh.get_surface_count():
		var sm := hw.road_mesh.surface_get_material(si)
		surf_names.append(sm.resource_name if sm else "")
	var rail_gone := true
	for banned in ["Concrete", "Reflector_White", "Reflector_Amber", "Plastic_White"]:
		if surf_names.has(banned):
			rail_gone = false
	_check("road_model_loaded", surf_names.has("Asphalt") and surf_names.has("Line_White") and surf_names.has("Line_Yellow") and surf_names.has("Gravel"), str(surf_names))
	_check("no_guardrail_geometry", rail_gone, str(surf_names))
	var road_aabb: AABB = hw.road_mesh.get_aabb()
	_check("road_section_24m", absf(road_aabb.size.z - 24.0) < 0.05 and absf(road_aabb.size.x - 25.0) < 0.25 and absf(road_aabb.end.y) < 0.05 and absf(road_aabb.position.y + 0.3) < 0.05, "y %.2f..%.2f x %.1f z %.1f" % [road_aabb.position.y, road_aabb.end.y, road_aabb.size.x, road_aabb.size.z])
	var blockers := 0
	for n in main.find_children("*", "StaticBody3D", true, false):
		blockers += 1
	for n in main.find_children("*", "Area3D", true, false):
		blockers += 1
	_check("no_road_blockers", blockers == 0, "static/area=%d" % blockers)
	var lane_list: Array[float] = []
	lane_list.append_array(GameConfig.TRAFFIC_LANES)
	lane_list.append_array(GameConfig.TRAFFIC_LANES_TWOWAY)
	var lanes_ok := lane_list.size() == 4 and GameConfig.LANE_CENTERS.size() == 2
	for lx in lane_list:
		if absf(lx) > GameConfig.PLAYER_MAX_X or absf(lx) > GameConfig.ROAD_PAVED_HALF - 2.0:
			lanes_ok = false
	lanes_ok = lanes_ok and GameConfig.PLAYER_MIN_X <= lane_list[3] and GameConfig.PLAYER_MAX_X >= lane_list[1]
	_check("four_lanes_open", lanes_ok, "lanes=%s" % str(lane_list))
	_check("road_pool", hw.chunks.size() == GameConfig.CHUNK_COUNT and hw.road_mm.instance_count == GameConfig.CHUNK_COUNT)
	var zs: Array[float] = []
	for z in hw.chunk_z:
		zs.append(z)
	zs.sort()
	var joined := zs.size() == GameConfig.CHUNK_COUNT and zs[0] <= -(CHUNK_SPAN - GameConfig.CHUNK_LENGTH) and zs[zs.size() - 1] >= 0.0 and zs[zs.size() - 1] <= GameConfig.CHUNK_LENGTH
	for k in range(1, zs.size()):
		if absf((zs[k] - zs[k - 1]) - GameConfig.CHUNK_LENGTH) > 0.001:
			joined = false
	joined = joined and absf((zs[zs.size() - 1] - zs[0]) - CHUNK_SPAN) < 0.001
	_check("road_sections_join", joined, "z %.1f..%.1f" % [zs[0], zs[zs.size() - 1]])
	var veg_bad := 0
	var veg_left := 0
	var veg_right := 0
	var tree_count := 0
	var bush_count := 0
	var tuft_count := 0
	var min_abs_x := 1e9
	var layers_ok := true
	for i in hw.chunks.size():
		var layers: Array = [hw.oaks_full[i], hw.bushes_a[i], hw.bushes_b[i], hw.grass_tufts[i], hw.weed_tufts[i]]
		for layer in layers:
			var mm: MultiMesh = (layer as MultiMeshInstance3D).multimesh
			if mm == null or mm.transform_format != MultiMesh.TRANSFORM_3D:
				layers_ok = false
				continue
			if mm.visible_instance_count <= 0 or mm.visible_instance_count > mm.instance_count:
				layers_ok = false
		# The dummy renderer does not keep MultiMesh buffers, so the layout
		# is checked through the same pure function that feeds the MultiMeshes.
		var data: Dictionary = Highway.layout_data(hw.chunk_seed[i])
		var plant_sets: Array = [
			[data["trees"], true], [data["bushes"][0], false], [data["bushes"][1], false],
			[data["grass"], false], [data["weeds"], false],
		]
		for set_i in plant_sets.size():
			var is_tree: bool = plant_sets[set_i][1]
			for t in plant_sets[set_i][0]:
				var tf: Transform3D = t
				var px: float = tf.origin.x
				min_abs_x = minf(min_abs_x, absf(px))
				if px < 0.0:
					veg_left += 1
				else:
					veg_right += 1
				var reach: float = absf(px) - tf.basis.x.length() * 1.20
				if is_tree:
					tree_count += 1
					reach = absf(px) - tf.basis.x.length() * 1.06
				elif set_i <= 2:
					bush_count += 1
				else:
					tuft_count += 1
				if reach < 10.9 or absf(px) > 100.0:
					veg_bad += 1
	_check("env_multimesh", layers_ok and hw.oaks_full.size() == hw.chunks.size() and hw.grass_tufts.size() == hw.chunks.size())
	_check("trees_both_sides", tree_count > 0 and veg_left > 0 and veg_right > 0, "trees=%d plants=%d left=%d right=%d" % [tree_count, tree_count + bush_count + tuft_count, veg_left, veg_right])
	_check("grass_and_bushes", bush_count > 0 and tuft_count > 0, "bushes=%d tufts=%d" % [bush_count, tuft_count])
	_check("plants_off_road", veg_bad == 0 and min_abs_x >= 12.5, "bad=%d min_x=%.2f" % [veg_bad, min_abs_x])
	var lod_ok := true
	for i in hw.chunks.size():
		var near_chunk: bool = hw.chunk_z[i] > -Highway.LOD_DISTANCE
		if hw.oaks_full[i].visible != near_chunk or hw.oaks_lod[i].visible == near_chunk:
			lod_ok = false
	_check("oak_lod", lod_ok)

	# --- no invisible barrier at the road centre: the car can cross the centre
	# line and sit on the opposite lanes, and it does not scrape there. ---
	var left_lane: float = GameConfig.TRAFFIC_LANES_TWOWAY[0]
	main.player.x = left_lane
	main.player.lateral_vel = 0.0
	var scrape_before: int = main.player._scrape_cooldown
	await _wait(3)
	_check("center_line_open", absf(main.player.x - left_lane) < 0.05 and main.state == STATE_PLAYING, "x=%.2f" % main.player.x)
	_check("no_center_scrape", main.player._scrape_cooldown <= scrape_before, "x=%.2f cd=%.2f" % [main.player.x, main.player._scrape_cooldown])

	# --- real side edge still holds the car on the road ---
	main.player.x = GameConfig.PLAYER_MIN_X - 0.2
	main.player.lateral_vel = -3.0
	await _wait(2)
	_check("left_road_edge_holds", main.player.x >= GameConfig.PLAYER_MIN_X - 0.01, "x=%.2f" % main.player.x)
	main.player.x = GameConfig.PLAYER_START_X
	main.player.lateral_vel = 0.0

	var start_kmh: float = main.player.get_speed_kmh()
	await _shot("05_gameplay_chase")

	# --- pedals: gas (hold / release) ---
	var gas_pos: Vector2 = (hud._rects["gas"] as Rect2).get_center()
	hud._pointer_down("gp", gas_pos)
	await _sleep(1.2)
	var gas_held: bool = hud.is_pad_pressed("gas")
	var after_gas: float = main.player.get_speed_kmh()
	hud._pointer_up("gp")
	await _sleep(0.15)
	_check("gas_hold", gas_held and after_gas > start_kmh + 12.0, "%.1f -> %.1f km/h" % [start_kmh, after_gas])
	_check("gas_release", not hud.is_pad_pressed("gas"))

	# --- pedals: brake (hold / release) ---
	var brake_pos: Vector2 = (hud._rects["brake"] as Rect2).get_center()
	var before_brake: float = main.player.get_speed_kmh()
	hud._pointer_down("bp", brake_pos)
	await _sleep(0.45)
	var brake_held: bool = hud.is_pad_pressed("brake")
	var after_brake: float = main.player.get_speed_kmh()
	hud._pointer_up("bp")
	await _sleep(0.1)
	_check("brake_hold", brake_held and after_brake < before_brake - 20.0, "%.1f -> %.1f km/h" % [before_brake, after_brake])
	_check("brake_release", not hud.is_pad_pressed("brake"))

	# --- steering pads + front wheel steering visual ---
	main.player.x = GameConfig.PLAYER_START_X
	var x0: float = main.player.x
	var right_pos: Vector2 = hud._pad_centers["right"]
	hud._pointer_down("rp", right_pos)
	await _sleep(0.55)
	var steer_wheel_y: float = (main.player.model._wheel_info[0]["pivot"] as Node3D).rotation.y
	var spin_during: float = main.player.model._spin
	var x_right: float = main.player.x
	hud._pointer_up("rp")
	await _sleep(0.15)
	_check("right_pad", x_right > x0 + 0.8 and not hud.is_pad_pressed("right"), "x %.2f -> %.2f" % [x0, x_right])
	_check("front_wheel_steers", absf(steer_wheel_y) > 0.05, "wheel_yaw=%.2f" % steer_wheel_y)
	_check("wheels_spin", absf(spin_during) > 0.1, "spin=%.2f" % spin_during)
	var left_pos: Vector2 = hud._pad_centers["left"]
	hud._pointer_down("lp", left_pos)
	await _sleep(0.6)
	var x_left: float = main.player.x
	hud._pointer_up("lp")
	await _sleep(0.15)
	_check("left_pad", x_left < x_right - 0.8 and not hud.is_pad_pressed("left"), "x %.2f -> %.2f" % [x_right, x_left])

	# --- natural spacing: no two cars in the same lane overlap ---
	var min_gap := 1e9
	var active_snapshot := _active()
	for i in active_snapshot.size():
		for j in range(i + 1, active_snapshot.size()):
			var a: TrafficCar = active_snapshot[i]
			var b: TrafficCar = active_snapshot[j]
			if a.oncoming == b.oncoming and absf(a.x - b.x) < 1.5:
				min_gap = minf(min_gap, absf(a.z - b.z))
	_check("traffic_spacing", min_gap > 4.2, "min_gap=%.1f cars=%d" % [min_gap, active_snapshot.size()])

	# --- high speed handling (free right shoulder) ---
	main.player.x = 8.9
	main.player.lateral_vel = 0.0
	Input.action_press("accelerate")
	await _sleep(6.5)
	Input.action_release("accelerate")
	var top_kmh: float = main.player.get_speed_kmh()
	_check("acceleration", top_kmh > 170.0 and main.state == STATE_PLAYING, "%.1f km/h" % top_kmh)
	print("PROBE handling speed=", snappedf(top_kmh, 0.1), " x=", snappedf(main.player.x, 0.01), " gear=", main.player.get_gear())
	var x_fast: float = main.player.x
	Input.action_press("steer_right")
	await _sleep(0.30)
	var slide: float = absf(main.player.lateral_vel)
	Input.action_release("steer_right")
	await _sleep(0.25)
	_check("high_speed_steer_stable", absf(main.player.x - x_fast) > 0.2 and absf(main.player.x - x_fast) < 3.6 and slide < 9.0, "dx=%.2f lat=%.2f" % [absf(main.player.x - x_fast), slide])

	# --- endless road & nature: recycle every chunk once and check the road
	# stays continuous, fully planted and never repeats the same layout. ---
	var seed_before: int = hw.chunk_seed[0]
	var tree_before: Transform3D = Highway.layout_data(seed_before)["trees"][0]
	var bush_before: Transform3D = Highway.layout_data(seed_before)["bushes"][0][0]
	for step in GameConfig.CHUNK_COUNT:
		hw.scroll(GameConfig.CHUNK_LENGTH)
	var seed_after: int = hw.chunk_seed[0]
	var tree_after: Transform3D = Highway.layout_data(seed_after)["trees"][0]
	var bush_after: Transform3D = Highway.layout_data(seed_after)["bushes"][0][0]
	var zs2: Array[float] = []
	for z in hw.chunk_z:
		zs2.append(z)
	zs2.sort()
	var endless_ok := zs2.size() == GameConfig.CHUNK_COUNT and zs2[0] <= -(CHUNK_SPAN - GameConfig.CHUNK_LENGTH) and zs2[zs2.size() - 1] >= 0.0 and zs2[zs2.size() - 1] <= GameConfig.CHUNK_LENGTH
	for k in range(1, zs2.size()):
		if absf((zs2[k] - zs2[k - 1]) - GameConfig.CHUNK_LENGTH) > 0.001:
			endless_ok = false
	var placed_ok := hw.road_mm.instance_count == GameConfig.CHUNK_COUNT
	for i in hw.chunks.size():
		if absf(hw.chunks[i].position.z - hw.chunk_z[i]) > 0.001:
			placed_ok = false
	_check("endless_road", endless_ok and placed_ok, "z %.1f..%.1f" % [zs2[0], zs2[zs2.size() - 1]])
	var env_filled := true
	for i in hw.chunks.size():
		if hw.oaks_full[i].multimesh.visible_instance_count <= 0 or hw.bushes_a[i].multimesh.visible_instance_count + hw.bushes_b[i].multimesh.visible_instance_count <= 0 or hw.grass_tufts[i].multimesh.visible_instance_count <= 0 or hw.weed_tufts[i].multimesh.visible_instance_count <= 0:
			env_filled = false
	_check("env_infinite", env_filled)
	_check("no_repeat_layout", seed_before != seed_after and (tree_before.origin.distance_to(tree_after.origin) > 0.05 or absf(tree_before.basis.x.length() - tree_after.basis.x.length()) > 0.01 or bush_before.origin.distance_to(bush_after.origin) > 0.05), "tree %.1f,%.1f -> %.1f,%.1f m" % [tree_before.origin.x, tree_before.origin.z, tree_after.origin.x, tree_after.origin.z])

	# --- overtake scoring ---
	main.player.x = 8.9
	var target: TrafficCar = null
	for car in _active():
		if car.z < -20.0:
			target = car
			break
	if target:
		target.lane = 1
		target.target_lane = 1
		target.state = TrafficCar.State.CRUISE
		target.oncoming = false
		target.x = GameConfig.LANE_CENTERS[1]
		target.z = -8.0
		target.prev_z = -8.0
		target.speed = 4.0
		target.desired_speed = 4.0
		target.cruise_speed = 4.0
		target.lane_change_cooldown = 20.0
		target.ai_timer = 5.0
		await _sleep(1.0)
		_check("overtake_score", main.score > 0, "score=%d" % main.score)
		await _shot("06_overtake")
	else:
		_check("overtake_score", false, "no target")

	# --- cameras: 3 modes via HUD button ---
	hud._layout()
	var cam_pos: Vector2 = (hud._rects["camera"] as Rect2).get_center()
	_tap_rect(Rect2(cam_pos, Vector2.ZERO))
	await _sleep(1.2)
	_check("camera_mode_1", main.camera_mode == 1, "cam_y=%.1f" % main.camera_rig.cam.position.y)
	await _shot("07_camera_high")
	_tap_rect(Rect2(cam_pos, Vector2.ZERO))
	await _sleep(1.4)
	_check("camera_mode_2", main.camera_mode == 2 and main.camera_rig.cam.position.y > 20.0, "cam_y=%.1f" % main.camera_rig.cam.position.y)
	await _shot("08_camera_top")
	_tap_rect(Rect2(cam_pos, Vector2.ZERO))
	await _sleep(1.2)
	_check("camera_mode_0", main.camera_mode == 0 and main.camera_rig.cam.position.y < 3.5, "cam_y=%.1f" % main.camera_rig.cam.position.y)
	await _shot("09_camera_chase")

	# --- lights & hazard buttons ---
	hud._layout()
	var lights_before: bool = main.lights_on
	_tap_rect((hud._rects["lights"] as Rect2).grow(4.0))
	await _wait(3)
	_check("lights_button", main.lights_on != lights_before)
	_tap_rect((hud._rects["lights"] as Rect2).grow(4.0))
	_tap_rect((hud._rects["hazard"] as Rect2).grow(4.0))
	await _sleep(0.25)
	_check("hazard_button", main.hazard_on)
	await _shot("10_lights_hazard")
	_tap_rect((hud._rects["hazard"] as Rect2).grow(4.0))
	await _wait(2)

	# --- pause, settings from pause, two-way traffic, resume ---
	hud._layout()
	_tap_rect((hud._rects["pause"] as Rect2).grow(4.0))
	await _wait(5)
	_check("pause_button", main.state == STATE_PAUSED and hud.overlay == OV_PAUSE)
	await _shot("11_pause")
	_tap_btn("settings")
	await _wait(3)
	_check("pause_settings", hud.overlay == OV_SETTINGS)
	await _shot("12_settings")
	_tap_option("mode", 1)
	await _wait(2)
	_check("settings_twoway_active", main.traffic_two_way and _active().size() > 0)
	_tap_btn("back")
	await _wait(2)
	_check("settings_back_to_pause", hud.overlay == OV_PAUSE)
	_tap_btn("resume")
	await _sleep(0.8)
	var oncoming_now := 0
	for car in _active():
		if car.oncoming and car.speed < 0.0:
			oncoming_now += 1
	_check("resume_button", main.state == STATE_PLAYING and hud.overlay == OV_NONE)
	_check("twoway_gameplay", oncoming_now > 0 and _cars_in_lanes(-8.0, -2.0), "oncoming=%d" % oncoming_now)
	await _shot("13_twoway_gameplay")

	# --- two-way crash flow ---
	var crash_car: TrafficCar = null
	for car in _active():
		if car.z < -20.0:
			crash_car = car
			break
	if crash_car:
		# Player steers into the oncoming left lane: head-on crash must happen there.
		main.player.x = GameConfig.TRAFFIC_LANES_TWOWAY[0]
		crash_car.x = GameConfig.TRAFFIC_LANES_TWOWAY[0]
		crash_car.lane = 0
		crash_car.target_lane = 0
		crash_car.oncoming = true
		crash_car.z = -10.0
		crash_car.prev_z = -10.0
		crash_car.speed = -18.0
		crash_car.desired_speed = -18.0
		crash_car.cruise_speed = -18.0
		crash_car.ai_timer = 5.0
		main.player.speed = 24.0
		main.invuln = 0.0
		await _sleep(0.6)
		_check("twoway_crash", main.state == STATE_CRASHED, "state=%d score=%d" % [main.state, main.score])
	else:
		_check("twoway_crash", false, "no target")
	await _sleep(2.2)
	_check("crash_overlay", hud.overlay == OV_CRASH)
	await _shot("14_crash")

	# --- restart from crash overlay ---
	_tap_btn("restart")
	await _sleep(0.6)
	_check("restart_button", main.state == STATE_PLAYING and main.score == 0 and hud.overlay == OV_NONE)
	await _shot("15_restart_twoway")

	# --- pause -> back to main menu ---
	hud._layout()
	_tap_rect((hud._rects["pause"] as Rect2).grow(4.0))
	await _wait(4)
	_tap_btn("menu")
	await _wait(4)
	_check("back_to_menu_button", main.state == STATE_MENU and hud.overlay == OV_MENU)
	await _shot("16_menu_again")

	# --- restore default settings in the menu ---
	_tap_option("mode", 0)
	_tap_option("speed", 1)
	_tap_option("density", 1)
	await _wait(3)

	print("PROBE done fails=", _fail)
	get_tree().quit(0 if _fail == 0 else 1)
