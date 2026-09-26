extends Node3D


# ============================================================
# CONFIGURACIÓN
# ============================================================

@export var move_speed: float = 15.0
@export var drag_speed: float = 0.05

@export var zoom_speed: float = 2.0
@export var min_zoom: float = 8.0
@export var max_zoom: float = 40.0


# ============================================================
# REFERENCIAS
# ============================================================

@onready var camera: Camera3D = $Camera3D


# ============================================================
# VARIABLES
# ============================================================

var dragging: bool = false


# ============================================================
# MOVIMIENTO
# ============================================================

func _process(delta: float) -> void:

	var direction := Vector3.ZERO

	# W
	if Input.is_key_pressed(KEY_W):
		direction.z -= 1.0

	# S
	if Input.is_key_pressed(KEY_S):
		direction.z += 1.0

	# A
	if Input.is_key_pressed(KEY_A):
		direction.x -= 1.0

	# D
	if Input.is_key_pressed(KEY_D):
		direction.x += 1.0


	# Si hay movimiento
	if direction != Vector3.ZERO:

		direction = direction.normalized()

		# Movimiento relativo a la orientación de la cámara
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
# INPUT DEL MOUSE
# ============================================================

func _unhandled_input(event: InputEvent) -> void:

	# --------------------------------------------------------
	# BOTONES DEL MOUSE
	# --------------------------------------------------------

	if event is InputEventMouseButton:

		# Botón central = activar/desactivar arrastre
		if event.button_index == MOUSE_BUTTON_MIDDLE:

			dragging = event.pressed


		# Rueda hacia arriba = acercar
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:

			if event.pressed:
				zoom_camera(-zoom_speed)


		# Rueda hacia abajo = alejar
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:

			if event.pressed:
				zoom_camera(zoom_speed)


	# --------------------------------------------------------
	# MOVIMIENTO DEL MOUSE
	# --------------------------------------------------------

	if event is InputEventMouseMotion:

		if dragging:
			drag_camera(event.relative)


# ============================================================
# ARRASTRAR CÁMARA
# ============================================================

func drag_camera(mouse_delta: Vector2) -> void:

	var right: Vector3 = camera.global_transform.basis.x
	var forward: Vector3 = -camera.global_transform.basis.z

	# Mantener movimiento sobre el suelo
	right.y = 0.0
	forward.y = 0.0

	right = right.normalized()
	forward = forward.normalized()

	# Movimiento horizontal
	var movement: Vector3 = (
		right * mouse_delta.x
		+ forward * mouse_delta.y
	)

	global_position -= movement * drag_speed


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
