extends Node


# ============================================================
# EFECTO DE CONSTRUCCION
# ============================================================
# Revela el edificio de abajo hacia arriba durante `duration` segundos
# (la duracion del sonido de construccion). Al terminar devuelve los
# materiales originales y se elimina.

const REVEAL_SHADER: Shader = preload("res://Scripts/building_reveal.gdshader")


var _surfaces: Array[Dictionary] = []
var _bottom_y: float = 0.0
var _top_y: float = 0.0
var _duration: float = 1.0
var _elapsed: float = 0.0
var _running: bool = false


func start(bottom_y: float, height: float, duration: float) -> void:
	_bottom_y = bottom_y - 0.02
	_top_y = bottom_y + maxf(height, 0.1) + 0.02
	_duration = maxf(duration, 0.15)

	_collect_surfaces(get_parent())
	_apply_cut(_bottom_y)

	_running = true
	set_process(true)


func _collect_surfaces(root: Node) -> void:
	var pending: Array[Node] = [root]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		if node == self:
			continue
		if node is MeshInstance3D and node.mesh != null:
			_wrap_mesh(node)
		pending.append_array(node.get_children())


func _wrap_mesh(mesh_instance: MeshInstance3D) -> void:
	var mesh: Mesh = mesh_instance.mesh
	var surface_count: int = mesh.get_surface_count()

	for index in surface_count:
		var previous: Material = mesh_instance.get_surface_override_material(index)
		var base: Material = previous if previous != null else mesh.surface_get_material(index)
		var reveal: ShaderMaterial = _build_material(base)

		mesh_instance.set_surface_override_material(index, reveal)
		_surfaces.append({
			"mesh": mesh_instance,
			"index": index,
			"previous": previous,
			"reveal": reveal,
		})


func _build_material(base: Material) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = REVEAL_SHADER

	if base is StandardMaterial3D:
		var standard: StandardMaterial3D = base
		material.set_shader_parameter("albedo_tex", standard.albedo_texture)
		material.set_shader_parameter("albedo_col", standard.albedo_color)
		material.set_shader_parameter("use_texture", standard.albedo_texture != null)
		material.set_shader_parameter("roughness_value", standard.roughness)
		material.set_shader_parameter("metallic_value", standard.metallic)
	else:
		material.set_shader_parameter("use_texture", false)
		material.set_shader_parameter("albedo_col", Color(0.85, 0.85, 0.85, 1.0))

	return material


func _apply_cut(value: float) -> void:
	for entry in _surfaces:
		var material: ShaderMaterial = entry["reveal"]
		material.set_shader_parameter("cut_world_y", value)


func _process(delta: float) -> void:
	if not _running:
		return

	_elapsed += delta
	var progress: float = clampf(_elapsed / _duration, 0.0, 1.0)

	_apply_cut(lerpf(_bottom_y, _top_y, progress))

	if progress >= 1.0:
		_finish()


func _finish() -> void:
	_running = false
	set_process(false)

	for entry in _surfaces:
		var mesh_instance: MeshInstance3D = entry["mesh"]
		if is_instance_valid(mesh_instance):
			mesh_instance.set_surface_override_material(int(entry["index"]), entry["previous"])

	_surfaces.clear()
	queue_free()
