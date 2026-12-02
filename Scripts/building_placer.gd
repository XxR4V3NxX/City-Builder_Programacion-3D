extends Node3D


# ============================================================
# SIGNALS
# ============================================================

# Catalogo compartido de edificios y carreteras
const BuildingCatalog = preload("res://Scripts/building_catalog.gd")


signal selection_changed(has_selection: bool)
signal buildings_changed()
signal alert_requested(message: String)
signal gain_requested(amount: int, label: String)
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
@onready var road_sound: AudioStreamPlayer = get_node_or_null("RoadSound")
@onready var build_sound: AudioStreamPlayer = get_node_or_null("BuildSound")

# Sonido al colocar carreteras. Se carga por codigo porque el importador
# de MP3 no procesa este archivo en el editor.
const ROAD_SOUND_PATH: String = "res://MusicAndSounds/Sounds/RoadSound.mp3"

# Duracion de la animacion si el sonido de construccion no esta disponible.
const BUILD_EFFECT_FALLBACK_SECONDS: float = 1.0

# Revela el edificio de abajo hacia arriba mientras suena BuilSound.
const BuildEffect = preload("res://Scripts/build_effect.gd")


# ============================================================
# ESTADO
# ============================================================

var mode: int = Mode.BUILD

# Construccion
var selected_def: Dictionary = {}
var selected_scene: PackedScene = null
var selected_cost: int = 0

#colocacion multiple de carreteras
var _road_dragging:bool = false
var _road_drag_cells: Dictionary = {}
var _road_drag_last_cell: Vector2i = Vector2i.ZERO

# Toque pendiente: se resuelve al soltar, salvo que sea un arrastre de camara
var _tap_pending: bool = false

# Ultima posicion conocida del puntero (raton o dedo) en coords del lienzo.
# En movil get_viewport().get_mouse_position() no sigue al dedo, asi que
# todas las consultas al mundo usan esta posicion.
var _pointer_pos: Vector2 = Vector2.ZERO
var _pointer_known: bool = false
var _pointer_from_touch: bool = false
var _touch_down: bool = false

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

# Colocación múltiple de carreteras



# ============================================================
# INICIO
# ============================================================

func _ready() -> void:
	print("building placer activo")
	add_to_group("building_placer")
	Economy.money_changed.connect(_on_money_changed)
	_setup_road_sound()
	_create_indicator()

	var rig := get_node_or_null("../CameraRig")
	if rig != null and rig.has_signal("pan_started"):
		rig.pan_started.connect(_on_camera_pan_started)


func _process(_delta: float) -> void:
	# Si el clic se solto sobre la UI, el evento de soltar no llega aqui.
	if _tap_pending and not _pointer_down():
		_tap_pending = false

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
 
	# Si el boton ya no esta presionado, el arrastre termino
	# (por si el sistema de UI se quedo con el evento de soltar).
	if _road_dragging and not _pointer_down():
		_road_dragging = false
		return
 
	# Arrastrar carreteras solo si el mouse esta sobre el mundo,
	# no sobre la barra ni otros paneles.
	if _road_dragging and not _mouse_over_ui():
		_process_road_drag(pos)


func _process_move() -> void:
	if moving_item == null:
		_hide_indicator()
		return

	# En movil el elemento sigue al dedo solo mientras se presiona y
	# nunca se mueve cuando el dedo esta sobre la UI (barra, botones...).
	if _pointer_from_touch and not _touch_down:
		return

	if _mouse_over_ui():
		return

	var pos: Vector3 = snap_to_grid(get_mouse_world_position())
	moving_item.global_position = pos

	var cell: Vector2i = _cell_from_position(pos)
	_show_indicator(pos, not buildings.has(cell))


# ============================================================
# POSICION DEL MOUSE
# ============================================================
func _mouse_over_ui(point: Vector2 = Vector2.INF) -> bool:
	var pos: Vector2 = point

	if pos == Vector2.INF:
		pos = _pointer_pos if _pointer_known else get_viewport().get_mouse_position()

	for node in get_tree().get_nodes_in_group("ui_blocker"):
		if node is Control and node.is_visible_in_tree():
			if (node as Control).get_global_rect().has_point(pos):
				return true

	# Recorrido generico: cualquier Control visible que reciba el puntero
	# bloquea el mundo, sin depender de mantener el grupo ui_blocker.
	var layer := get_node_or_null("../UI")
	if layer != null:
		return _ui_blocks_point(layer, pos)

	return false


func _ui_blocks_point(node: Node, point: Vector2) -> bool:
	for child in node.get_children():
		if child is Control:
			var control := child as Control

			if control.is_visible_in_tree():
				if (
					control.mouse_filter != Control.MOUSE_FILTER_IGNORE
					and control.get_global_rect().has_point(point)
				):
					return true

				if _ui_blocks_point(control, point):
					return true
		elif child.get_child_count() > 0:
			if _ui_blocks_point(child, point):
				return true

	return false


# Puntero presionado: dedo si el ultimo input vino de touch, o clic.
func _pointer_down() -> bool:
	if _pointer_from_touch:
		return _touch_down

	return Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)


# Rastrea el puntero aunque el evento lo consuma la UI.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		# Los eventos emulados desde el dedo ya se leen como touch.
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return

		_pointer_pos = event.position
		_pointer_known = true
		_pointer_from_touch = false
		return

	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		var point: Vector2 = event.position

		if event is InputEventScreenTouch:
			_touch_down = event.pressed
		else:
			_touch_down = true

		# Un dedo sobre la UI no mueve la vista previa ni el elemento.
		if _mouse_over_ui(point):
			return

		_pointer_pos = point
		_pointer_known = true
		_pointer_from_touch = true


func get_mouse_world_position() -> Vector3:
	var mouse_position: Vector2 = (
		_pointer_pos if _pointer_known else get_viewport().get_mouse_position()
	)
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
	selected_def = def
	selected_scene = scene
	selected_cost = int(def.get("cost", 0))
	selected_type = str(def.get("category", ""))
	selected_level = int(def.get("level", 0))
	rotation_y = 0.0

	set_mode(Mode.BUILD)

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
	selected_type = ""
	selected_level = 0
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
	var edificio_name: String = str(def.get("name", "este edificio"))

	if required <= 0:
		alert_requested.emit("No puedes construir %s todavia." % edificio_name)
		return

	alert_requested.emit(
		"Necesitas una Residencia LVL %d construida para colocar %s."
		% [required, edificio_name]
	)


# ============================================================
# COMPROBAR COLOCACION
# ============================================================

func _can_place_at(cell: Vector2i) -> Dictionary:
	var needs_base: bool = _selected_requires_upgrade()

	if not buildings.has(cell):
		# Una residencia de nivel N>=2 solo se coloca sobre una de nivel N-1.
		if needs_base:
			return {"ok": false, "upgrade": null, "reason": "needs_base"}
		return {"ok": true, "upgrade": null, "reason": ""}

	var existing = buildings[cell]

	if not is_instance_valid(existing):
		if needs_base:
			return {"ok": false, "upgrade": null, "reason": "needs_base"}
		return {"ok": true, "upgrade": null, "reason": ""}

	# Celda ocupada: solo se permite si es una mejora valida
	if _is_upgrade_target(existing):
		return {"ok": true, "upgrade": existing, "reason": ""}

	if needs_base:
		return {"ok": false, "upgrade": null, "reason": "wrong_base"}

	return {"ok": false, "upgrade": null, "reason": "occupied"}


# True cuando el edificio seleccionado solo puede colocarse mejorando
# in-place una residencia del nivel inmediatamente inferior.
func _selected_requires_upgrade() -> bool:
	if selected_def.is_empty():
		return false

	var category: String = str(selected_def.get("category", ""))
	var level: int = int(selected_def.get("level", 0))

	return category == BuildingCatalog.CATEGORY_RESIDENCE and level >= 2


# True cuando el elemento ya colocado vive sobre su residencia base
# (nivel N>=2) y por lo tanto no debe poder reubicarse.
func _is_locked_in_place(item: Node3D) -> bool:
	if item == null or not is_instance_valid(item):
		return false

	return str(item.get_meta("category", "")) == BuildingCatalog.CATEGORY_RESIDENCE \
		and int(item.get_meta("level", 0)) >= 2


# Mensaje de alerta segun el motivo del rechazo
func _placement_alert(reason: String) -> String:
	var level: int = int(selected_def.get("level", 0))
	var name: String = str(selected_def.get("name", "este edificio"))

	match reason:
		"needs_base":
			return "Coloca %s sobre una Residencia LVL %d (mejora in-place)." % [name, level - 1]
		"wrong_base":
			return "Solo puedes colocar %s sobre una Residencia LVL %d." % [name, level - 1]
		_:
			return "Esa celda ya esta ocupada."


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
		alert_requested.emit(_placement_alert(str(check.get("reason", ""))))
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
			gain_requested.emit(refund, "Mejora: ")

	_spawn(scene, def, cell, pos, rotation_y)

	# Actualizar las carreteras después de registrar la nueva pieza.
	if str(def.get("category", "")) == BuildingCatalog.CATEGORY_ROAD:
		print("Colocación de carretera detectada en: ", cell)
		_refresh_roads_around(cell)

	buildings_changed.emit()

func _start_road_drag() -> void:
	if selected_def.is_empty():
		return

	if selected_type != BuildingCatalog.CATEGORY_ROAD:
		return

	_road_dragging = true
	_road_drag_cells.clear()

	var pos: Vector3 = snap_to_grid(get_mouse_world_position())
	_road_drag_last_cell = _cell_from_position(pos)

	_process_road_drag(pos)


func _process_road_drag(pos: Vector3) -> void:
	if not _road_dragging:
		return

	var current_cell: Vector2i = _cell_from_position(pos)

	var distance_x: int = abs(current_cell.x - _road_drag_last_cell.x)
	var distance_y: int = abs(current_cell.y - _road_drag_last_cell.y)
	var steps: int = maxi(distance_x, distance_y)

	if steps == 0:
		_place_road_drag_cell(current_cell)
		return

	# Procesar también las celdas intermedias.
	for i in range(steps + 1):
		if not _road_dragging:
			return

		var t: float = float(i) / float(steps)

		var cell := Vector2i(
			roundi(lerpf(float(_road_drag_last_cell.x), float(current_cell.x), t)),
			roundi(lerpf(float(_road_drag_last_cell.y), float(current_cell.y), t))
		)

		_place_road_drag_cell(cell)

	_road_drag_last_cell = current_cell


func _place_road_drag_cell(cell: Vector2i) -> void:
	if _road_drag_cells.has(cell):
		return

	# Registrar el intento para no repetirlo durante el mismo trazo.
	_road_drag_cells[cell] = true

	if selected_def.is_empty() or selected_scene == null:
		_road_dragging = false
		return

	if not is_def_unlocked(selected_def):
		_alert_locked(selected_def)
		_road_dragging = false
		return

	var check: Dictionary = _can_place_at(cell)

	if not check["ok"]:
		return

	var scene: PackedScene = selected_scene
	var def: Dictionary = selected_def
	var cost: int = selected_cost
	var pos: Vector3 = _cell_to_position(cell)

	if not Economy.can_afford(cost):
		alert_requested.emit("No tienes fondos suficientes.")
		_road_dragging = false
		return

	Economy.spend(cost)

	# Crear la carretera y registrar la celda.
	_spawn(scene, def, cell, pos, rotation_y)

	# Actualizar las conexiones de esta carretera y sus vecinas.
	_refresh_roads_around(cell)

	buildings_changed.emit()

# Sonido al colocar una carretera (nunca al colocar edificios): suena al
# empezar el arrastre y se repite cuando termina la reproduccion anterior.
func _setup_road_sound() -> void:
	if road_sound == null or road_sound.stream != null:
		return

	if FileAccess.file_exists(ROAD_SOUND_PATH):
		road_sound.stream = AudioStreamMP3.load_from_file(ROAD_SOUND_PATH)


func _play_road_sound() -> void:
	if road_sound == null or road_sound.stream == null:
		return

	# Mientras suena no se reinicia: al terminar vuelve a sonar si se sigue
	# colocando y tambien al soltar una carretera que se estaba moviendo.
	if road_sound.playing:
		return

	road_sound.play()


func _play_build_sound() -> float:
	if build_sound == null or build_sound.stream == null:
		return BUILD_EFFECT_FALLBACK_SECONDS

	build_sound.play()
	return build_sound.stream.get_length()


func _start_build_effect(item: Node3D, seconds: float) -> void:
	if item == null or not is_instance_valid(item):
		return

	var bounds: AABB = item.get_meta("local_aabb", AABB())
	var bottom_y: float = (item.global_transform * bounds.position).y

	var effect: Node = BuildEffect.new()
	effect.name = "BuildEffect"
	item.add_child(effect)
	effect.call("start", bottom_y, bounds.size.y, seconds)


func _spawn(
	scene: PackedScene,
	def: Dictionary,
	cell: Vector2i,
	pos: Vector3,
	rot_deg: float,
	with_effects: bool = true
) -> Node3D:
	var item: Node3D = scene.instantiate()
	buildings_container.add_child(item)
	item.global_position = pos
	item.rotation.y = deg_to_rad(rot_deg)

	_apply_meta(item, def, cell)
	buildings[cell] = item

	if with_effects:
		if str(def.get("category", "")) == BuildingCatalog.CATEGORY_ROAD:
			_play_road_sound()
		else:
			_start_build_effect(item, _play_build_sound())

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
		gain_requested.emit(refund, "Vendido: ")

	buildings_changed.emit()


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

	# Una residencia mejorada (nivel N>=2) vive sobre su base: no se mueve.
	if _is_locked_in_place(target):
		alert_requested.emit(
			"%s esta sobre su residencia base y no se puede mover. Vende o mejora la base."
			% _display_name_of(target)
		)
		return

	moving_item = target
	_moving_cell = target.get_meta("cell", Vector2i.ZERO)
	_moving_pos = target.global_position
	_moving_rot = target.rotation.y

	# Liberar su celda mientras se mueve
	if buildings.get(_moving_cell) == target:
		buildings.erase(_moving_cell)

	# Recalcular las carreteras vecinas: la que se levanta ya no conecta
	if _is_road(target):
		_refresh_roads_around(_moving_cell)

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

	# Guardar la celda de origen antes de actualizarla.
	var old_cell: Vector2i = _moving_cell
	var moved_item: Node3D = moving_item
	var was_road: bool = _is_road(moved_item)

	moved_item.global_position = pos
	_apply_move_cell(moved_item, cell)
	moving_item = null

	# Actualizar las carreteras del origen y del destino.
	if was_road:
		_play_road_sound()
		_refresh_roads_around(old_cell)
		_refresh_roads_around(cell)

	buildings_changed.emit()



func cancel_move() -> void:
	if moving_item == null:
		return

	moving_item.global_position = _moving_pos
	moving_item.rotation.y = _moving_rot
	_apply_move_cell(moving_item, _moving_cell)

	# Devolver la carretera a su celda y recalcular sus vecinas
	if _is_road(moving_item):
		_refresh_roads_around(_moving_cell)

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
	# Dedo: mismo flujo que el clic izquierdo, con la posicion del toque.
	if event is InputEventScreenTouch:
		_touch_down = event.pressed
		_pointer_from_touch = true

		if event.pressed:
			if _mouse_over_ui(event.position):
				return

			_begin_tap()
		else:
			_finish_tap()

		return

	if event is InputEventScreenDrag:
		_touch_down = true
		_pointer_from_touch = true
		return

	if event is InputEventMouseButton:

		# Los clics emulados desde el dedo ya se atienden como toque.
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return

		_pointer_pos = event.position
		_pointer_known = true
		_pointer_from_touch = false

		# Soltar el clic izquierdo resuelve el toque pendiente.
		# Va antes de la revision de UI para que nunca quede "pegado".
		if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_finish_tap()
			return

		if event.pressed:
			# Un clic sobre la UI no debe construir ni vender nada en el mundo.
			if _mouse_over_ui(event.position):
				return

			if event.button_index == MOUSE_BUTTON_LEFT:
				_begin_tap()
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				_right_click()

	elif event is InputEventKey:
		if event.pressed and not event.echo:
			_key_pressed(event.keycode)


func _on_camera_pan_started() -> void:
	# El clic se convirtio en arrastre de camara: no construir ni vender.
	_tap_pending = false


func _begin_tap() -> void:
	# Las carreteras se dibujan arrastrando: el trazo empieza al presionar.
	if mode == Mode.BUILD and selected_type == BuildingCatalog.CATEGORY_ROAD:
		_tap_pending = false
		_left_click()
		return

	# El resto de acciones espera a saber si fue un toque o un arrastre.
	_tap_pending = true


func _finish_tap() -> void:
	var was_tap: bool = _tap_pending
	_tap_pending = false

	if was_tap:
		# Soltar sobre la UI no coloca ni mueve nada en el mundo.
		if _mouse_over_ui():
			return

		_left_click()
	else:
		_road_dragging = false


# La camara pregunta si se esta dibujando una carretera: en ese caso no arrastra.
func is_road_dragging() -> bool:
	return _road_dragging


func _left_click() -> void:
	match mode:
		Mode.BUILD:
			if selected_type == BuildingCatalog.CATEGORY_ROAD:
				_start_road_drag()
			else:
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
# PRESUPUESTO
# ============================================================

func _on_money_changed(_value: int) -> void:
	if selected_def.is_empty():
		return

	if not Economy.can_afford(selected_cost):
		cancel_building()
		



# True si el elemento es una carretera colocada.
# Usa la constante del catalogo (CATEGORY_ROAD = "road").
func _is_road(item) -> bool:

	return is_instance_valid(item) and str(item.get_meta("category", "")) == BuildingCatalog.CATEGORY_ROAD


# Conjunto de celdas con carretera: Vector2i -> true (formato de RoadAutotile)
func _road_cells() -> Dictionary:

	var roads: Dictionary = {}

	for cell in buildings:
		if _is_road(buildings[cell]):
			roads[cell] = true

	return roads






# Recalcula la pieza de la celda cambiada y de sus vecinas que sean carretera
func _refresh_roads_around(cell: Vector2i) -> void:
	print("AUTOTILING ACTIVO")
	var roads: Dictionary = _road_cells()

	print("\n--- AUTOTILING ---")
	print("Celda modificada: ", cell)
	print("Carreteras registradas: ", roads.keys())

	for c in RoadAutotile.affected_cells(cell):
		if roads.has(c):
			print("Actualizando carretera: ", c)
			_update_road_at(c, roads)


# Aplica la pieza correcta (escena y rotacion) a una carretera
func _update_road_at(cell: Vector2i, roads: Dictionary) -> void:
	var mask := RoadAutotile.mask_for(cell, roads)
	var piece := RoadAutotile.piece_for(cell, roads)
	var kind: int = piece["kind"]

	print(
		"Celda: ", cell,
		" | Mascara: ", mask,
		" | Tipo: ", kind,
		" | Rotacion: ", piece["rotation"]
	)

	if kind == RoadAutotile.Kind.NONE:
		kind = RoadAutotile.Kind.STRAIGHT

	var item: Node3D = buildings[cell]

	if int(item.get_meta("road_kind", -1)) != kind:
		item = _swap_road_scene(cell, item, kind)
		print("Carretera final: ", item.name)
		print("Visible: ", item.is_visible_in_tree())
		print("Posición global: ", item.global_position)
		print("Hijos del modelo: ", item.get_child_count())
		
	item.rotation.y = deg_to_rad(
		RoadAutotile.rotation_degrees_y(piece["rotation"])
	)


# Reemplaza una carretera por la escena de otro tipo, conservando posicion y datos
func _swap_road_scene(cell: Vector2i, old: Node3D, kind: int) -> Node3D:
	var path: String = _road_scene_path(kind)

	if path.is_empty() or not ResourceLoader.exists(path):
		push_error("Escena de carretera no encontrada: " + path)
		return old

	var packed: PackedScene = load(path)

	if packed == null:
		push_error("No se pudo cargar la escena: " + path)
		return old

	var item := packed.instantiate() as Node3D

	if item == null:
		push_error("La escena no tiene un nodo raíz Node3D: " + path)
		return old

	buildings_container.add_child(item)
	item.global_transform = old.global_transform

	for key in ["def_id", "category", "level", "cost"]:
		item.set_meta(key, old.get_meta(key, null))

	item.set_meta("cell", cell)
	item.set_meta("road_kind", kind)
	item.set_meta("local_aabb", _compute_local_aabb(item))

	buildings[cell] = item
	old.queue_free()

	return item


# Escena de cada tipo de pieza, tomada del catalogo por id.
# Mapeo segun los nombres de los modelos (ver notas abajo).
func _road_scene_path(kind: int) -> String:

	var id: String = ""

	match kind:
		RoadAutotile.Kind.STRAIGHT:
			id = "road_straight"        # Road_Straight.tscn
		RoadAutotile.Kind.CORNER:
			id = "road_corner"          # Road_Corner.tscn
		RoadAutotile.Kind.T:
			id = "road_split"        # Road_Junction.tscn (conjuncion en T)
		RoadAutotile.Kind.CROSS:
			id = "road_junction"        # Road_Straight_Crossing.tscn (cruce de 4)
		RoadAutotile.Kind.DEAD_END:
			id = "road_straight"        # PROVISIONAL: no hay modelo de fin de camino

	var def: Dictionary = BuildingCatalog.get_def_by_id(id)

	if def.is_empty():
		push_error("No existe el ID de carretera: " + id)
		return ""

	var path: String = str(def.get("scene", ""))

	if not ResourceLoader.exists(path):
		push_error("No existe la escena: " + path)
		return ""

	print("Autotiling: ", id, " -> ", path)

	return path


# ============================================================
# GUARDAR / CARGAR PARTIDA
# ============================================================

# Estado de la ciudad para el backend: una entrada por celda ocupada.
# El formato lo consume res://Backend/server.js (/city/save).
func get_save_data() -> Array:
	var data: Array = []

	for cell in buildings:
		var item = buildings[cell]

		if not is_instance_valid(item):
			continue

		var def_id: String = str(item.get_meta("def_id", ""))

		if def_id.is_empty():
			continue

		var pos: Vector3 = item.global_position

		data.append({
			"building_type": def_id,
			"building_level": maxi(int(item.get_meta("level", 0)), 1),
			"position_x": pos.x,
			"position_z": pos.z,
			"rotation_y": rad_to_deg(item.rotation.y),
		})

	return data


# Reconstruye la ciudad con lo que devuelve /city/load/:id.
func load_from_data(entries: Array) -> void:
	clear_buildings()

	var road_cells: Array = []

	for entry in entries:
		if not entry is Dictionary:
			continue

		var def: Dictionary = BuildingCatalog.get_def_by_id(
			str(entry.get("building_type", ""))
		)

		if def.is_empty():
			continue

		var path: String = str(def.get("scene", ""))

		if not ResourceLoader.exists(path):
			push_warning("Partida: escena no encontrada " + path)
			continue

		var packed: PackedScene = load(path)

		if packed == null:
			continue

		var cell: Vector2i = _cell_from_position(Vector3(
			float(entry.get("position_x", 0.0)),
			0.0,
			float(entry.get("position_z", 0.0))
		))

		_spawn(
			packed,
			def,
			cell,
			_cell_to_position(cell),
			float(entry.get("rotation_y", 0.0)),
			false
		)

		if str(def.get("category", "")) == BuildingCatalog.CATEGORY_ROAD:
			road_cells.append(cell)

	# Rehacer las conexiones de cada carretera cargada.
	for cell in road_cells:
		_refresh_roads_around(cell)

	buildings_changed.emit()

# Gira la pieza seleccionada o en movimiento (usado por los botones tactiles)
func rotate_by(amount: float) -> void:
	_rotate(amount)

# Vaciar la ciudad actual (al empezar una partida nueva o al cargar).
func clear_buildings() -> void:
	for cell in buildings:
		var item = buildings[cell]

		if is_instance_valid(item):
			item.queue_free()

	buildings.clear()

	_pending_sale = null
	moving_item = null
	_road_dragging = false
	_road_drag_cells.clear()

	buildings_changed.emit()
