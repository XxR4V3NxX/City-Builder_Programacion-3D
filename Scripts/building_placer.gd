extends Node3D


# ============================================================
# SIGNALS
# ============================================================

signal selection_changed(has_selection: bool)


# ============================================================
# CONFIGURACIÓN
# ============================================================

@export var cell_size: float = 2.0


# ============================================================
# REFERENCIAS
# ============================================================

@onready var camera: Camera3D = $"../CameraRig/Camera3D"
@onready var buildings_container: Node3D = $"../Ground/Buildings"


# ============================================================
# VARIABLES
# ============================================================

# Escena del edificio actualmente seleccionado
var selected_building: PackedScene = null

# Costo del edificio actualmente seleccionado
var selected_cost: int = 0

# Metadatos del edificio actualmente seleccionado
# type: "house" | "store" | "road"  /  level: nivel de la vivienda
var selected_type: String = ""
var selected_level: int = 0

# Instancia del edificio fantasma
var preview: Node3D = null

# Rotación actual del edificio
var rotation_y: float = 0.0

# Celdas que ya están ocupadas
var buildings: Dictionary = {}


# ============================================================
# INICIO
# ============================================================

func _ready() -> void:

	# Cancelar la construccion si el edificio seleccionado deja
	# de ser costeable
	Economy.money_changed.connect(_on_money_changed)


# ============================================================
# PROCESO PRINCIPAL
# ============================================================

func _process(_delta: float) -> void:

	if selected_building == null:
		return

	if preview == null:
		return

	# Obtener posición del mouse en el mundo
	var mouse_position: Vector3 = get_mouse_world_position()

	# Ajustar la posición al grid
	var grid_position: Vector3 = snap_to_grid(mouse_position)

	# Mover el preview
	preview.global_position = grid_position

	# Aplicar rotación
	preview.rotation.y = deg_to_rad(rotation_y)


# ============================================================
# OBTENER POSICIÓN DEL MOUSE EN EL MUNDO
# ============================================================

func get_mouse_world_position() -> Vector3:

	var mouse_position: Vector2 = get_viewport().get_mouse_position()

	var ray_origin: Vector3 = camera.project_ray_origin(mouse_position)
	var ray_direction: Vector3 = camera.project_ray_normal(mouse_position)

	# Plano horizontal situado en Y = 0
	var plane := Plane(Vector3.UP, 0.0)

	var hit = plane.intersects_ray(
		ray_origin,
		ray_direction
	)

	if hit != null:
		return hit

	return Vector3.ZERO


# ============================================================
# AJUSTAR POSICIÓN AL GRID
# ============================================================

func snap_to_grid(position: Vector3) -> Vector3:

	var x: float = round(position.x / cell_size) * cell_size
	var z: float = round(position.z / cell_size) * cell_size

	return Vector3(x, 0.0, z)


# ============================================================
# SELECCIONAR EDIFICIO
# ============================================================

func select_building(scene: PackedScene, cost: int = 0, type: String = "", level: int = 0) -> void:

	# Guardar edificio seleccionado, su costo y sus metadatos
	selected_building = scene
	selected_cost = cost
	selected_type = type
	selected_level = level

	# Reiniciar rotación
	rotation_y = 0.0

	# Eliminar preview anterior
	if preview != null:
		preview.queue_free()
		preview = null

	# Crear preview
	preview = selected_building.instantiate()

	add_child(preview)

	# Desactivar procesamiento del preview
	preview.process_mode = Node.PROCESS_MODE_DISABLED

	# Avisar a la UI
	selection_changed.emit(true)


# ============================================================
# INPUT
# ============================================================

func _unhandled_input(event: InputEvent) -> void:

	# --------------------------------------------------------
	# BOTONES DEL MOUSE
	# --------------------------------------------------------

	if event is InputEventMouseButton:

		# Clic izquierdo = construir
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				place_building()

		# Clic derecho = cancelar
		if event.button_index == MOUSE_BUTTON_RIGHT:
			if event.pressed:
				cancel_building()


	# --------------------------------------------------------
	# TECLADO
	# --------------------------------------------------------

	if event is InputEventKey:

		if event.pressed and not event.echo:

			# Q = rotar izquierda
			if event.keycode == KEY_Q:
				rotation_y -= 90.0

			# E = rotar derecha
			if event.keycode == KEY_E:
				rotation_y += 90.0

			# ESC = cancelar
			if event.keycode == KEY_ESCAPE:
				cancel_building()


# ============================================================
# CONSTRUIR EDIFICIO
# ============================================================

func place_building() -> void:

	# No hacer nada si no hay edificio seleccionado
	if selected_building == null:
		return

	# Copiar referencias locales: Economy.spend() emite money_changed de
	# forma síncrona, y _on_money_changed() puede llamar a cancel_building(),
	# que pone selected_building en null a mitad de esta función.
	var scene: PackedScene = selected_building
	var cost: int = selected_cost
	var type: String = selected_type
	var level: int = selected_level

	# No construir si el presupuesto no alcanza
	if not Economy.can_afford(cost):
		return

	# Obtener posición del mouse
	var mouse_position: Vector3 = get_mouse_world_position()

	# Ajustar al grid
	var grid_position: Vector3 = snap_to_grid(mouse_position)

	# Determinar qué celda ocupa
	var cell := Vector2i(
		roundi(grid_position.x / cell_size),
		roundi(grid_position.z / cell_size)
	)

	# Comprobar si la celda ya está ocupada
	if buildings.has(cell):
		return

	# Cobrar el edificio antes de construirlo
	Economy.spend(cost)

	# Crear edificio real
	var building: Node3D = scene.instantiate()

	# Añadirlo al contenedor de edificios primero
	buildings_container.add_child(building)

	# Colocar edificio (después de entrar al árbol)
	building.global_position = grid_position

	# Aplicar rotación
	building.rotation.y = deg_to_rad(rotation_y)

	# Registrar celda como ocupada, con su tipo y nivel
	buildings[cell] = {
		"node": building,
		"type": type,
		"level": level,
	}


# ============================================================
# CANCELAR CONSTRUCCIÓN
# ============================================================

func cancel_building() -> void:

	# Deseleccionar edificio
	selected_building = null

	# Reiniciar el costo seleccionado
	selected_cost = 0

	# Reiniciar los metadatos seleccionados
	selected_type = ""
	selected_level = 0

	# Eliminar preview
	if preview != null:
		preview.queue_free()
		preview = null

	# Reiniciar rotación
	rotation_y = 0.0

	# Avisar a la UI
	selection_changed.emit(false)


# ============================================================
# CAMBIO DE PRESUPUESTO
# ============================================================

func _on_money_changed(_value: int) -> void:

	# Si el edificio seleccionado dejo de ser costeable,
	# cancelar la construccion en curso
	if selected_building == null:
		return

	if not Economy.can_afford(selected_cost):
		cancel_building()
