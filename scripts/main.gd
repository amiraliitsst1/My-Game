extends Node3D
## LayeKesh - main game controller.
## Builds the whole scene in code (environment, highway, player, traffic,
## cameras, HUD, audio) and runs the game loop: main menu with settings,
## input, scoring, collisions, pause, crash and the saved record.

enum State { MENU, PLAYING, PAUSED, CRASHED }

const SAVE_PATH := "user://layekesh_save.cfg"

var state: int = State.MENU
var score := 0
var best := 0
var best_at_start := 0
var distance_m := 0.0
var combo := 0
var combo_timer := 0.0
var invuln := 0.0
var play_time := 0.0
var crash_timer := 0.0
var crash_shown := false
var new_record := false
var camera_mode := 0
var lights_on := true
var hazard_on := false
var hazard_blink := false
var hazard_blink_time := 0.0
var overtakes_count := 0
var near_misses_count := 0

# --- start-menu settings ---
var traffic_two_way := false
var traffic_speed_level := 1        # 0 low, 1 medium, 2 high
var traffic_density_level := 1      # 0 low, 1 medium, 2 high

var world_env: WorldEnvironment
var env: Environment
var sun: DirectionalLight3D
var highway: Highway
var player: PlayerCar
var traffic: TrafficManager
var camera_rig: CameraRig
var audio: AudioManager
var hud: HUD
var ui_layer: CanvasLayer
var _tree_mats: Dictionary

# Dev probe support (tools/dev_probe.gd is only attached when --probe is passed)
const DEV_PROBE_PATH := "res://tools/dev_probe.gd"


func _ready() -> void:
	_register_actions()
	_load_save()
	_build_environment()

	var shared_mats := CarMaterials.new()
	_tree_mats = shared_mats.materials

	highway = Highway.new()
	highway.name = "Highway"
	add_child(highway)
	highway.build(_tree_mats)

	player = PlayerCar.new()
	player.name = "Player"
	add_child(player)
	player.build()
	player.barrier_scraped.connect(_on_barrier_scraped)
	lights_on = true

	traffic = TrafficManager.new()
	traffic.name = "Traffic"
	add_child(traffic)
	traffic.build()
	traffic.configure(traffic_two_way, traffic_speed_level, traffic_density_level)
	traffic.reset()

	camera_rig = CameraRig.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	camera_rig.build(player.x)

	audio = AudioManager.new()
	audio.name = "Audio"
	add_child(audio)

	ui_layer = CanvasLayer.new()
	ui_layer.name = "UI"
	add_child(ui_layer)
	hud = HUD.new()
	hud.name = "HUD"
	ui_layer.add_child(hud)
	hud.best = best
	hud.traffic_two_way = traffic_two_way
	hud.speed_level = traffic_speed_level
	hud.density_level = traffic_density_level
	hud.start_pressed.connect(_start_game)
	hud.pause_pressed.connect(_on_pause_pressed)
	hud.resume_pressed.connect(_resume)
	hud.restart_pressed.connect(_restart)
	hud.menu_pressed.connect(_back_to_menu)
	hud.camera_pressed.connect(_toggle_camera)
	hud.lights_pressed.connect(_toggle_lights)
	hud.hazard_pressed.connect(_toggle_hazard)
	hud.option_changed.connect(_on_option_changed)

	best_at_start = best
	state = State.MENU
	hud.show_menu()
	_sync_hud()

	if "--probe" in OS.get_cmdline_user_args():
		var probe_script: Script = load(DEV_PROBE_PATH)
		if probe_script:
			var probe: Node = probe_script.new()
			probe.name = "DevProbe"
			add_child(probe)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		_save_progress()


func _register_actions() -> void:
	var actions := {
		"steer_left": [KEY_LEFT, KEY_A],
		"steer_right": [KEY_RIGHT, KEY_D],
		"accelerate": [KEY_UP, KEY_W],
		"brake": [KEY_DOWN, KEY_S, KEY_SPACE],
		"toggle_camera": [KEY_C],
		"toggle_pause": [KEY_ESCAPE, KEY_P],
		"toggle_lights": [KEY_L],
		"toggle_hazard": [KEY_H],
		"restart": [KEY_R, KEY_ENTER],
	}
	for action_name in actions.keys():
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		for keycode in actions[action_name]:
			var ev := InputEventKey.new()
			ev.physical_keycode = keycode
			InputMap.action_add_event(action_name, ev)


# --------------------------------------------------------------------------- #
#  Scene construction
# --------------------------------------------------------------------------- #
func _build_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	var pm := PanoramaSkyMaterial.new()
	pm.panorama = load("res://assets/sky/kloofendal_48d_partly_cloudy_puresky_2k.hdr")
	pm.energy_multiplier = 1.0
	sky.sky_material = pm
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.82
	env.ambient_light_sky_contribution = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0

	env.glow_enabled = true
	env.glow_normalized = false
	env.glow_intensity = 0.30
	env.glow_strength = 0.9
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.15
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE

	env.fog_enabled = true
	env.fog_light_color = Color(0.68, 0.77, 0.88)
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.12
	env.fog_density = 0.0024
	env.fog_sky_affect = 0.20
	env.fog_aerial_perspective = 0.35

	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.10

	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)

	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-50.0, -34.0, 0.0)
	sun.light_color = Color(1.0, 0.96, 0.89)
	sun.light_energy = 1.55
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 85.0
	sun.directional_shadow_split_1 = 0.28
	sun.directional_shadow_fade_start = 0.85
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.5
	sun.shadow_opacity = 0.92
	add_child(sun)


# --------------------------------------------------------------------------- #
#  Main loop
# --------------------------------------------------------------------------- #
func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	_handle_global_keys()
	match state:
		State.MENU:
			hazard_blink = hazard_on and fmod(hazard_blink_time, 0.86) < 0.43
			camera_rig.update_camera(delta, player.x, 0.0, false)
			audio.update_engine(0.0, 0.0, 0.0, false)
		State.PLAYING:
			_process_playing(delta)
		State.PAUSED:
			pass
		State.CRASHED:
			_process_crashed(delta)
	_sync_hud()


func _handle_global_keys() -> void:
	if Input.is_action_just_pressed("toggle_pause"):
		if state == State.PLAYING:
			_pause()
		elif state == State.PAUSED:
			_resume()
	if state == State.PLAYING:
		if Input.is_action_just_pressed("toggle_camera"):
			_toggle_camera()
		if Input.is_action_just_pressed("toggle_lights"):
			_toggle_lights()
		if Input.is_action_just_pressed("toggle_hazard"):
			_toggle_hazard()
	if Input.is_action_just_pressed("restart"):
		if state == State.MENU:
			_start_game()
		elif state != State.PLAYING:
			_restart()


func _process_playing(delta: float) -> void:
	play_time += delta
	hazard_blink_time += delta
	hazard_blink = hazard_on and fmod(hazard_blink_time, 0.86) < 0.43

	var steer := Input.get_axis("steer_left", "steer_right")
	var gas := Input.is_action_pressed("accelerate")
	var brake := Input.is_action_pressed("brake")
	if hud:
		steer += (1.0 if hud.is_pad_pressed("right") else 0.0) - (1.0 if hud.is_pad_pressed("left") else 0.0)
		gas = gas or hud.is_pad_pressed("gas")
		brake = brake or hud.is_pad_pressed("brake")
	steer = clampf(steer, -1.0, 1.0)

	player.update(delta, steer, gas, brake)
	traffic.update_traffic(delta, player.speed)
	highway.scroll(player.speed * delta)
	distance_m += player.speed * delta

	combo_timer = maxf(0.0, combo_timer - delta)
	if combo_timer <= 0.0:
		combo = 0
	invuln = maxf(0.0, invuln - delta)

	_check_collisions()
	if state == State.PLAYING:
		_check_overtakes()
		camera_rig.update_camera(delta, player.x, player.speed, true)
		audio.update_engine(player.get_speed_kmh(), player.throttle, player.get_rpm_ratio(), true)


func _process_crashed(delta: float) -> void:
	crash_timer += delta
	player.update(delta, 0.0, false, false)
	traffic.update_traffic(delta, player.speed)
	highway.scroll(player.speed * delta)
	camera_rig.update_camera(delta, player.x, player.speed, false)
	audio.update_engine(player.get_speed_kmh(), 0.0, player.get_rpm_ratio(), false)
	if not crash_shown and crash_timer >= 0.85:
		crash_shown = true
		hud.show_crash(score, best, new_record)


func _sync_hud() -> void:
	if hud == null or player == null:
		return
	hud.score = score
	hud.best = best
	hud.speed_kmh = player.get_speed_kmh()
	hud.distance_km = distance_m / 1000.0
	hud.gear = player.get_gear()
	hud.lights_on = lights_on
	hud.hazard_on = hazard_on
	hud.hazard_blink = hazard_blink
	hud.camera_mode = camera_mode
	hud.traffic_two_way = traffic_two_way
	hud.speed_level = traffic_speed_level
	hud.density_level = traffic_density_level


# --------------------------------------------------------------------------- #
#  Collisions & scoring
# --------------------------------------------------------------------------- #
func _check_collisions() -> void:
	if invuln > 0.0:
		return
	for car in traffic.pool:
		if not car.active:
			continue
		if absf(car.z) > car.half_length + player.half_length - 0.35:
			continue
		var dx := absf(car.x - player.x)
		if dx > car.half_width + player.half_width - 0.16:
			continue
		var push_dir := signf(player.x - car.x)
		if push_dir == 0.0:
			push_dir = 1.0 if randf() > 0.5 else -1.0
		var closing := maxf(player.speed - car.speed, 0.0)
		var kmh := player.get_speed_kmh()
		var severe := kmh > 122.0 or closing > 17.0 or car.state == TrafficCar.State.HIT
		var contact := Vector3((player.x + car.x) * 0.5, 0.68, clampf(car.z, -2.2, 2.2))
		car.take_hit(push_dir)
		if severe:
			var intensity := clampf(closing / 28.0 + kmh / 240.0, 0.5, 1.6)
			player.start_crash(push_dir, intensity)
			_enter_crash(contact, intensity)
		else:
			invuln = 1.0
			player.apply_minor_hit(push_dir)
			combo = 0
			combo_timer = 0.0
			Fx.spark_burst(self, contact, Vector3(push_dir * 0.8, 0.6, 0.5), false)
			camera_rig.add_crash_shake(0.11)
			audio.play_crash(0.42)
			hud.show_popup("برخورد! مراقب باش", HUD.ORANGE, 1.0)
			hud.show_combo("")
		return


func _check_overtakes() -> void:
	for car in traffic.pool:
		if not car.active or car.passed:
			continue
		if car.prev_z < 0.05 and car.z >= 0.05:
			car.passed = true
			if car.state == TrafficCar.State.HIT:
				continue
			var gap := absf(car.x - player.x)
			var kmh := player.get_speed_kmh()
			if gap > GameConfig.OVERTAKE_MAX_GAP or kmh < GameConfig.OVERTAKE_MIN_SPEED_KMH:
				continue
			_award_overtake(gap, kmh)


func _award_overtake(gap: float, kmh: float) -> void:
	var speed_factor := clampf(kmh / 100.0, 0.7, 2.5)
	var bonus := 1.0
	var label := "لایی!"
	if gap < GameConfig.STICKY_GAP:
		bonus = 1.7
		label = "لایی چسبان!"
		near_misses_count += 1
	elif gap < GameConfig.CLOSE_GAP:
		bonus = 1.3
		label = "لایی نزدیک!"
		near_misses_count += 1
	if combo_timer <= 0.0:
		combo = 0
	combo = clampi(combo + 1, 1, GameConfig.COMBO_MAX)
	combo_timer = GameConfig.COMBO_WINDOW
	var multiplier := 1.0 + 0.25 * float(combo - 1)
	var raw := 100.0 * speed_factor * bonus * multiplier
	var pts := int(round(raw / 10.0)) * 10
	score += pts
	overtakes_count += 1
	if score > best:
		best = score
		_save_progress()
	hud.show_popup("%s +%s" % [label, GameConfig.to_persian_digits(pts)], HUD.YELLOW if bonus < 1.5 else HUD.ORANGE, 1.2)
	if combo >= 2:
		hud.show_combo("زنجیره ×" + GameConfig.to_persian_digits(combo))
	audio.play_overtake()


func _enter_crash(contact: Vector3, intensity: float) -> void:
	state = State.CRASHED
	crash_timer = 0.0
	crash_shown = false
	new_record = score > best_at_start and score > 0
	if score > best:
		best = score
	_save_progress()
	player.set_hazard(false)
	Fx.spark_burst(self, contact, Vector3(randf_range(-0.8, 0.8), 0.9, 0.6), true)
	camera_rig.add_crash_shake(0.32 + 0.12 * intensity)
	audio.play_crash(1.0)
	Fx.smoke_plume(player, Vector3(0.0, 0.92, -1.25))


func _on_barrier_scraped(side: int) -> void:
	if state != State.PLAYING:
		return
	var pos := Vector3(player.x + float(side) * 0.85, 0.55, randf_range(-1.0, 1.0))
	Fx.spark_burst(self, pos, Vector3(-float(side) * 0.6, 0.7, 0.7), false)
	camera_rig.add_crash_shake(0.05)
	audio.play_crash(0.16)


# --------------------------------------------------------------------------- #
#  Buttons / state changes
# --------------------------------------------------------------------------- #
func _on_pause_pressed() -> void:
	_pause()


func _pause() -> void:
	if state != State.PLAYING:
		return
	state = State.PAUSED
	hud.show_pause(score, best)
	audio.update_engine(0.0, 0.0, 0.0, false)
	audio.play_click()
	_save_progress()


func _resume() -> void:
	if state != State.PAUSED:
		return
	state = State.PLAYING
	hud.hide_overlay()
	audio.play_click()


func _start_game() -> void:
	score = 0
	distance_m = 0.0
	combo = 0
	combo_timer = 0.0
	invuln = 0.0
	play_time = 0.0
	crash_timer = 0.0
	crash_shown = false
	new_record = false
	overtakes_count = 0
	near_misses_count = 0
	hazard_on = false
	hazard_blink = false
	hazard_blink_time = 0.0
	best_at_start = best
	player.reset()
	player.set_lights(lights_on)
	player.set_hazard(false)
	traffic.configure(traffic_two_way, traffic_speed_level, traffic_density_level)
	traffic.reset()
	camera_rig.reset(player.x)
	hud.reset_hud()
	state = State.PLAYING
	audio.play_click()
	_sync_hud()


func _restart() -> void:
	_start_game()


func _back_to_menu() -> void:
	if state == State.PLAYING or state == State.MENU:
		return
	score = 0
	distance_m = 0.0
	combo = 0
	combo_timer = 0.0
	invuln = 0.0
	crash_timer = 0.0
	crash_shown = false
	new_record = false
	hazard_on = false
	hazard_blink = false
	best_at_start = best
	player.reset()
	player.set_lights(lights_on)
	player.set_hazard(false)
	traffic.configure(traffic_two_way, traffic_speed_level, traffic_density_level)
	traffic.reset()
	camera_rig.reset(player.x)
	hud.show_menu()
	state = State.MENU
	audio.play_click()
	_sync_hud()


func _on_option_changed(group: String, value: int) -> void:
	if state == State.PLAYING or state == State.CRASHED:
		return
	match group:
		"mode":
			traffic_two_way = value == 1
		"speed":
			traffic_speed_level = clampi(value, 0, 2)
		"density":
			traffic_density_level = clampi(value, 0, 2)
	traffic.configure(traffic_two_way, traffic_speed_level, traffic_density_level)
	traffic.reset()
	_save_progress()
	audio.play_click()
	_sync_hud()


func _toggle_camera() -> void:
	if state != State.PLAYING:
		return
	camera_mode = camera_rig.toggle_mode()
	hud.show_popup(camera_rig.mode_name(), Color(0.82, 0.92, 1.0), 0.8)
	audio.play_click()


func _toggle_lights() -> void:
	if state != State.PLAYING:
		return
	lights_on = not lights_on
	player.set_lights(lights_on)
	audio.play_click()


func _toggle_hazard() -> void:
	if state != State.PLAYING:
		return
	hazard_on = not hazard_on
	hazard_blink_time = 0.0
	player._hazard_time = 0.0
	player.set_hazard(hazard_on)
	audio.play_click()


# --------------------------------------------------------------------------- #
#  Save / load
# --------------------------------------------------------------------------- #
func _load_save() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		best = int(cfg.get_value("record", "best", 0))
		traffic_two_way = bool(cfg.get_value("settings", "two_way", false))
		traffic_speed_level = clampi(int(cfg.get_value("settings", "speed_level", 1)), 0, 2)
		traffic_density_level = clampi(int(cfg.get_value("settings", "density_level", 1)), 0, 2)
		best_at_start = best


func _save_progress() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("record", "best", best)
	cfg.set_value("record", "last_score", score)
	cfg.set_value("settings", "two_way", traffic_two_way)
	cfg.set_value("settings", "speed_level", traffic_speed_level)
	cfg.set_value("settings", "density_level", traffic_density_level)
	cfg.save(SAVE_PATH)
