class_name CarModel
extends Node3D
## Loads one of the user's car models (assets/cars/car1.glb .. car3.glb),
## scales and orients it (nose at -Z, wheels on the ground), keeps the
## original materials and textures, prepares the wheels for spin/steer
## animation and adds small rear lamp strips for brake / indicator feedback.

const MODEL_PATHS := {
	1: "res://assets/cars/car1.glb",
	2: "res://assets/cars/car2.glb",
	3: "res://assets/cars/car3.glb",
}
# Forward length in metres and yaw correction so the nose points at -Z.
const MODEL_LENGTH := {1: 4.33, 2: 3.92, 3: 4.55}
const MODEL_YAW := {1: PI * 1.5, 2: PI, 3: 0.0}
const MODEL_WHEEL_RADIUS := {1: 0.305, 2: 0.285, 3: 0.325}
# car2: tyres + rims are separate nodes. car3: tyres are found by material.
const CAR2_WHEEL_NODES := ["Object_29", "Object_30", "Object_31", "Object_32", "Object_36", "Object_37", "Object_38"]
const CAR3_TIRE_MATERIALS := ["Material.003", "Material.010", "Material.012", "Material.015"]
# car1: both tyres of an axle and all four hubcaps are merged into single meshes.
const CAR1_AXLE_MESHES := ["Object_46", "Object_47"]
const CAR1_HUB_MESH = "Object_51"

var car_id := 1
var length := 4.3
var width := 1.8
var height := 1.45
var half_length := 2.15
var half_width := 0.88
var wheel_radius := 0.3
var wheels: Array[Node3D] = []

var _src: Node3D
var _wheels_root: Node3D
var _wheel_info: Array[Dictionary] = []
var _scale := 1.0
var _spin := 0.0
var _steer := 0.0
var _tail_mat: StandardMaterial3D
var _indicator_mat: StandardMaterial3D
var _indicator_nodes: Array[MeshInstance3D] = []
var _lights_on := true
var _braking := false
var _indicator_on := false


func build(id: int) -> void:
	car_id = id
	var packed: PackedScene = load(MODEL_PATHS[car_id])
	_src = packed.instantiate() as Node3D
	_src.name = "Source"
	add_child(_src)

	var yaw: float = MODEL_YAW[car_id]
	var target_len: float = MODEL_LENGTH[car_id]
	var rot := Basis(Vector3.UP, yaw)

	# 1) rotate only: the Z extent is the car length after the yaw correction.
	_src.transform = Transform3D(rot, Vector3.ZERO)
	var raw := _compute_bounds()
	_scale = target_len / maxf(raw.size.z, 0.001)

	# 2) scale and centre on X/Z, rest the tyres on Y = 0.
	var basis := rot.scaled(Vector3.ONE * _scale)
	_src.transform = Transform3D(basis, Vector3.ZERO)
	var b := _compute_bounds()
	var offset := Vector3(-b.get_center().x, -b.position.y, -b.get_center().z)
	_src.transform = Transform3D(basis, offset)
	b = _compute_bounds()
	length = b.size.z
	width = b.size.x
	height = b.size.y
	half_length = length * 0.5
	half_width = minf(width * 0.5, 0.90)     # mirrors make the AABB wider than the body
	wheel_radius = MODEL_WHEEL_RADIUS[car_id]

	_wheels_root = Node3D.new()
	_wheels_root.name = "Wheels"
	add_child(_wheels_root)
	if car_id == 1:
		_setup_wheels_car1()
	else:
		_setup_wheels_separate()
	_build_lamp_rig()
	_apply_wheels()


# --------------------------------------------------------------------------- #
#  Wheel state API
# --------------------------------------------------------------------------- #
func spin_wheels(distance: float) -> void:
	## distance > 0 means the car moved forward (nose at -Z).
	_spin = fposmod(_spin - distance / maxf(wheel_radius, 0.05), TAU)
	_apply_wheels()


func set_steer(angle: float) -> void:
	## Front wheel steering angle in radians (negative = right, positive = left).
	if is_equal_approx(angle, _steer):
		return
	_steer = angle
	_apply_wheels()


func reset_wheels() -> void:
	_spin = 0.0
	_steer = 0.0
	_apply_wheels()


func _apply_wheels() -> void:
	for w in _wheel_info:
		var p: Node3D = w["pivot"]
		var steer := _steer if bool(w["front"]) else 0.0
		p.rotation = Vector3(_spin, steer, 0.0)


# --------------------------------------------------------------------------- #
#  Lamp state API
# --------------------------------------------------------------------------- #
func set_lights(on: bool) -> void:
	_lights_on = on
	_update_tail()


func set_brake(on: bool) -> void:
	if _braking == on:
		return
	_braking = on
	_update_tail()


func set_indicator(on: bool) -> void:
	if _indicator_on == on:
		return
	_indicator_on = on
	for n in _indicator_nodes:
		n.visible = on


func reset_state() -> void:
	_spin = 0.0
	_steer = 0.0
	_braking = false
	_lights_on = true
	_indicator_on = false
	for n in _indicator_nodes:
		n.visible = false
	_update_tail()
	_apply_wheels()


func _update_tail() -> void:
	if _tail_mat == null:
		return
	if _braking:
		_tail_mat.emission_energy_multiplier = 4.2
	elif _lights_on:
		_tail_mat.emission_energy_multiplier = 1.35
	else:
		_tail_mat.emission_energy_multiplier = 0.25


# --------------------------------------------------------------------------- #
#  Geometry helpers
# --------------------------------------------------------------------------- #
func _collect_children(node: Node, xf: Transform3D, out: Array) -> void:
	for ch in node.get_children():
		if ch is Node3D:
			var cxf := xf * (ch as Node3D).transform
			if ch is MeshInstance3D:
				out.append({"mi": ch, "xf": cxf})
			_collect_children(ch, cxf, out)


func _mesh_entries() -> Array:
	var out: Array = []
	_collect_children(_src, _src.transform, out)
	return out


func _compute_bounds() -> AABB:
	var out := AABB()
	var first := true
	for e in _mesh_entries():
		var mi: MeshInstance3D = e["mi"]
		var ab: AABB = (e["xf"] as Transform3D) * mi.get_aabb()
		if first:
			out = ab
			first = false
		else:
			out = out.merge(ab)
	return out


func _has_material(mi: MeshInstance3D, names: Array) -> bool:
	if mi.mesh == null:
		return false
	for i in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(i)
		if m != null and names.has(m.resource_name):
			return true
	return false


func _add_pivot(center: Vector3, front: bool) -> Node3D:
	var p := Node3D.new()
	p.name = "Wheel"
	p.position = center
	_wheels_root.add_child(p)
	_wheel_info.append({"pivot": p, "front": front})
	wheels.append(p)
	return p


func _attach(mi: MeshInstance3D, xf: Transform3D, pivot: Node3D) -> void:
	## Moves mi under pivot while keeping its place in the car.
	var old_parent := mi.get_parent()
	if old_parent != null:
		old_parent.remove_child(mi)
	pivot.add_child(mi)
	mi.transform = pivot.transform.affine_inverse() * xf


# --------------------------------------------------------------------------- #
#  car2 / car3: wheels are separate meshes, grouped around the tyres
# --------------------------------------------------------------------------- #
func _setup_wheels_separate() -> void:
	var entries := _mesh_entries()
	var centers: Array[Vector3] = []
	for e in entries:
		var mi: MeshInstance3D = e["mi"]
		var is_tire := false
		if car_id == 2:
			is_tire = CAR2_WHEEL_NODES.slice(0, 4).has(str(mi.name))
		else:
			is_tire = _has_material(mi, CAR3_TIRE_MATERIALS)
		if is_tire:
			var ab: AABB = (e["xf"] as Transform3D) * mi.get_aabb()
			centers.append(ab.get_center())
	if centers.is_empty():
		push_warning("CarModel: no wheel meshes found for car%d" % car_id)
		return
	var max_dist := 0.30 if car_id == 2 else 1.40 * _scale
	var max_h := 0.75 if car_id == 2 else 12.6 * _scale
	var pivots: Array[Node3D] = []
	for c in centers:
		pivots.append(_add_pivot(c, c.z < 0.0))
	for e in entries:
		var mi: MeshInstance3D = e["mi"]
		var xf: Transform3D = e["xf"]
		var ab: AABB = xf * mi.get_aabb()
		if ab.size.y > max_h:
			continue
		var ctr := ab.get_center()
		var best := -1
		var best_d := max_dist
		for i in centers.size():
			var d := Vector2(ctr.x - centers[i].x, ctr.z - centers[i].z).length()
			if d < best_d:
				best_d = d
				best = i
		if best >= 0:
			_attach(mi, xf, pivots[best])


# --------------------------------------------------------------------------- #
#  car1: axle pairs and hubcaps are merged -> split into four wheels
# --------------------------------------------------------------------------- #
func _setup_wheels_car1() -> void:
	var entries := _mesh_entries()
	var by_name := {}
	for e in entries:
		by_name[str((e["mi"] as MeshInstance3D).name)] = e

	var tire_parts := {}
	for nm in CAR1_AXLE_MESHES:
		if not by_name.has(nm):
			continue
		var e: Dictionary = by_name[nm]
		var parts := _split_mesh_into_quadrants(e["mi"], e["xf"])
		for key in parts.keys():
			tire_parts[key] = parts[key]
		var mi: MeshInstance3D = e["mi"]
		mi.get_parent().remove_child(mi)
		mi.queue_free()

	var hub_parts := {}
	if by_name.has(CAR1_HUB_MESH):
		var e2: Dictionary = by_name[CAR1_HUB_MESH]
		hub_parts = _split_mesh_into_quadrants(e2["mi"], e2["xf"])
		var mi2: MeshInstance3D = e2["mi"]
		mi2.get_parent().remove_child(mi2)
		mi2.queue_free()

	if tire_parts.is_empty():
		push_warning("CarModel: car1 wheel meshes not found")
		return

	for key in [0, 1, 2, 3]:
		if not tire_parts.has(key):
			continue
		var tire_mesh: ArrayMesh = tire_parts[key]
		var ab := tire_mesh.get_aabb()
		var ctr := ab.get_center()
		var front: bool = key < 2        # keys 0/1 lie in front of the car (z < 0)
		var pivot := _add_pivot(ctr, front)
		_add_recentered_mesh(pivot, tire_mesh, ctr)
		if hub_parts.has(key):
			_add_recentered_mesh(pivot, hub_parts[key], ctr)
		if wheel_radius <= 0.0:
			wheel_radius = ab.size.y * 0.5


func _add_recentered_mesh(pivot: Node3D, mesh: Mesh, center: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "WheelPart"
	mi.mesh = mesh
	mi.position = -center
	pivot.add_child(mi)


func _split_mesh_into_quadrants(mi: MeshInstance3D, xf: Transform3D) -> Dictionary:
	## Splits a merged mesh into four quadrant meshes (front/rear x left/right)
	## in the car's visual space: forward = -Z, left = -X.
	var mesh: Mesh = mi.mesh
	if mesh == null:
		return {}
	# buckets[key][surface] = {mat, tris}
	var buckets := {}
	for si in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(si)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx = arr[Mesh.ARRAY_INDEX]
		var tri_count: int = (idx.size() if idx != null else verts.size()) / 3
		var mat := mesh.surface_get_material(si)
		for t in tri_count:
			var i0: int = int(idx[t * 3]) if idx != null else t * 3
			var i1: int = int(idx[t * 3 + 1]) if idx != null else t * 3 + 1
			var i2: int = int(idx[t * 3 + 2]) if idx != null else t * 3 + 2
			var ctr := (xf * verts[i0] + xf * verts[i1] + xf * verts[i2]) / 3.0
			var key := 0
			if ctr.z >= 0.0:
				key += 2
			if ctr.x >= 0.0:
				key += 1
			if not buckets.has(key):
				buckets[key] = {}
			if not buckets[key].has(si):
				buckets[key][si] = {"mat": mat, "tris": []}
			buckets[key][si]["tris"].append([i0, i1, i2])

	var out := {}
	for key in buckets.keys():
		var am := ArrayMesh.new()
		for si in buckets[key].keys():
			var arr2 := mesh.surface_get_arrays(si)
			var verts2: PackedVector3Array = arr2[Mesh.ARRAY_VERTEX]
			var norms2 = arr2[Mesh.ARRAY_NORMAL]
			var tris: Array = buckets[key][si]["tris"]
			var sv := PackedVector3Array()
			for tri in tris:
				for vi in tri:
					sv.append(xf * verts2[int(vi)])
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = sv
			if norms2 != null:
				var sn := PackedVector3Array()
				var nb := xf.basis
				for tri in tris:
					for vi in tri:
						sn.append((nb * (norms2[int(vi)] as Vector3)).normalized())
				arrays[Mesh.ARRAY_NORMAL] = sn
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			am.surface_set_material(am.get_surface_count() - 1, buckets[key][si]["mat"])
		out[key] = am
	return out


# --------------------------------------------------------------------------- #
#  Rear lamp strips (brake + indicator feedback)
# --------------------------------------------------------------------------- #
func _build_lamp_rig() -> void:
	var rear_z := half_length + 0.012
	var lamp_y := height * 0.44
	var lamp_x := minf(half_width * 0.64, 0.68)

	_tail_mat = StandardMaterial3D.new()
	_tail_mat.albedo_color = Color(0.38, 0.02, 0.02)
	_tail_mat.roughness = 0.28
	_tail_mat.emission_enabled = true
	_tail_mat.emission = Color(1.0, 0.08, 0.04)
	_tail_mat.emission_energy_multiplier = 1.35

	_indicator_mat = StandardMaterial3D.new()
	_indicator_mat.albedo_color = Color(0.60, 0.28, 0.02)
	_indicator_mat.roughness = 0.28
	_indicator_mat.emission_enabled = true
	_indicator_mat.emission = Color(1.0, 0.46, 0.05)
	_indicator_mat.emission_energy_multiplier = 3.4

	var tail_box := BoxMesh.new()
	tail_box.size = Vector3(0.34, 0.085, 0.035)
	var ind_box := BoxMesh.new()
	ind_box.size = Vector3(0.15, 0.075, 0.040)

	for side in [-1.0, 1.0]:
		var tm := MeshInstance3D.new()
		tm.name = "TailLamp"
		tm.mesh = tail_box
		tm.material_override = _tail_mat
		tm.position = Vector3(side * lamp_x, lamp_y, rear_z)
		tm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(tm)

		var im := MeshInstance3D.new()
		im.name = "IndicatorLamp"
		im.mesh = ind_box
		im.material_override = _indicator_mat
		im.position = Vector3(side * lamp_x, lamp_y, rear_z + 0.012)
		im.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		im.visible = false
		add_child(im)
		_indicator_nodes.append(im)
