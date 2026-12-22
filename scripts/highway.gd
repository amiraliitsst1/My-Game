class_name Highway
extends Node3D
## Endless highway built from six recycled 60 m chunks: asphalt, grass,
## lane markings, guard rails, utility poles with lamps and tree clusters.
## The player stays near z = 0; chunks scroll toward +Z and wrap around.

const CHUNK := GameConfig.CHUNK_LENGTH
const COUNT := GameConfig.CHUNK_COUNT
const PAVED_HALF := GameConfig.ROAD_PAVED_HALF
const GRASS_HALF := 420.0
const TREES := ["res://assets/models/trees_a.gltf", "res://assets/models/trees_b.gltf", "res://assets/models/trees_c.gltf"]

var _chunks: Array[Node3D] = []


func build(tree_materials: Dictionary) -> void:
	var asphalt_mat := _make_asphalt_material()
	var grass_mat := _make_grass_material()
	var paint_mat := _make_paint_material()
	var rail_mat := _make_rail_material()
	var wood_mat := _make_wood_material()
	var pole_metal_mat := _make_pole_metal_material()
	var lens_mat := _make_lens_material()

	var asphalt_mesh := _make_asphalt_mesh()
	var grass_mesh := _make_grass_mesh()
	var paint_mesh := _make_markings_mesh()
	var rail_mesh := _make_rails_mesh()
	var poles_wood := _make_poles_mesh("wood")
	var poles_metal := _make_poles_mesh("metal")
	var poles_lens := _make_poles_mesh("lens")

	var tree_scenes: Array[PackedScene] = []
	for path in TREES:
		tree_scenes.append(load(path))

	for i in COUNT:
		var chunk := Node3D.new()
		chunk.name = "Chunk%d" % i
		chunk.position = Vector3(0, 0, -CHUNK * (COUNT - 1 - i))
		add_child(chunk)
		_add_mesh(chunk, asphalt_mesh, asphalt_mat, "Asphalt", false)
		_add_mesh(chunk, grass_mesh, grass_mat, "Grass", false)
		_add_mesh(chunk, paint_mesh, paint_mat, "Markings", false)
		_add_mesh(chunk, rail_mesh, rail_mat, "Guardrail", true)
		_add_mesh(chunk, poles_wood, wood_mat, "PolesWood", true)
		_add_mesh(chunk, poles_metal, pole_metal_mat, "PolesMetal", true)
		_add_mesh(chunk, poles_lens, lens_mat, "PolesLens", false)
		var trees: Node3D = tree_scenes[i % tree_scenes.size()].instantiate()
		trees.name = "Trees"
		chunk.add_child(trees)
		CarMaterials.apply_materials(trees, tree_materials)
		_chunks.append(chunk)


func scroll(distance: float) -> void:
	for chunk in _chunks:
		chunk.position.z += distance
		if chunk.position.z >= CHUNK:
			chunk.position.z -= CHUNK * COUNT


func _add_mesh(parent: Node3D, mesh: Mesh, mat: Material, node_name: String, shadows: bool) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


# --------------------------------------------------------------------------- #
#  Materials
# --------------------------------------------------------------------------- #
func _pbr(diff_path: String, nor_path: String, arm_path: String, tint: Color, normal_scale: float, uv_scale: Vector3) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(diff_path)
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = load(nor_path)
	m.normal_scale = normal_scale
	var arm: Texture2D = load(arm_path)
	m.ao_enabled = true
	m.ao_texture = arm
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.roughness_texture = arm
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.metallic = 0.0
	m.metallic_specular = 0.35
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.uv1_scale = uv_scale
	return m


func _make_asphalt_material() -> StandardMaterial3D:
	var m := _pbr("res://assets/textures/asphalt_diff.jpg", "res://assets/textures/asphalt_nor.jpg",
		"res://assets/textures/asphalt_arm.jpg", Color(0.78, 0.80, 0.82), 0.9, Vector3.ONE)
	return m


func _make_grass_material() -> StandardMaterial3D:
	var m := _pbr("res://assets/textures/grass_diff.jpg", "res://assets/textures/grass_nor.jpg",
		"res://assets/textures/grass_arm.jpg", Color(0.68, 0.82, 0.64), 0.8, Vector3.ONE)
	m.roughness = 1.0
	return m


func _make_paint_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.90, 0.90, 0.87)
	m.roughness = 0.62
	m.metallic_specular = 0.3
	return m


func _make_rail_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.66, 0.68, 0.70)
	m.metallic = 0.78
	m.roughness = 0.36
	return m


func _make_wood_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.27, 0.19, 0.125)
	m.roughness = 0.9
	return m


func _make_pole_metal_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.23, 0.25, 0.27)
	m.metallic = 0.65
	m.roughness = 0.42
	return m


func _make_lens_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.9, 0.88, 0.78)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.86, 0.6)
	m.emission_energy_multiplier = 0.5
	m.roughness = 0.3
	return m


# --------------------------------------------------------------------------- #
#  Geometry helpers
# --------------------------------------------------------------------------- #
func _st_quad(st: SurfaceTool, x0: float, x1: float, z0: float, z1: float, y: float, uv_scale: float) -> void:
	## Ground-facing quad (normal +Y), UVs in metres divided by uv_scale.
	var a := Vector3(x0, y, z1)
	var b := Vector3(x1, y, z1)
	var c := Vector3(x1, y, z0)
	var d := Vector3(x0, y, z0)
	var n := Vector3.UP
	# Godot renders clockwise-wound triangles as front faces.
	st.set_normal(n)
	st.set_uv(Vector2(x0 / uv_scale, z1 / uv_scale))
	st.add_vertex(a)
	st.set_normal(n)
	st.set_uv(Vector2(x1 / uv_scale, z0 / uv_scale))
	st.add_vertex(c)
	st.set_normal(n)
	st.set_uv(Vector2(x1 / uv_scale, z1 / uv_scale))
	st.add_vertex(b)
	st.set_normal(n)
	st.set_uv(Vector2(x0 / uv_scale, z1 / uv_scale))
	st.add_vertex(a)
	st.set_normal(n)
	st.set_uv(Vector2(x0 / uv_scale, z0 / uv_scale))
	st.add_vertex(d)
	st.set_normal(n)
	st.set_uv(Vector2(x1 / uv_scale, z0 / uv_scale))
	st.add_vertex(c)


func _make_asphalt_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_st_quad(st, -PAVED_HALF, PAVED_HALF, 0.0, CHUNK, 0.0, 12.0)
	return st.commit()


func _make_grass_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_st_quad(st, -GRASS_HALF, -PAVED_HALF, 0.0, CHUNK, -0.035, 15.0)
	_st_quad(st, PAVED_HALF, GRASS_HALF, 0.0, CHUNK, -0.035, 15.0)
	# thin soil strip between asphalt edge and grass hides any seam
	_st_quad(st, -PAVED_HALF - 0.02, -PAVED_HALF + 0.6, 0.0, CHUNK, -0.02, 15.0)
	_st_quad(st, PAVED_HALF - 0.6, PAVED_HALF + 0.02, 0.0, CHUNK, -0.02, 15.0)
	return st.commit()


func _make_markings_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := 0.014
	# solid edge lines
	for side in [-1.0, 1.0]:
		_st_quad(st, side * 10.80 - 0.11, side * 10.80 + 0.11, 0.0, CHUNK, y, 1.0)
	# double solid centre line
	for cx in [-0.19, 0.19]:
		_st_quad(st, cx - 0.075, cx + 0.075, 0.0, CHUNK, y, 1.0)
	# dashed lane dividers: 4 m dash + 8 m gap
	for lx in [-7.2, -3.6, 3.6, 7.2]:
		for k in 5:
			var z0 := k * 12.0 + 1.0
			_st_quad(st, lx - 0.085, lx + 0.085, z0, z0 + 4.2, y, 1.0)
	return st.commit()


func _st_box(st: SurfaceTool, center: Vector3, size: Vector3) -> void:
	var h := size * 0.5
	var c := center
	# -X / +X
	_st_quad_vertical(st, Vector3(c.x - h.x, c.y - h.y, c.z + h.z), Vector3(c.x - h.x, c.y + h.y, c.z + h.z), Vector3(c.x - h.x, c.y + h.y, c.z - h.z), Vector3(c.x - h.x, c.y - h.y, c.z - h.z), Vector3.LEFT)
	_st_quad_vertical(st, Vector3(c.x + h.x, c.y - h.y, c.z - h.z), Vector3(c.x + h.x, c.y + h.y, c.z - h.z), Vector3(c.x + h.x, c.y + h.y, c.z + h.z), Vector3(c.x + h.x, c.y - h.y, c.z + h.z), Vector3.RIGHT)
	# -Y / +Y
	_st_flat_quad(st, c + Vector3(-h.x, h.y, -h.z), c + Vector3(h.x, h.y, -h.z), c + Vector3(h.x, h.y, h.z), c + Vector3(-h.x, h.y, h.z), Vector3.UP)
	_st_flat_quad(st, c + Vector3(-h.x, -h.y, h.z), c + Vector3(h.x, -h.y, h.z), c + Vector3(h.x, -h.y, -h.z), c + Vector3(-h.x, -h.y, -h.z), Vector3.DOWN)
	# -Z / +Z
	_st_flat_quad(st, c + Vector3(h.x, -h.y, -h.z), c + Vector3(h.x, h.y, -h.z), c + Vector3(-h.x, h.y, -h.z), c + Vector3(-h.x, -h.y, -h.z), Vector3.FORWARD)
	_st_flat_quad(st, c + Vector3(-h.x, -h.y, h.z), c + Vector3(-h.x, h.y, h.z), c + Vector3(h.x, h.y, h.z), c + Vector3(h.x, -h.y, h.z), Vector3.BACK)


func _st_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, uva: Vector2, uvb: Vector2, uvc: Vector2) -> void:
	## Adds a triangle and flips its winding if needed so it faces along n.
	## Godot's front faces are clockwise, so the right-handed cross product of a
	## front-facing triangle points opposite to its outward normal.
	if (b - a).cross(c - a).dot(n) > 0.0:
		var tmp := b
		b = c
		c = tmp
		var tmpuv := uvb
		uvb = uvc
		uvc = tmpuv
	st.set_normal(n)
	st.set_uv(uva)
	st.add_vertex(a)
	st.set_normal(n)
	st.set_uv(uvb)
	st.add_vertex(b)
	st.set_normal(n)
	st.set_uv(uvc)
	st.add_vertex(c)


func _st_flat_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	_st_tri(st, a, b, c, n, Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z))
	_st_tri(st, a, c, d, n, Vector2(a.x, a.z), Vector2(c.x, c.z), Vector2(d.x, d.z))


func _st_quad_vertical(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	_st_tri(st, a, b, c, n, Vector2(a.z, a.y), Vector2(b.z, b.y), Vector2(c.z, c.y))
	_st_tri(st, a, c, d, n, Vector2(a.z, a.y), Vector2(c.z, c.y), Vector2(d.z, d.y))


func _st_cylinder(st: SurfaceTool, p0: Vector3, p1: Vector3, r0: float, r1: float, sides: int = 8) -> void:
	var axis := (p1 - p0).normalized()
	var ref := Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
	var u := axis.cross(ref).normalized()
	var v := axis.cross(u).normalized()
	for k in sides:
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		var d0 := u * cos(a0) + v * sin(a0)
		var d1 := u * cos(a1) + v * sin(a1)
		var q00 := p0 + d0 * r0
		var q01 := p0 + d1 * r0
		var q10 := p1 + d0 * r1
		var q11 := p1 + d1 * r1
		var n0 := d0
		var n1 := d1
		var uv0 := Vector2(float(k) / sides, 0.0)
		var uv1 := Vector2(float(k + 1) / sides, 0.0)
		_st_tri(st, q00, q11, q10, n0, uv0, uv1, uv0)
		_st_tri(st, q00, q01, q11, n0, uv0, uv1, uv1)


func _make_rails_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		var x: float = side * GameConfig.GUARDRAIL_X
		_st_box(st, Vector3(x, 0.58, CHUNK * 0.5), Vector3(0.07, 0.15, CHUNK))
		_st_box(st, Vector3(x - side * 0.03, 0.615, CHUNK * 0.5), Vector3(0.035, 0.05, CHUNK))
		_st_box(st, Vector3(x, 0.745, CHUNK * 0.5), Vector3(0.07, 0.11, CHUNK))
		_st_box(st, Vector3(x, 0.812, CHUNK * 0.5), Vector3(0.15, 0.035, CHUNK))
		var z := 2.0
		while z < CHUNK:
			_st_box(st, Vector3(x + side * 0.08, 0.42, z), Vector3(0.10, 0.84, 0.10))
			_st_box(st, Vector3(x + side * 0.045, 0.77, z), Vector3(0.05, 0.09, 0.16))
			z += 4.0
	return st.commit()


func _make_poles_mesh(kind: String) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		var px: float = side * 13.9
		for pz in [15.0, 45.0]:
			if kind == "wood":
				_st_cylinder(st, Vector3(px, 0.0, pz), Vector3(px - side * 0.12, 8.9, pz), 0.15, 0.10, 9)
				# two cross-arms with insulators
				_st_box(st, Vector3(px - side * 0.08, 7.45, pz), Vector3(1.9, 0.11, 0.12))
				_st_box(st, Vector3(px - side * 0.10, 8.05, pz), Vector3(1.5, 0.10, 0.11))
				for ox in [-0.82, -0.45, 0.45, 0.82]:
					_st_cylinder(st, Vector3(px - side * 0.08 + ox, 7.50, pz), Vector3(px - side * 0.08 + ox, 7.68, pz), 0.045, 0.03, 6)
				for ox in [-0.62, 0.0, 0.62]:
					_st_cylinder(st, Vector3(px - side * 0.10 + ox, 8.10, pz), Vector3(px - side * 0.10 + ox, 8.27, pz), 0.045, 0.03, 6)
			elif kind == "metal":
				# curved lamp arm reaching over the carriageway
				_st_box(st, Vector3(px - side * 0.55, 6.72, pz), Vector3(1.18, 0.07, 0.07))
				_st_box(st, Vector3(px - side * 2.15, 6.95, pz), Vector3(2.2, 0.07, 0.07))
				_st_box(st, Vector3(px - side * 3.20, 6.90, pz), Vector3(0.62, 0.13, 0.30))
				_st_box(st, Vector3(px - side * 0.02, 6.45, pz), Vector3(0.20, 0.10, 0.20))
			else:
				_st_box(st, Vector3(px - side * 3.20, 6.82, pz), Vector3(0.48, 0.035, 0.21))
	return st.commit()


# --------------------------------------------------------------------------- #
#  FX helpers (used by main for bursts)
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
