class_name Highway
extends Node3D
## Endless straight four-lane highway and its green surroundings.
##
## Road:   assets/cars/highway-straight-section.glb (24 m straight section).
##         The centre concrete barrier and every guard-rail post / reflector
##         are removed when the road mesh is built; asphalt, lane paint and
##         gravel keep their original look. All sections share one MultiMesh.
## Trees:  assets/cars/oak-trees.glb through MultiMesh (full mesh near the
##         player, a lighter leaf-only LOD further away).
## Plants: bushes, grass tufts and wild-flower weeds generated in code and
##         scattered with MultiMesh.
##
## The world is a pool of 24 m chunks. Chunks scroll toward +Z and wrap to the
## front; every recycled chunk gets a new random plant layout, so the road and
## the landscape neither end nor visibly repeat. Plants never enter the road:
## their closest allowed position is beyond the gravel shoulder.

const ROAD_PATH := "res://assets/cars/highway-straight-section.glb"
const OAK_PATH := "res://assets/cars/oak-trees.glb"
const GRASS_DIFF := "res://assets/textures/grass_diff.jpg"
const GRASS_NOR := "res://assets/textures/grass_nor.jpg"
const GRASS_ARM := "res://assets/textures/grass_arm.jpg"
const FOLIAGE_TEX := "res://assets/textures/foliage.jpg"
const GRASS_TUFT_TEX := "res://assets/textures/grass_tuft.png"
const WEED_TUFT_TEX := "res://assets/textures/weed_tuft.png"

const CHUNK := GameConfig.CHUNK_LENGTH          # 24 m = one road section
const COUNT := GameConfig.CHUNK_COUNT           # pooled chunks
const ROAD_Y := -0.3                            # model asphalt top -> y = 0
const LINE_LIFT := 0.012                        # keep lane paint above asphalt
# Guard rails (centre barrier and roadside posts/reflectors) are dropped.
const REMOVE_SURFACES: Array[String] = ["Concrete", "Reflector_White", "Reflector_Amber", "Plastic_White"]
const PAINT_SURFACES: Array[String] = ["Line_White", "Line_Yellow"]

const GRASS_START := 10.7                       # grass plane slips under gravel
const GRASS_HALF := 340.0
const GRASS_Z_FRONT := -500.0
const GRASS_Z_BACK := 90.0
const PLANT_MIN_X := 12.8                       # gravel ends at 12.5 m
const TREE_MIN_X := 11.9
const TREE_CROWN_K := 1.06                      # crown radius per unit of scale
const LOD_DISTANCE := 72.0                      # full 3D oaks in the 3 nearest chunks

const TREE_MAX := 10
const BUSH_MAX := 9
const GRASS_MAX := 96
const WEED_MAX := 32

var road_mesh: ArrayMesh
var road_mm: MultiMesh
var road_mmi: MultiMeshInstance3D
var ground_mesh: ArrayMesh
var chunks: Array[Node3D] = []
var chunk_z: PackedFloat32Array = PackedFloat32Array()
var chunk_seed: Array[int] = []
var oaks_full: Array[MultiMeshInstance3D] = []
var oaks_lod: Array[MultiMeshInstance3D] = []
var bushes_a: Array[MultiMeshInstance3D] = []
var bushes_b: Array[MultiMeshInstance3D] = []
var grass_tufts: Array[MultiMeshInstance3D] = []
var weed_tufts: Array[MultiMeshInstance3D] = []

var _near_state: Array[bool] = []
var _layout_counter := 0
var _oak_meta := {}
var _bush_meshes: Array[Mesh] = []
var _bush_material: StandardMaterial3D
var _tuft_meshes: Array[Mesh] = []
var _card_materials: Array[StandardMaterial3D] = []
var _tree_aabb := AABB(Vector3(-95.0, -0.5, -14.0), Vector3(190.0, 14.0, 28.0))
var _bush_aabb := AABB(Vector3(-45.0, -0.5, -14.0), Vector3(90.0, 4.0, 28.0))
var _tuft_aabb := AABB(Vector3(-45.0, -0.5, -14.0), Vector3(90.0, 2.5, 28.0))


func build(_tree_materials: Dictionary = {}) -> void:
	_build_ground()
	_build_road()
	_build_forest()
	_layout_counter = 0
	for i in COUNT:
		var chunk := Node3D.new()
		chunk.name = "Chunk%d" % i
		var z := _initial_z(i)
		chunk.position = Vector3(0.0, 0.0, z)
		add_child(chunk)
		chunks.append(chunk)
		chunk_z.append(z)
		chunk_seed.append(0)
		_near_state.append(false)
		_add_chunk_layers(chunk)
		_layout_chunk(i, z)


func scroll(distance: float) -> void:
	if distance == 0.0:
		return
	for i in COUNT:
		var z := chunk_z[i] + distance
		if z >= CHUNK:
			z -= CHUNK * COUNT
			_layout_chunk(i, z)
		chunk_z[i] = z
		chunks[i].position.z = z
		var near := z > -LOD_DISTANCE
		if near != _near_state[i]:
			_near_state[i] = near
			oaks_full[i].visible = near
			oaks_lod[i].visible = not near
		road_mm.set_instance_transform(i, Transform3D(Basis(), Vector3(0.0, 0.0, z)))


static func _initial_z(i: int) -> float:
	return CHUNK * float(i - COUNT + 1)


# --------------------------------------------------------------------------- #
#  Road
# --------------------------------------------------------------------------- #
func _build_road() -> void:
	road_mesh = _make_road_mesh()
	road_mm = MultiMesh.new()
	road_mm.transform_format = MultiMesh.TRANSFORM_3D
	road_mm.mesh = road_mesh
	road_mm.instance_count = COUNT
	for i in COUNT:
		road_mm.set_instance_transform(i, Transform3D(Basis(), Vector3(0.0, 0.0, _initial_z(i))))
	road_mmi = MultiMeshInstance3D.new()
	road_mmi.name = "RoadSections"
	road_mmi.multimesh = road_mm
	road_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	road_mmi.custom_aabb = AABB(Vector3(-14.0, -1.0, -CHUNK * COUNT - 16.0), Vector3(28.0, 4.0, CHUNK * COUNT + 40.0))
	add_child(road_mmi)


func _make_road_mesh() -> ArrayMesh:
	var out := ArrayMesh.new()
	var packed: PackedScene = load(ROAD_PATH)
	if packed == null:
		push_warning("Highway: road model not found: " + ROAD_PATH)
		return out
	var inst: Node = packed.instantiate()
	var src: Mesh = null
	for c in inst.get_children():
		if c is MeshInstance3D:
			src = (c as MeshInstance3D).mesh
			break
	if src == null:
		inst.free()
		push_warning("Highway: road model has no mesh")
		return out
	for i in src.get_surface_count():
		var mat: Material = src.surface_get_material(i)
		var mat_name := mat.resource_name if mat != null else ""
		if REMOVE_SURFACES.has(mat_name):
			continue
		var arr := src.surface_get_arrays(i)
		arr = _bake_road_arrays(arr, LINE_LIFT if PAINT_SURFACES.has(mat_name) else 0.0)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(out.get_surface_count() - 1, mat)
		if mat is StandardMaterial3D and (mat_name == "Asphalt" or mat_name == "Gravel"):
			(mat as StandardMaterial3D).texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	inst.free()
	return out


static func _bake_road_arrays(arr: Array, lift: float) -> Array:
	## Turns the model (length along X, width along Z) into game space:
	## length along Z, width along X, asphalt top at y = 0.
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		var v := verts[i]
		verts[i] = Vector3(v.z, v.y + ROAD_Y + lift, -v.x)
	arr[Mesh.ARRAY_VERTEX] = verts
	if arr[Mesh.ARRAY_NORMAL] != null:
		var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		for i in ns.size():
			var n := ns[i]
			ns[i] = Vector3(n.z, n.y, -n.x)
		arr[Mesh.ARRAY_NORMAL] = ns
	if arr[Mesh.ARRAY_TANGENT] != null:
		var ts: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT]
		for i in range(0, ts.size(), 4):
			var tx := ts[i]
			var ty := ts[i + 1]
			var tz := ts[i + 2]
			ts[i] = tz
			ts[i + 1] = ty
			ts[i + 2] = -tx
		arr[Mesh.ARRAY_TANGENT] = ts
	return arr


# --------------------------------------------------------------------------- #
#  Ground
# --------------------------------------------------------------------------- #
func _build_ground() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_st_quad(st, -GRASS_HALF, -GRASS_START, GRASS_Z_FRONT, GRASS_Z_BACK, -0.035)
	_st_quad(st, GRASS_START, GRASS_HALF, GRASS_Z_FRONT, GRASS_Z_BACK, -0.035)
	ground_mesh = st.commit()
	var mi := MeshInstance3D.new()
	mi.name = "GrassGround"
	mi.mesh = ground_mesh
	mi.material_override = _make_grass_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _make_grass_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(GRASS_DIFF)
	m.albedo_color = Color(0.70, 0.85, 0.64)
	m.normal_enabled = true
	m.normal_texture = load(GRASS_NOR)
	m.normal_scale = 0.85
	var arm: Texture2D = load(GRASS_ARM)
	m.ao_enabled = true
	m.ao_texture = arm
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.roughness_texture = arm
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.roughness = 1.0
	m.metallic = 0.0
	m.metallic_specular = 0.25
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	# World-space triplanar mapping keeps the grass seamless across the
	# scrolling road chunks without any UV updates.
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(0.07, 0.07, 0.07)
	return m


static func _st_quad(st: SurfaceTool, x0: float, x1: float, z0: float, z1: float, y: float) -> void:
	## Ground-facing quad (normal +Y). Godot's front faces are clockwise.
	var n := Vector3.UP
	var a := Vector3(x0, y, z1)
	var b := Vector3(x1, y, z1)
	var c := Vector3(x1, y, z0)
	var d := Vector3(x0, y, z0)
	var ua := Vector2(x0, z1) * 0.05
	var ub := Vector2(x1, z1) * 0.05
	var uc := Vector2(x1, z0) * 0.05
	var ud := Vector2(x0, z0) * 0.05
	for item in [[a, ua], [c, uc], [b, ub], [a, ua], [d, ud], [c, uc]]:
		st.set_normal(n)
		st.set_uv(item[1])
		st.add_vertex(item[0])


# --------------------------------------------------------------------------- #
#  Forest: oak trees (MultiMesh, full + leaf LOD), bushes, grass and weeds
# --------------------------------------------------------------------------- #
func _build_forest() -> void:
	_oak_meta = _load_oak_meshes()
	_bush_material = _make_bush_material()
	_bush_meshes = [_make_bush_mesh(0), _make_bush_mesh(1)]
	for m in _bush_meshes:
		m.surface_set_material(0, _bush_material)
	_tuft_meshes = [_make_tuft_mesh(3), _make_tuft_mesh(3)]
	_card_materials = [_make_card_material(GRASS_TUFT_TEX), _make_card_material(WEED_TUFT_TEX)]


func _add_chunk_layers(chunk: Node3D) -> void:
	var full: Dictionary = _oak_meta["full"]
	oaks_full.append(_make_layer(chunk, "OaksFull", full["mesh"], TREE_MAX, _tree_aabb, true))

	var lod: Dictionary = _oak_meta["lod"]
	oaks_lod.append(_make_layer(chunk, "OaksLod", lod["mesh"], TREE_MAX, _tree_aabb, false))

	bushes_a.append(_make_layer(chunk, "BushesA", _bush_meshes[0], BUSH_MAX, _bush_aabb, false))
	bushes_b.append(_make_layer(chunk, "BushesB", _bush_meshes[1], BUSH_MAX, _bush_aabb, false))

	grass_tufts.append(_make_layer(chunk, "GrassTufts", _tuft_meshes[0], GRASS_MAX, _tuft_aabb, false))
	weed_tufts.append(_make_layer(chunk, "WeedTufts", _tuft_meshes[1], WEED_MAX, _tuft_aabb, false))
	grass_tufts[grass_tufts.size() - 1].material_override = _card_materials[0]
	weed_tufts[weed_tufts.size() - 1].material_override = _card_materials[1]


func _make_layer(chunk: Node3D, layer_name: String, mesh: Mesh, cap: int, aabb: AABB, shadows: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = cap
	mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.name = layer_name
	mmi.multimesh = mm
	mmi.custom_aabb = aabb
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk.add_child(mmi)
	return mmi


# --------------------------------------------------------------------------- #
#  Oak model (assets/cars/oak-trees.glb)
# --------------------------------------------------------------------------- #
func _load_oak_meshes() -> Dictionary:
	var packed: PackedScene = load(OAK_PATH)
	var bark: Array = []
	var leaf: Array = []
	var bark_mat: Material = null
	var leaf_mat: Material = null
	if packed != null:
		var inst: Node = packed.instantiate()
		for c in inst.get_children():
			if not (c is MeshInstance3D):
				continue
			var mi := c as MeshInstance3D
			if mi.mesh == null:
				continue
			var xf := mi.transform
			for s in mi.mesh.get_surface_count():
				var mat: Material = mi.mesh.surface_get_material(s)
				var arr := _xform_arrays(mi.mesh.surface_get_arrays(s), xf)
				if mat != null and mat.resource_name == "bark1":
					bark.append(arr)
					bark_mat = mat
				else:
					leaf.append(arr)
					leaf_mat = mat
		inst.free()
	if bark.is_empty() and leaf.is_empty():
		push_warning("Highway: oak tree model has no mesh")
		var empty := ArrayMesh.new()
		return {"full": {"mesh": empty}, "lod": {"mesh": empty}}
	# Put the trunk base at the origin, centred in X/Z.
	var bounds := _arrays_bounds(bark + leaf)
	var offset := Vector3(-bounds.get_center().x, -bounds.position.y, -bounds.get_center().z)
	var leaf_bounds := _arrays_bounds(leaf) if not leaf.is_empty() else bounds
	var crown_bottom := leaf_bounds.position.y + offset.y
	for a in bark:
		_shift_arrays(a, offset)
	for a in leaf:
		_shift_arrays(a, offset)
	if bark_mat is StandardMaterial3D:
		(bark_mat as StandardMaterial3D).vertex_color_use_as_albedo = true
	if leaf_mat is StandardMaterial3D:
		(leaf_mat as StandardMaterial3D).vertex_color_use_as_albedo = true

	var full := ArrayMesh.new()
	for a in bark:
		full.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		full.surface_set_material(full.get_surface_count() - 1, bark_mat)
	for a in leaf:
		full.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		full.surface_set_material(full.get_surface_count() - 1, leaf_mat)

	# Distance LOD: half of the leaf cards plus a simple trunk.
	var lod := ArrayMesh.new()
	for a in leaf:
		lod.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _thin_by_components(a, 8, 4))
		lod.surface_set_material(lod.get_surface_count() - 1, leaf_mat)
	lod.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _make_trunk_arrays(maxf(crown_bottom + 0.30, 0.5), 0.095, 0.05, 6))
	lod.surface_set_material(lod.get_surface_count() - 1, bark_mat)
	return {"full": {"mesh": full}, "lod": {"mesh": lod}}


static func _make_trunk_arrays(height: float, r0: float, r1: float, sides: int) -> Array:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for k in sides:
		var a := TAU * float(k) / float(sides)
		var d := Vector3(cos(a), 0.0, sin(a))
		verts.append(Vector3(d.x * r0, 0.0, d.z * r0))
		verts.append(Vector3(d.x * r1, height, d.z * r1))
		normals.append(d)
		normals.append(d)
		uvs.append(Vector2(float(k) / float(sides) * 2.0, 2.2))
		uvs.append(Vector2(float(k) / float(sides) * 2.0, 0.0))
	for k in sides:
		var a0 := k * 2
		var a1 := ((k + 1) % sides) * 2
		idx.append_array([a0, a1, a0 + 1, a1, a1 + 1, a0 + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	return arr


static func _xform_arrays(arr: Array, xf: Transform3D) -> Array:
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		verts[i] = xf * verts[i]
	arr[Mesh.ARRAY_VERTEX] = verts
	if arr[Mesh.ARRAY_NORMAL] != null:
		var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var nb := xf.basis
		for i in ns.size():
			ns[i] = (nb * ns[i]).normalized()
		arr[Mesh.ARRAY_NORMAL] = ns
	if arr[Mesh.ARRAY_TANGENT] != null:
		var ts: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT]
		var tb := xf.basis
		for i in range(0, ts.size(), 4):
			var t := Vector3(ts[i], ts[i + 1], ts[i + 2])
			t = (tb * t).normalized()
			ts[i] = t.x
			ts[i + 1] = t.y
			ts[i + 2] = t.z
		arr[Mesh.ARRAY_TANGENT] = ts
	return arr


static func _shift_arrays(arr: Array, offset: Vector3) -> void:
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		verts[i] += offset
	arr[Mesh.ARRAY_VERTEX] = verts


static func _arrays_bounds(arrs: Array) -> AABB:
	var out := AABB()
	var first := true
	for arr in arrs:
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for v in verts:
			if first:
				out = AABB(v, Vector3.ZERO)
				first = false
			else:
				out = out.expand(v)
	return out


static func _thin_by_components(arr: Array, keep_mod: int, keep_lt: int) -> Array:
	## Keeps only some of the disconnected leaf cards, which cuts the triangle
	## count of the distance LOD while keeping the same crown silhouette.
	var idx = arr[Mesh.ARRAY_INDEX]
	if idx == null or (idx as PackedInt32Array).size() == 0:
		return arr
	var indices: PackedInt32Array = idx
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var parent := PackedInt32Array()
	parent.resize(verts.size())
	for i in verts.size():
		parent[i] = i
	var tri_count := indices.size() / 3
	for t in tri_count:
		var a := indices[t * 3]
		while parent[a] != a:
			parent[a] = parent[parent[a]]
			a = parent[a]
		for j in [1, 2]:
			var b := indices[t * 3 + j]
			while parent[b] != b:
				parent[b] = parent[parent[b]]
				b = parent[b]
			if b != a:
				parent[b] = a
	var kept := PackedInt32Array()
	for t in tri_count:
		var r := indices[t * 3]
		while parent[r] != r:
			parent[r] = parent[parent[r]]
			r = parent[r]
		if (hash(r) & 0x7fffffff) % keep_mod < keep_lt:
			kept.append(indices[t * 3])
			kept.append(indices[t * 3 + 1])
			kept.append(indices[t * 3 + 2])
	arr[Mesh.ARRAY_INDEX] = kept
	return arr


# --------------------------------------------------------------------------- #
#  Procedural bushes and plant cards
# --------------------------------------------------------------------------- #
func _make_bush_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(FOLIAGE_TEX)
	m.albedo_color = Color(0.92, 1.0, 0.86)
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.95
	m.metallic = 0.0
	m.metallic_specular = 0.15
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


func _make_card_material(tex_path: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(tex_path)
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.42
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.95
	m.metallic = 0.0
	m.metallic_specular = 0.12
	m.backlight_enabled = true
	m.backlight = Color(0.18, 0.26, 0.09)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


func _make_bush_mesh(variant: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242 + variant * 977
	var blobs: Array = []
	if variant == 0:
		blobs = [
			[Vector3(0.0, 0.42, 0.0), Vector3(0.74, 0.52, 0.72)],
			[Vector3(0.46, 0.31, 0.2), Vector3(0.5, 0.4, 0.5)],
			[Vector3(-0.4, 0.34, -0.24), Vector3(0.52, 0.42, 0.5)],
			[Vector3(0.05, 0.62, -0.34), Vector3(0.45, 0.4, 0.45)],
		]
	else:
		blobs = [
			[Vector3(0.0, 0.55, 0.0), Vector3(0.55, 0.66, 0.55)],
			[Vector3(0.3, 0.36, 0.14), Vector3(0.48, 0.42, 0.48)],
			[Vector3(-0.32, 0.4, -0.12), Vector3(0.45, 0.46, 0.45)],
			[Vector3(0.0, 0.86, 0.08), Vector3(0.4, 0.42, 0.4)],
		]
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var idx := PackedInt32Array()
	for blob in blobs:
		var center: Vector3 = blob[0]
		var radii: Vector3 = blob[1]
		var segs := 7
		var rings := 4
		var base := verts.size()
		var seed_f := rng.randf_range(0.0, 10.0)
		for r in rings + 1:
			var v := float(r) / float(rings)
			var phi := PI * v
			for s_i in segs:
				var u := float(s_i) / float(segs)
				var th := TAU * u
				var dx := sin(phi) * cos(th)
				var dy := cos(phi)
				var dz := sin(phi) * sin(th)
				var k := 1.0 + 0.14 * (
					sin(dx * 5.3 + seed_f) * cos(dz * 4.7 + seed_f * 0.7)
					+ 0.5 * sin(dy * 6.1 + seed_f * 1.3))
				var p := center + Vector3(dx * radii.x * k, dy * radii.y * k, dz * radii.z * k)
				verts.append(p)
				normals.append(Vector3(dx / radii.x, dy / radii.y, dz / radii.z).normalized())
				uvs.append(Vector2(u * 2.0, v * 1.6))
				var shade := 0.78 + 0.22 * (1.0 - v)
				colors.append(Color(shade, shade, shade, 1.0))
		for r in rings:
			for s_i in segs:
				var s2 := (s_i + 1) % segs
				var a := base + r * segs + s_i
				var b := base + r * segs + s2
				var c := base + (r + 1) * segs + s2
				var d := base + (r + 1) * segs + s_i
				# Clockwise front faces (outward normals).
				idx.append_array([a, c, b, a, d, c])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_COLOR] = colors
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am


func _make_tuft_mesh(planes: int) -> ArrayMesh:
	## Crossed alpha cards (1 m wide, 1 m tall, base at the origin).
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var idx := PackedInt32Array()
	for k in planes:
		var ang := PI * float(k) / float(planes)
		var right := Vector3(cos(ang), 0.0, sin(ang))
		var base := verts.size()
		verts.append(-right * 0.5)
		verts.append(right * 0.5)
		verts.append(right * 0.5 + Vector3.UP)
		verts.append(-right * 0.5 + Vector3.UP)
		uvs.append(Vector2(0.0, 1.0))
		uvs.append(Vector2(1.0, 1.0))
		uvs.append(Vector2(1.0, 0.0))
		uvs.append(Vector2(0.0, 0.0))
		for i in 4:
			normals.append(Vector3.UP)
			colors.append(Color(1.0, 1.0, 1.0, 1.0))
		idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_COLOR] = colors
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am


# --------------------------------------------------------------------------- #
#  Chunk layout (fresh random scenery on every recycle)
# --------------------------------------------------------------------------- #
func _layout_chunk(i: int, z: float) -> void:
	_layout_counter += 1
	var seed_val := hash(Vector2i(_layout_counter, i * 31 + 7))
	chunk_seed[i] = seed_val
	var near := z > -LOD_DISTANCE
	_near_state[i] = near
	oaks_full[i].visible = near
	oaks_lod[i].visible = not near

	var data := layout_data(seed_val)
	var trees: Array = data["trees"]
	var tree_cols: Array = data["tree_cols"]
	_write_instances(oaks_full[i], trees, tree_cols, trees.size())
	_write_instances(oaks_lod[i], trees, tree_cols, trees.size())

	var bush_xf: Array = data["bushes"]
	var bush_cols: Array = data["bush_cols"]
	var bush_layers: Array = [bushes_a[i], bushes_b[i]]
	for v in 2:
		_write_instances(bush_layers[v], bush_xf[v], bush_cols[v], bush_xf[v].size())

	_write_instances(grass_tufts[i], data["grass"], data["grass_cols"], data["grass"].size())
	_write_instances(weed_tufts[i], data["weeds"], data["weed_cols"], data["weeds"].size())


static func layout_data(seed_val: int) -> Dictionary:
	## Pure layout for one 24 m chunk: oak trees, bushes, grass tufts and
	## wild flowers. Nothing is placed on the carriageway or the gravel.
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	# --- oak trees: near row along the verge, middle and far rows behind it ---
	var tree_xf: Array[Transform3D] = []
	var tree_col: Array[Color] = []
	for side in [-1.0, 1.0]:
		# Near the road: the crown never reaches over the lanes.
		for k in rng.randi_range(1, 2):
			var s := rng.randf_range(2.1, 3.4)
			var x: float = side * (TREE_MIN_X + s * TREE_CROWN_K + rng.randf_range(0.3, 6.0))
			_push_tree(rng, tree_xf, tree_col, x, rng.randf_range(-11.6, 11.6), s)
		# Middle row.
		for k in rng.randi_range(1, 2):
			var s2 := rng.randf_range(2.6, 4.0)
			var x2: float = side * rng.randf_range(26.0, 44.0)
			_push_tree(rng, tree_xf, tree_col, x2, rng.randf_range(-11.6, 11.6), s2)
		# Far row (bigger, mostly in fog).
		if rng.randf() < 0.85:
			var s3 := rng.randf_range(3.2, 5.0)
			var x3: float = side * rng.randf_range(46.0, 78.0)
			_push_tree(rng, tree_xf, tree_col, x3, rng.randf_range(-11.6, 11.6), s3)

	# --- bushes: two mesh variants, varied size and colour ---
	var bush_xf: Array = [[], []]
	var bush_col: Array = [[], []]
	var bush_toggle := rng.randi() % 2
	for side in [-1.0, 1.0]:
		for k in rng.randi_range(3, 5):
			var v := bush_toggle
			bush_toggle = 1 - bush_toggle
			var s := rng.randf_range(0.55, 1.25)
			var x: float = side * (PLANT_MIN_X + 0.3 + pow(rng.randf(), 1.4) * 8.5)
			_push_bush(rng, bush_xf[v], bush_col[v], x, rng.randf_range(-11.6, 11.6), s)
		for k in rng.randi_range(1, 2):
			var v2 := bush_toggle
			bush_toggle = 1 - bush_toggle
			var s2 := rng.randf_range(0.8, 1.5)
			var x2: float = side * rng.randf_range(21.0, 36.0)
			_push_bush(rng, bush_xf[v2], bush_col[v2], x2, rng.randf_range(-11.6, 11.6), s2)

	# --- grass tufts and wild flowers: never closer than the gravel edge ---
	var g_xf: Array[Transform3D] = []
	var g_col: Array[Color] = []
	var w_xf: Array[Transform3D] = []
	var w_col: Array[Color] = []
	for side in [-1.0, 1.0]:
		for k in rng.randi_range(34, 46):
			if g_xf.size() >= GRASS_MAX:
				break
			var sx := rng.randf_range(0.55, 1.0)
			var sy := rng.randf_range(0.34, 0.64)
			var x: float = side * (PLANT_MIN_X + pow(rng.randf(), 1.8) * 20.0)
			var z_local := rng.randf_range(-11.6, 11.6)
			var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sx, sy, sx))
			g_xf.append(Transform3D(basis, Vector3(x, 0.0, z_local)))
			g_col.append(_plant_tint(rng, false))
		for k in rng.randi_range(6, 10):
			if w_xf.size() >= WEED_MAX:
				break
			var sx2 := rng.randf_range(0.45, 0.85)
			var sy2 := rng.randf_range(0.4, 0.78)
			var x2: float = side * (PLANT_MIN_X + 0.15 + pow(rng.randf(), 1.5) * 11.0)
			var basis2 := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sx2, sy2, sx2))
			w_xf.append(Transform3D(basis2, Vector3(x2, 0.0, rng.randf_range(-11.6, 11.6))))
			w_col.append(_plant_tint(rng, true))
	return {
		"trees": tree_xf, "tree_cols": tree_col,
		"bushes": bush_xf, "bush_cols": bush_col,
		"grass": g_xf, "grass_cols": g_col,
		"weeds": w_xf, "weed_cols": w_col,
	}


static func _push_tree(rng: RandomNumberGenerator, xfs: Array, cols: Array, x: float, z: float, s: float) -> void:
	if xfs.size() >= TREE_MAX:
		return
	var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s, s))
	xfs.append(Transform3D(basis, Vector3(x, 0.0, z)))
	cols.append(Color(rng.randf_range(0.86, 1.0), rng.randf_range(0.9, 1.04), rng.randf_range(0.82, 0.98), 1.0))


static func _push_bush(rng: RandomNumberGenerator, xfs: Array, cols: Array, x: float, z: float, s: float) -> void:
	if xfs.size() >= BUSH_MAX:
		return
	var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(
		Vector3(s * rng.randf_range(0.85, 1.15), s, s * rng.randf_range(0.85, 1.15)))
	xfs.append(Transform3D(basis, Vector3(x, 0.0, z)))
	cols.append(_plant_tint(rng, false))


static func _plant_tint(rng: RandomNumberGenerator, flowery: bool) -> Color:
	if flowery:
		return Color(rng.randf_range(0.82, 1.05), rng.randf_range(0.86, 1.06), rng.randf_range(0.7, 0.95), 1.0)
	return Color(rng.randf_range(0.72, 1.02), rng.randf_range(0.82, 1.06), rng.randf_range(0.6, 0.92), 1.0)


func _write_instances(mmi: MultiMeshInstance3D, xfs: Array, cols: Array, count: int) -> void:
	var mm := mmi.multimesh
	for k in count:
		mm.set_instance_transform(k, xfs[k])
		mm.set_instance_color(k, cols[k])
	mm.visible_instance_count = count


# --------------------------------------------------------------------------- #
#  FX helpers (used by player dust and particle bursts)
# --------------------------------------------------------------------------- #
static func make_particle_material(texture: Texture2D, additive: bool = false, billboard: bool = true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = texture
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	if billboard:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m
