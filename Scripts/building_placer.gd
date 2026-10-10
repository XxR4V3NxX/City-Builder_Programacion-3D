extends Node3D


# ============================================================
# SIGNALS
# ============================================================

# Catalogo compartido de edificios y carreteras
const BuildingCatalog = preload("res://Scripts/building_catalog.gd")


signal selection_changed(has_selection: bool)
signal buildings_changed()
signal alert_requested(message: String)
signal sale_confirmation_requested(item: Node3D, refund: int, item_name: String)
signal mode_changed(mode: int)


# ============================================================
# MODOS DE INTERACCION
# ============================================================

enum Mode { BUILD, SELL, MOVE }


# ============================================================
# CONFIGURACION
# ============================================================

@export var cell_size: float = 2.0

# Altura del indicador de celda sobre el suelo
const INDICATOR_HEIGHT: float = 0.06


# ============================================================
# REFERENCIAS
# ============================================================

@onready var camera: Camera3D = $"../CameraRig/Camera3D"
@onready var buildings_container: Node3D = $"../Ground/Buildings"


# ============================================================
# ESTADO
# ============================================================

var mode: int = Mode.BUILD

# Construccion
var selected_def: Dictionary = {}
var selected_scene: PackedScene = null
var selected_cost: int = 0
var selected_def: Dictionary = {}
var selected_scene: PackedScene = null
var selected_cost: int = 0

# Metadatos del edificio actualmente seleccionado
# type: "house" | "store" | "road"  /  level: nivel de la vivienda
var selected_type: String = ""
var selected_level: int = 0

# Instancia del edificio fantasma
var preview: Node3D = null
var rotation_y: float = 0.0

# Celdas ocupadas: Vector2i -> Node3D
var buildings: Dictionary = {}

# Indicador de celda valida / invalida
var _indicator: MeshInstance3D = null
var _indicator_mat: StandardMaterial3D = null

# Venta (elemento pendiente de confirmar)
var _pending_sale: Node3D = null

# Movimiento de un elemento existente
var moving_item: Node3D = null
var _moving_cell: Vector2i = Vector2i.ZERO
var _moving_pos: Vector3 = Vector3.ZERO
var _moving_rot: float = 0.0


# ============================================================
# INICIO
# ============================================================

func _ready() -> void:
	add_to_group("building_placer")
	Economy.money_changed.connect(_on_money_changed)
	_create_indicator()


func _process(_delta: float) -> void:
	match mode:
		Mode.BUILD:
			_process_build()
		Mode.MOVE:
			_process_move()
		_:
			_hide_indicator()


# ============================================================
# ACTUALIZACION POR MODO
# ============================================================

func _process_build() -> void:
	if preview == null:
		_hide_indicator()
		return

	var pos: Vector3 = snap_to_grid(get_mouse_world_position())
	preview.global_position = pos
	preview.rotation.y = deg_to_rad(rotation_y)

	var cell: Vector2i = _cell_from_position(pos)
	var check: Dictionary = _can_place_at(cell)
	_show_indicator(pos, check["ok"])


func _process_move() -> void:
	if moving_item == null:
		_hide_indicator()
		return

	var pos: Vector3 = snap_to_grid(get_mouse_world_position())
	moving_item.global_position = pos

	var cell: Vector2i = _cell_from_position(pos)
	_show_indicator(pos, not buildings.has(cell))


# ============================================================
# POSICION DEL MOUSE
# ============================================================

func get_mouse_world_position() -> Vector3:
	var mouse_position: Vector2 = get_viewport().get_mouse_position()
	var ray_origin: Vector3 = camera.project_ray_origin(mouse_position)
	var ray_direction: Vector3 = camera.project_ray_normal(mouse_position)

	var plane := Plane(Vector3.UP, 0.0)
	var hit = plane.intersects_ray(ray_origin, ray_direction)

	if hit != null:
		return hit

	return Vector3.ZERO


func snap_to_grid(position: Vector3) -> Vector3:
	var x: float = round(position.x / cell_size) * cell_size
	var z: float = round(position.z / cell_size) * cell_size
	return Vector3(x, 0.0, z)


func _cell_from_position(position: Vector3) -> Vector2i:
	return Vector2i(
		roundi(position.x / cell_size),
		roundi(position.z / cell_size)
	)


func _cell_to_position(cell: Vector2i) -> Vector3:
	return Vector3(cell.x * cell_size, 0.0, cell.y * cell_size)


# ============================================================
# INDICADOR DE CELDA
# ============================================================

func _create_indicator() -> void:
	_indicator = MeshInstance3D.new()

	var box := BoxMesh.new()
	box.size = Vector3(cell_size, 0.08, cell_size)
	_indicator.mesh = box

	_indicator_mat = StandardMaterial3D.new()
	_indicator_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_indicator_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_indicator_mat.albedo_color = Color(0.25, 0.9, 0.35, 0.35)
	_indicator_mat.no_depth_test = true
	_indicator.material_override = _indicator_mat

	_indicator.visible = false
	add_child(_indicator)


func _show_indicator(pos: Vector3, valid: bool) -> void:
	if _indicator == null:
		return

	_indicator.visible = true
	_indicator.global_position = Vector3(pos.x, INDICATOR_HEIGHT, pos.z)

	if valid:
		_indicator_mat.albedo_color = Color(0.25, 0.9, 0.35, 0.35)
	else:
		_indicator_mat.albedo_color = Color(0.95, 0.2, 0.2, 0.42)


func _hide_indicator() -> void:
	if _indicator != null:
		_indicator.visible = false


# ============================================================
# MODOS
# ============================================================

func set_mode(new_mode: int) -> void:
	if new_mode == mode:
		return

	# Limpiar lo que quedara a medias en el modo anterior
	if mode == Mode.MOVE and moving_item != null:
		cancel_move()

	if new_mode != Mode.BUILD:
		cancel_building()

	mode = new_mode
	_hide_indicator()
	mode_changed.emit(mode)


# ============================================================
# SELECCIONAR EDIFICIO
# ============================================================

func select_building(def: Dictionary, scene: PackedScene) -> void:
	if def.is_empty() or scene == null:
		cancel_building()
		return

	# No se puede seleccionar un edificio bloqueado
	if not is_def_unlocked(def):
		_alert_locked(def)
		cancel_building()
		return

	# Guardar edificio seleccionado, su costo y sus metadatos
	selected_building = scene
	selected_cost = int(def.get("cost", 0))
	selected_type = str(def.get("type", ""))
	selected_level = int(def.get("level", 0))
	selected_def = def
	selected_scene = scene

	set_mode(Mode.BUILD)

	set_mode(Mode.BUILD)

	selected_def = def
	selected_scene = scene
	selected_cost = int(def.get("cost", 0))
	rotation_y = 0.0

	if preview != null:
		preview.queue_free()
		preview = null

	preview = selected_scene.instantiate()
	add_child(preview)
	preview.process_mode = Node.PROCESS_MODE_DISABLED

	selection_changed.emit(true)


func cancel_building() -> void:
	selected_def = {}
	selected_scene = null
	selected_cost = 0
	rotation_y = 0.0

	if preview != null:
		preview.queue_free()
		preview = null

	_hide_indicator()
	selection_changed.emit(false)


func is_selected() -> bool:
	return not selected_def.is_empty()


# ============================================================
# BLOQUEO POR NIVELES
# ============================================================

func is_def_unlocked(def: Dictionary) -> bool:
	if def.is_empty():
		return false

	var category: String = str(def.get("category", ""))
	var level: int = int(def.get("level", 0))
	var required: int = BuildingCatalog.required_level(category, level)

	if required <= 0:
		return true

	return count_by_level(category, required) >= 1


func count_by_level(category: String, level: int) -> int:
	var total: int = 0

	for cell in buildings:
		var item = buildings[cell]

		if not is_instance_valid(item):
			continue

		if str(item.get_meta("category", "")) == category \
				and int(item.get_meta("level", 0)) == level:
			total += 1

	return total


func _alert_locked(def: Dictionary) -> void:
	var category: String = str(def.get("category", ""))
	var level: int = int(def.get("level", 0))
	var required: int = BuildingCatalog.required_level(category, level)
	var name: String = str(def.get("name", "este edificio"))

	if required <= 0:
		alert_requested.emit("No puedes construir %s todavia." % name)
		return

	alert_requested.emit(
		"Necesitas una Residencia LVL %d construida para colocar %s."
		% [required, name]
	)


# ============================================================
# COMPROBAR COLOCACION
# ============================================================

func _can_place_at(cell: Vector2i) -> Dictionary:
	if not buildings.has(cell):
		return {"ok": true, "upgrade": null}

	var existing = buildings[cell]

	if not is_instance_valid(existing):
		return {"ok": true, "upgrade": null}

	# Celda ocupada: solo se permite si es una mejora valida
	if _is_upgrade_target(existing):
		return {"ok": true, "upgrade": existing}

	return {"ok": false, "upgrade": null}


func _is_upgrade_target(existing: Node3D) -> bool:
	if selected_def.is_empty():
		return false

	var category: String = str(selected_def.get("category", ""))
	var level: int = int(selected_def.get("level", 0))

	if category != BuildingCatalog.CATEGORY_RESIDENCE or level < 2:
		return false

	if str(existing.get_meta("category", "")) != category:
		return false

	return int(existing.get_meta("level", 0)) == level - 1


# ============================================================
# CONSTRUIR
# ============================================================

func place_building() -> void:
	if selected_def.is_empty() or selected_scene == null:
		return

	if not is_def_unlocked(selected_def):
		_alert_locked(selected_def)
		cancel_building()
		return

	var scene: PackedScene = selected_scene
	var def: Dictionary = selected_def

	var pos: Vector3 = snap_to_grid(get_mouse_world_position())
	var cell: Vector2i = _cell_from_position(pos)

	var check: Dictionary = _can_place_at(cell)

	if not check["ok"]:
		alert_requested.emit("Esa celda ya esta ocupada.")
		return

	if not Economy.can_afford(selected_cost):
		alert_requested.emit("No tienes fondos suficientes.")
		return

	Economy.spend(selected_cost)

	# Reemplazar el edificio de nivel inferior (mejora in place)
	var upgrade: Node3D = check["upgrade"]

	if upgrade != null:
		var refund: int = _refund_of(upgrade)
		_destroy_item(upgrade)

		if refund > 0:
			Economy.add(refund)

	_spawn(scene, def, cell, pos, rotation_y)
	buildings_changed.emit()


func _spawn(scene: PackedScene, def: Dictionary, cell: Vector2i, pos: Vector3, rot_deg: float) -> Node3D:
	var item: Node3D = scene.instantiate()
	buildings_container.add_child(item)
	item.global_position = pos
	item.rotation.y = deg_to_rad(rot_deg)

	_apply_meta(item, def, cell)
	buildings[cell] = item

	return item


func _apply_meta(item: Node3D, def: Dictionary, cell: Vector2i) -> void:
	item.set_meta("def_id", str(def.get("id", "")))
	item.set_meta("category", str(def.get("category", "")))
	item.set_meta("level", int(def.get("level", 0)))
	item.set_meta("cost", int(def.get("cost", 0)))
	item.set_meta("cell", cell)
	item.set_meta("local_aabb", _compute_local_aabb(item))


func _compute_local_aabb(item: Node3D) -> AABB:
	var inv: Transform3D = item.global_transform.affine_inverse()

	var result := AABB()
	var found: bool = false
	var pending: Array = [item]

	while not pending.is_empty():
		var node: Node = pending.pop_back()

		for child in node.get_children():
			pending.push_back(child)

		if node is MeshInstance3D:
			var mesh_node := node as MeshInstance3D
			var box: AABB = (inv * mesh_node.global_transform) * mesh_node.get_aabb()

			if not found:
				result = box
				found = true
			else:
				result = result.merge(box)

	if not found:
		return AABB(Vector3(-1, 0, -1), Vector3(2, 2, 2))

	return result


# ============================================================
# VENTA
# ============================================================

func try_sell() -> void:
	var target: Node3D = _object_under_mouse()

	if target == null:
		return

	_pending_sale = target
	sale_confirmation_requested.emit(
		target,
		_refund_of(target),
		_display_name_of(target)
	)


func confirm_sale() -> void:
	if _pending_sale == null or not is_instance_valid(_pending_sale):
		_pending_sale = null
		return

	var refund: int = _refund_of(_pending_sale)
	_destroy_item(_pending_sale)
	_pending_sale = null

	if refund > 0:
		Economy.add(refund)

	buildings_changed.emit()
	alert_requested.emit("Vendido: +%s" % Economy.format(refund))


func cancel_sale() -> void:
	_pending_sale = null


# ============================================================
# MOVER
# ============================================================

func try_move() -> void:
	# Segundo clic = soltar el elemento que se esta moviendo
	if moving_item != null:
		_drop_move()
		return

	var target: Node3D = _object_under_mouse()

	if target == null:
		return

	moving_item = target
	_moving_cell = target.get_meta("cell", Vector2i.ZERO)
	_moving_pos = target.global_position
	_moving_rot = target.rotation.y

	# Liberar su celda mientras se mueve
	if buildings.get(_moving_cell) == target:
		buildings.erase(_moving_cell)

	alert_requested.emit(
		"Moviendo %s. Clic para colocar, clic derecho para cancelar."
		% _display_name_of(target)
	)


func _drop_move() -> void:
	var pos: Vector3 = snap_to_grid(get_mouse_world_position())
	var cell: Vector2i = _cell_from_position(pos)

	if buildings.has(cell):
		alert_requested.emit("Esa celda ya esta ocupada.")
		return

	moving_item.global_position = pos
	_apply_move_cell(moving_item, cell)
	moving_item = null

	buildings_changed.emit()


func cancel_move() -> void:
	if moving_item == null:
		return

	moving_item.global_position = _moving_pos
	moving_item.rotation.y = _moving_rot
	_apply_move_cell(moving_item, _moving_cell)
	moving_item = null

	buildings_changed.emit()


func _apply_move_cell(item: Node3D, cell: Vector2i) -> void:
	item.set_meta("cell", cell)
	item.set_meta("local_aabb", _compute_local_aabb(item))
	buildings[cell] = item


# ============================================================
# UTILIDADES
# ============================================================

func _object_under_mouse() -> Node3D:
	var pos: Vector3 = get_mouse_world_position()

	for cell in buildings:
		var item = buildings[cell]

		if not is_instance_valid(item):
			continue

		var box: AABB = item.get_meta(
			"local_aabb",
			AABB(Vector3(-1, 0, -1), Vector3(2, 2, 2))
		)
		var local: Vector3 = item.global_transform.affine_inverse() * pos

		if box.has_point(local):
			return item

	return null


func _destroy_item(item: Node3D) -> void:
	if not is_instance_valid(item):
		return

	var cell = item.get_meta("cell", null)

	if cell != null and buildings.get(cell) == item:
		buildings.erase(cell)

	item.queue_free()


func _refund_of(item: Node3D) -> int:
	var category: String = str(item.get_meta("category", ""))
	var cost: int = int(item.get_meta("cost", 0))
	return BuildingCatalog.refund_for(category, cost)


func _display_name_of(item: Node3D) -> String:
	var def := BuildingCatalog.get_def_by_id(str(item.get_meta("def_id", "")))

	if not def.is_empty():
		return str(def.get("name", "Elemento"))

	return "Elemento"


# ============================================================
# INPUT
# ============================================================

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT:
				_left_click()
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				_right_click()
	elif event is InputEventKey:
		if event.pressed and not event.echo:
			_key_pressed(event.keycode)


func _left_click() -> void:
	match mode:
		Mode.BUILD:
			place_building()
		Mode.SELL:
			try_sell()
		Mode.MOVE:
			try_move()


func _right_click() -> void:
	match mode:
		Mode.BUILD:
			cancel_building()
		Mode.MOVE:
			cancel_move()
		Mode.SELL:
			set_mode(Mode.BUILD)


func _key_pressed(keycode: int) -> void:
	if keycode == KEY_Q:
		_rotate(-90.0)
	elif keycode == KEY_E:
		_rotate(90.0)
	elif keycode == KEY_ESCAPE:
		if moving_item != null:
			cancel_move()
		elif mode == Mode.BUILD:
			cancel_building()
		else:
			set_mode(Mode.BUILD)


func _rotate(amount: float) -> void:
	if mode == Mode.BUILD and preview != null:
		rotation_y += amount
	elif mode == Mode.MOVE and moving_item != null:
		moving_item.rotation.y += deg_to_rad(amount)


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
	selected_def = {}
	selected_scene = null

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
# PRESUPUESTO
# ============================================================
# ============================================================

func _on_money_changed(_value: int) -> void:
	if selected_def.is_empty():
		return

	if not Economy.can_afford(selected_cost):
		cancel_building()
