extends Node
## Development probe: drives the real game automatically to validate gameplay
## paths and to capture screenshots. Only loaded when the game is started with
## `-- --probe`. Not used in normal play.
##   godot --path . -- --probe [--shots=/tmp/shots]

var main: Node
var shot_dir := "/tmp/shots"
var shots_enabled := true


func _ready() -> void:
	main = get_parent()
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


func _run() -> void:
	await _sleep(0.9)
	print("PROBE start state=", main.state, " best=", main.best, " cars=", main.traffic.active_count, " speed=", snappedf(main.player.get_speed_kmh(), 0.1))
	await _shot("01_start_chase")

	# --- accelerate & steer ---
	Input.action_press("accelerate")
	await _sleep(2.4)
	print("PROBE accel speed=", snappedf(main.player.get_speed_kmh(), 0.1), " gear=", main.player.get_gear(), " x=", snappedf(main.player.x, 0.01), " dist_m=", snappedf(main.distance_m, 1.0))
	await _shot("02_accelerating")
	Input.action_press("steer_right")
	await _sleep(0.50)
	Input.action_release("steer_right")
	await _sleep(0.20)
	var x_after_right: float = main.player.x
	Input.action_press("steer_left")
	await _sleep(0.60)
	Input.action_release("steer_left")
	await _sleep(0.20)
	print("PROBE steer x_after_right=", snappedf(x_after_right, 0.01), " x_after_left=", snappedf(main.player.x, 0.01))
	await _shot("03_steering")

	# --- close traffic view ---
	var close_car: TrafficCar = null
	for car in main.traffic.pool:
		if car.active:
			close_car = car
			break
	if close_car:
		close_car.z = -16.0
		close_car.prev_z = -16.0
		close_car.x = main.player.x + 3.4
		close_car.lane = 2
		close_car.target_lane = 2
		close_car.speed = 22.0
		close_car.desired_speed = 22.0
		await _sleep(0.25)
		await _shot("03a_traffic_close")

	# --- forced overtake to validate scoring ---
	var target: TrafficCar = null
	for car in main.traffic.pool:
		if car.active and car.z < -20.0:
			target = car
			break
	if target:
		target.z = -5.0
		target.prev_z = -5.0
		target.x = main.player.x + 1.95
		target.speed = 4.0
		target.desired_speed = 4.0
		await _sleep(1.1)
		print("PROBE overtake score=", main.score, " combo=", main.combo, " overtakes=", main.overtakes_count, " target_z=", snappedf(target.z, 0.1))
		await _shot("03b_overtake_popup")

	# --- camera modes ---
	main._toggle_camera()
	await _sleep(0.80)
	await _shot("04_high_camera")
	print("PROBE camera_mode=", main.camera_mode)
	main._toggle_camera()
	await _sleep(0.80)

	# --- lights & hazard buttons ---
	main._toggle_lights()
	await _wait(4)
	var lights_after_toggle: bool = main.lights_on
	main._toggle_lights()
	main._toggle_hazard()
	await _sleep(0.25)
	print("PROBE lights_toggled=", lights_after_toggle, " hazard=", main.hazard_on)
	await _shot("04b_lights_hazard")
	main._toggle_hazard()
	Input.action_release("accelerate")

	# --- pause ---
	await _sleep(0.2)
	main._pause()
	await _wait(6)
	print("PROBE paused state=", main.state)
	await _shot("05_pause")
	main._resume()
	await _sleep(0.2)

	# --- forced high-speed crash to validate crash flow ---
	var target2: TrafficCar = null
	for car in main.traffic.pool:
		if car.active and car.z < -12.0 and car != target:
			target2 = car
			break
	if target2:
		target2.z = -1.8
		target2.prev_z = -1.8
		target2.x = main.player.x
		target2.speed = 18.0
		main.player.speed = 52.0
		main.invuln = 0.0
		await _sleep(0.35)
		print("PROBE crash state=", main.state, " score=", main.score, " best=", main.best, " new_record=", main.new_record)
	else:
		print("PROBE crash skipped: no target")
	await _sleep(3.6)
	await _shot("06_crash")

	# --- restart ---
	main._restart()
	await _sleep(0.7)
	print("PROBE restarted state=", main.state, " speed=", snappedf(main.player.get_speed_kmh(), 0.1), " score=", main.score, " cars=", main.traffic.active_count)
	await _shot("07_restart")
	print("PROBE done")
	get_tree().quit()
