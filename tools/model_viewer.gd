extends Node3D
## Development-only model preview. Not used by the game.
## Run:  godot --path . res://tools/model_viewer.tscn -- --shots=/tmp/shots

var shot_dir := "/tmp/shots"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shot_dir = a.substr(8)
	DirAccess.make_dir_recursive_absolute(shot_dir)

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var pm := PanoramaSkyMaterial.new()
	pm.panorama = load("res://assets/sky/kloofendal_48d_partly_cloudy_puresky_2k.hdr")
	sky.sky_material = pm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -35, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	add_child(sun)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.42, 0.44, 0.45)
	gm.roughness = 0.85
	ground.material_override = gm
	add_child(ground)

	var mats := CarMaterials.new()
	mats.apply(ground)

	# --- hero car ---
	var car: Node3D = load("res://assets/models/peugeot405.gltf").instantiate()
	add_child(car)
	mats.apply(car)
	_dump(car, 0)
	await _shots(car, "hero", [
		["rear", Vector3(0.0, 2.2, 6.2), Vector3(0, 0.9, -4)],
		["rear34", Vector3(3.2, 1.7, 5.0), Vector3(0, 0.75, 0)],
		["side", Vector3(6.5, 1.3, 0.0), Vector3(0, 0.7, 0)],
		["front34", Vector3(-3.4, 1.5, -5.2), Vector3(0, 0.7, 0)],
		["top", Vector3(0.0, 9.0, 5.0), Vector3(0, 0.7, 0)],
	])
	car.queue_free()
	await get_tree().process_frame

	for model in ["pride", "pars", "samand", "p206", "suv", "sedan"]:
		var c: Node3D = load("res://assets/models/%s.gltf" % model).instantiate()
		add_child(c)
		mats.apply(c)
		await _shots(c, model, [
			["rear34", Vector3(3.4, 1.9, 5.4), Vector3(0, 0.75, 0)],
			["front34", Vector3(-3.4, 1.6, -5.4), Vector3(0, 0.7, 0)],
		])
		c.queue_free()
		await get_tree().process_frame

	# --- trees cluster ---
	var trees: Node3D = load("res://assets/models/trees_a.gltf").instantiate()
	add_child(trees)
	mats.apply(trees)
	var cam2 := Camera3D.new()
	add_child(cam2)
	cam2.fov = 55
	cam2.position = Vector3(4.5, 3.0, 44.0)
	cam2.look_at(Vector3(16.0, 5.0, 26.0), Vector3.UP)
	for i in 6:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(shot_dir + "/trees.png")
	print("trees shot saved")
	trees.queue_free()
	await get_tree().process_frame

	# --- all traffic cars in a line ---
	var line := Node3D.new()
	add_child(line)
	var idx := 0
	for model in ["pride", "pars", "samand", "p206", "suv", "sedan"]:
		var c: Node3D = load("res://assets/models/%s.gltf" % model).instantiate()
		c.position = Vector3((idx - 2.5) * 2.6, 0, 0)
		line.add_child(c)
		mats.apply(c)
		idx += 1
	for i in 6:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(shot_dir + "/traffic_line.png")
	print("line shot saved")

	get_tree().quit()


func _dump(node: Node, depth: int) -> void:
	var extra := ""
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var names: Array[String] = []
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			names.append(str(m.resource_name) if m != null else "null")
		extra = " surfaces=" + str(names)
	print("  ".repeat(depth) + node.name + " [" + node.get_class() + "]" + extra)
	for ch in node.get_children():
		_dump(ch, depth + 1)


var cam: Camera3D


func _shots(_target: Node3D, prefix: String, shots: Array) -> void:
	if cam == null:
		cam = Camera3D.new()
		cam.fov = 45.0
		add_child(cam)
		cam.current = true
	for s in shots:
		cam.position = s[1]
		cam.look_at(s[2], Vector3.UP)
		for i in 4:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [shot_dir, prefix, s[0]])
		print("saved ", prefix, " ", s[0])
