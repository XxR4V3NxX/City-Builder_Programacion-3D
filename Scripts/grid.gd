extends Node3D

@export var cell_size: float = 2.0
@export var grid_size: int = 50
@export var line_height: float = 0.02


func _ready():
	create_grid()


func create_grid():
	var mesh := ImmediateMesh.new()

	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.3, 0.3, 0.3, 0.5)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	mesh.surface_begin(Mesh.PRIMITIVE_LINES, material)

	var half := grid_size * cell_size / 2.0

	for i in range(grid_size + 1):
		var position := -half + i * cell_size

		# Línea vertical
		mesh.surface_add_vertex(
			Vector3(position, line_height, -half)
		)

		mesh.surface_add_vertex(
			Vector3(position, line_height, half)
		)

		# Línea horizontal
		mesh.surface_add_vertex(
			Vector3(-half, line_height, position)
		)

		mesh.surface_add_vertex(
			Vector3(half, line_height, position)
		)

	mesh.surface_end()

	var grid_mesh := MeshInstance3D.new()
	grid_mesh.mesh = mesh

	add_child(grid_mesh)
