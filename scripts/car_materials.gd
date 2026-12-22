class_name CarMaterials
extends RefCounted
## Central material library. Every generated glTF model uses named materials
## ("paint", "glass", "light_red", ...) and this class maps those names to
## tuned StandardMaterial3D resources.  Body colour stays configurable: call
## build(color) with any colour and apply() the result to a car scene.

var paint: StandardMaterial3D
var glass: StandardMaterial3D
var headlight: StandardMaterial3D
var taillight: StandardMaterial3D
var indicator: StandardMaterial3D
var materials: Dictionary = {}


func _init(body_color: Color = Color(0.93, 0.93, 0.93), paint_metallic: float = 0.55, lit: bool = false) -> void:
	paint = StandardMaterial3D.new()
	paint.resource_name = "paint"
	paint.albedo_color = body_color
	paint.metallic = paint_metallic
	paint.roughness = 0.26
	paint.clearcoat_enabled = true
	paint.clearcoat = 0.55
	paint.clearcoat_roughness = 0.12
	materials["paint"] = paint

	glass = StandardMaterial3D.new()
	glass.resource_name = "glass"
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.07, 0.10, 0.125, 0.38)
	glass.metallic = 0.35
	glass.roughness = 0.04
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	materials["glass"] = glass

	materials["plastic_dark"] = _make("plastic_dark", Color(0.05, 0.052, 0.056), 0.05, 0.62)
	materials["bumper"] = _make("bumper", Color(0.145, 0.155, 0.165), 0.0, 0.56)
	materials["rubber"] = _make("rubber", Color(0.03, 0.03, 0.033), 0.0, 0.94)
	materials["rim"] = _make("rim", Color(0.80, 0.81, 0.83), 0.92, 0.24)
	materials["rim_dark"] = _make("rim_dark", Color(0.17, 0.17, 0.18), 0.75, 0.48)
	materials["chrome"] = _make("chrome", Color(0.91, 0.92, 0.95), 1.0, 0.10)
	materials["interior"] = _make("interior", Color(0.24, 0.24, 0.26), 0.0, 0.9)
	materials["underbody"] = _make("underbody", Color(0.03, 0.03, 0.032), 0.1, 0.9)
	materials["plate"] = _make("plate", Color(0.90, 0.91, 0.88), 0.0, 0.45)

	taillight = _make("light_red", Color(0.55, 0.02, 0.02), 0.0, 0.18)
	taillight.emission_enabled = true
	taillight.emission = Color(0.75, 0.04, 0.02)
	taillight.emission_energy_multiplier = 0.9
	materials["light_red"] = taillight

	indicator = _make("light_amber", Color(0.60, 0.26, 0.03), 0.0, 0.2)
	indicator.emission_enabled = true
	indicator.emission = Color(0.9, 0.38, 0.04)
	indicator.emission_energy_multiplier = 0.35
	materials["light_amber"] = indicator

	headlight = _make("light_white", Color(0.84, 0.84, 0.80), 0.15, 0.12)
	headlight.emission_enabled = true
	headlight.emission = Color(1.0, 0.93, 0.78)
	headlight.emission_energy_multiplier = 0.12 if not lit else 2.6
	materials["light_white"] = headlight

	var bark := _make("bark", Color(0.20, 0.155, 0.105), 0.0, 0.95)
	materials["bark"] = bark

	var leaves := _make("leaves", Color(0.80, 0.88, 0.76), 0.0, 0.9)
	leaves.albedo_texture = load("res://assets/textures/foliage.jpg")
	leaves.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	materials["leaves"] = leaves

	var card := _make("leaves_card", Color(0.80, 0.88, 0.76), 0.0, 0.88)
	card.albedo_texture = load("res://assets/textures/foliage_card.png")
	card.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	card.alpha_scissor_threshold = 0.45
	card.cull_mode = BaseMaterial3D.CULL_DISABLED
	materials["leaves_card"] = card


func _make(name: String, color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = name
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m


func set_lights(on: bool) -> void:
	headlight.emission_energy_multiplier = 2.8 if on else 0.12
	taillight.emission_energy_multiplier = 1.15 if on else 0.45


func set_indicator(on: bool) -> void:
	indicator.emission_energy_multiplier = 3.2 if on else 0.35


func apply(root: Node) -> void:
	apply_materials(root, materials)


static func apply_materials(root: Node, mats: Dictionary) -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		if mi.mesh != null:
			for i in mi.mesh.get_surface_count():
				var src: Material = mi.mesh.surface_get_material(i)
				if src != null and mats.has(src.resource_name):
					mi.set_surface_override_material(i, mats[src.resource_name])
	for child in root.get_children():
		apply_materials(child, mats)
