class_name Fx
extends RefCounted
## One-shot particle effects: collision sparks and crash smoke.

static var _spark_mat: StandardMaterial3D
static var _smoke_mat: StandardMaterial3D


static func _ensure_materials() -> void:
	if _spark_mat == null:
		_spark_mat = Highway.make_particle_material(load("res://assets/fx/spark.png"), true, true)
		_smoke_mat = Highway.make_particle_material(load("res://assets/fx/smoke.png"), false, true)


static func spark_burst(parent: Node, world_pos: Vector3, dir: Vector3, heavy: bool = false) -> void:
	_ensure_materials()
	var p := GPUParticles3D.new()
	p.name = "SparkBurst"
	p.amount = 40 if heavy else 22
	p.lifetime = 0.55
	p.one_shot = true
	p.explosiveness = 1.0
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.direction = dir.normalized() if dir.length() > 0.01 else Vector3.UP
	pm.spread = 60.0
	pm.initial_velocity_min = 4.0
	pm.initial_velocity_max = 16.0 if heavy else 11.0
	pm.gravity = Vector3(0.0, -11.0, 0.0)
	pm.scale_min = 0.35
	pm.scale_max = 0.95 if heavy else 0.7
	pm.color = Color(1.0, 0.78, 0.32, 1.0)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.25
	pm.damping_min = 1.0
	pm.damping_max = 2.5
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.16, 0.16)
	quad.material = _spark_mat
	p.draw_pass_1 = quad
	parent.add_child(p)
	p.global_position = world_pos
	var tree := parent.get_tree()
	if tree:
		tree.create_timer(1.4).timeout.connect(p.queue_free)


static func smoke_plume(parent: Node3D, local_pos: Vector3) -> GPUParticles3D:
	_ensure_materials()
	var p := GPUParticles3D.new()
	p.name = "SmokePlume"
	p.amount = 26
	p.lifetime = 2.4
	p.one_shot = true
	p.explosiveness = 0.25
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = local_pos
	p.visibility_aabb = AABB(Vector3(-6, -2, -6), Vector3(12, 12, 20))
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.0, 1.0, 0.35)
	pm.spread = 32.0
	pm.initial_velocity_min = 1.4
	pm.initial_velocity_max = 3.4
	pm.gravity = Vector3(0.0, 0.9, 0.0)
	pm.scale_min = 1.2
	pm.scale_max = 2.6
	var curve_tex := CurveTexture.new()
	curve_tex.curve = _grow_curve()
	pm.scale_curve = curve_tex
	pm.color = Color(0.32, 0.33, 0.36, 0.72)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.45
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -35.0
	pm.angular_velocity_max = 35.0
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(1.6, 1.6)
	quad.material = _smoke_mat
	p.draw_pass_1 = quad
	parent.add_child(p)
	p.emitting = true
	var tree := parent.get_tree()
	if tree:
		tree.create_timer(4.5).timeout.connect(p.queue_free)
	return p


static func _grow_curve() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.35))
	c.add_point(Vector2(0.35, 0.8))
	c.add_point(Vector2(1.0, 1.6))
	return c
