extends Node3D
## Development-only model preview for the three user car models in
## assets/cars/. Not used by the game.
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
	plane.size = Vector2(30, 30)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.42, 0.44, 0.45)
	gm.roughness = 0.85
	ground.material_override = gm
	add_child(ground)

	for idx in [1, 2, 3]:
		var name := "car%d" % idx
		var car: Node3D = load("res://assets/cars/%s.glb" % name).instantiate()
		add_child(car)
		var bounds := _bounds(car)
		car.position.y = -bounds.position.y
		bounds.position.y = 0.0
		print("VIEW %s root_children=%s AABB pos=%s size=%s" % [name, str(car.get_children()), str(bounds.position), str(bounds.size)])
		_dump(car, 0)
		await _shots(car, name, bounds, [
			["minusZ", Vector3(0.0, bounds.size.y * 0.9, -bounds.size.z * 2.2)],
			["plusZ", Vector3(0.0, bounds.size.y * 0.9, bounds.size.z * 2.2)],
			["plusX", Vector3(bounds.size.x * 2.2, bounds.size.y * 0.9, 0.0)],
			["plusXZ34", Vector3(bounds.size.x * 1.6, bounds.size.y * 1.2, bounds.size.z * 1.6)],
			["minusXZ34", Vector3(-bounds.size.x * 1.6, bounds.size.y * 1.2, -bounds.size.z * 1.6)],
			["top", Vector3(0.0, maxf(bounds.size.x, bounds.size.z) * 1.8, 0.01)],
		])
		car.queue_free()
		await get_tree().process_frame

	get_tree().quit()


func _bounds(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mi in _meshes(root):
		var ab: AABB = mi.global_transform * mi.get_aabb()
		if first:
			out = ab
			first = false
		else:
			out = out.merge(ab)
	return out


func _meshes(node: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		out.append(node)
	for ch in node.get_children():
		out.append_array(_meshes(ch))
	return out


func _dump(node: Node, depth: int) -> void:
	var extra := ""
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var names: Array[String] = []
		var tex := 0
		if mi.mesh != null:
			for i in mi.mesh.get_surface_count():
				var m := mi.mesh.surface_get_material(i)
				if m is StandardMaterial3D:
					names.append(str(m.resource_name))
					if (m as StandardMaterial3D).albedo_texture != null:
						tex += 1
				else:
					names.append(str(m.resource_name) if m != null else "null")
		var ab := mi.global_transform * mi.get_aabb()
		extra = " ctr=%s size=%s mats=%s tex=%d" % [str(ab.get_center().snapped(Vector3(0.01, 0.01, 0.01))), str(ab.size.snapped(Vector3(0.01, 0.01, 0.01))), str(names), tex]
		if depth > 2:
			print("  ".repeat(depth) + node.name + extra)
	elif depth > 0:
		print("  ".repeat(depth) + node.name)
	for ch in node.get_children():
		_dump(ch, depth + 1)


var cam: Camera3D


func _shots(target: Node3D, prefix: String, bounds: AABB, shots: Array) -> void:
	if cam == null:
		cam = Camera3D.new()
		cam.fov = 40.0
		add_child(cam)
		cam.current = true
	var center := bounds.get_center()
	for s in shots:
		cam.position = center + (s[1] as Vector3)
		cam.look_at(center, Vector3.UP if s[0] != "top" else Vector3(0, 0, -1))
		for i in 6:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [shot_dir, prefix, s[0]])
		print("VIEW saved ", prefix, " ", s[0])
