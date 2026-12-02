extends Node3D


# ============================================================
# CONFIGURACION
# ============================================================

@export var move_speed: float = 15.0
@export var drag_speed: float = 0.05

@export var zoom_speed: float = 2.0
@export var min_zoom: float = 8.0
@export var max_zoom: float = 40.0

# Pixeles que hay que mover el puntero/dedo antes de que el clic
# cuente como arrastre y no como un toque para construir/vender.
const PAN_SLOP: float = 10.0

# Avisa al BuildingPlacer de que el clic se convirtio en arrastre.
signal pan_started


# ============================================================
# REFERENCIAS
# ============================================================

@onready var camera: Camera3D = $Camera3D


# ============================================================
# VARIABLES
# ============================================================

# Arrastre con el boton central (escritorio)
var dragging: bool = false

# Arrastre con clic izquierdo / un dedo
var _left_down: bool = false
var _left_start: Vector2 = Vector2.ZERO
var _pan_active: bool = false
var _touch_down: bool = false
var _mouse_down: bool = false
var _placer: Node = null


# ============================================================
# MOVIMIENTO CON TECLADO
# ============================================================

func _process(delta: float) -> void:

	# Si el boton se solto sobre la UI el evento no llega aqui:
	# cerrar el arrastre para que no quede pegado.
	if _left_down and not _pointer_down():
		_end_left_drag()

	var direction := Vector3.ZERO

	# W
	if Input.is_key_pressed(KEY_W):
		direction.z += 1.0

	# S
	if Input.is_key_pressed(KEY_S):
		direction.z -= 1.0

	# A
	if Input.is_key_pressed(KEY_A):
		direction.x -= 1.0

	# D
	if Input.is_key_pressed(KEY_D):
		direction.x += 1.0


	# Si hay movimiento
	if direction != Vector3.ZERO:

		direction = direction.normalized()

		# Movimiento relativo a la orientacion de la camara
		var forward: Vector3 = -camera.global_transform.basis.z
		var right: Vector3 = camera.global_transform.basis.x

		# No queremos movimiento vertical
		forward.y = 0.0
		right.y = 0.0

		forward = forward.normalized()
		right = right.normalized()

		var movement: Vector3 = (
			right * direction.x
			+ forward * direction.z
		)

		global_position += movement * move_speed * delta


# ============================================================
# INPUT DEL MOUSE / TOUCH
# ============================================================

func _unhandled_input(event: InputEvent) -> void:

	# Dedo: presionar y arrastrar mueve la camara igual que el clic izquierdo.
	if event is InputEventScreenTouch:
		_touch_down = event.pressed

		if event.pressed:
			_begin_left_drag(event.position)
		else:
			_end_left_drag()

		return

	if event is InputEventScreenDrag:
		# Solo si el dedo empezo sobre el mundo: un arrastre que nace
		# en un boton no debe mover la camara.
		if _left_down:
			_update_pan(event.position, event.relative)

		return

	if event is InputEventMouseButton:

		# El clic emulado desde el dedo ya se atiende como touch.
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return

		# Clic izquierdo / un dedo: empezar a medir si es toque o arrastre
		if event.button_index == MOUSE_BUTTON_LEFT:

			if event.pressed:
				_begin_left_drag(event.position)
			else:
				_end_left_drag()

		# Boton central = arrastre clasico de escritorio
		elif event.button_index == MOUSE_BUTTON_MIDDLE:

			dragging = event.pressed

		# Rueda hacia arriba = acercar
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:

			if event.pressed:
				zoom_camera(-zoom_speed)

		# Rueda hacia abajo = alejar
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:

			if event.pressed:
				zoom_camera(zoom_speed)


	if event is InputEventMouseMotion:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return

		_update_pan(event.position, event.relative)


# Al superar el umbral el clic/dedo se convierte en arrastre de camara.
func _update_pan(pointer_pos: Vector2, relative: Vector2) -> void:
	if _left_down and not _pan_active:
		if pointer_pos.distance_to(_left_start) > PAN_SLOP:

			# Con una carretera seleccionada el arrastre dibuja,
			# asi que la camara no se mueve.
			if not _is_drawing_road():
				_pan_active = true
				pan_started.emit()

	if _pan_active or dragging:
		drag_camera(relative)


# Puntero presionado: dedo si el ultimo input vino de touch, o clic.
func _pointer_down() -> bool:
	return _touch_down or _mouse_down


# Estado crudo del boton: se lee antes que la UI para que un soltar
# consumido por un boton no deje la camara "pegada".
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_touch_down = event.pressed
		return

	if event is InputEventScreenDrag:
		_touch_down = true
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_mouse_down = event.pressed


func _begin_left_drag(position: Vector2) -> void:
	_left_down = true
	_pan_active = false
	_left_start = position


func _end_left_drag() -> void:
	_left_down = false
	_pan_active = false


func _is_drawing_road() -> bool:
	if _placer == null or not is_instance_valid(_placer):
		_placer = get_tree().get_first_node_in_group("building_placer")

	return (
		_placer != null
		and _placer.has_method("is_road_dragging")
		and _placer.is_road_dragging()
	)


# ============================================================
# ARRASTRAR CAMARA
# ============================================================

func drag_camera(mouse_delta: Vector2) -> void:

	var right: Vector3 = camera.global_transform.basis.x
	var forward: Vector3 = -camera.global_transform.basis.z

	# Mantener movimiento sobre el suelo
	right.y = 0.0
	forward.y = 0.0

	right = right.normalized()
	forward = forward.normalized()

	# Arrastrar como si se agarrara el mapa: el mundo sigue al dedo.
	global_position += (
		forward * mouse_delta.y
		- right * mouse_delta.x
	) * drag_speed


# ============================================================
# ZOOM
# ============================================================

func zoom_camera(amount: float) -> void:

	camera.size += amount

	camera.size = clamp(
		camera.size,
		min_zoom,
		max_zoom
	)
