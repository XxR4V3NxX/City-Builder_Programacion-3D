extends Control

# ============================================================
# BOTONES TACTILES PARA GIRAR
# ============================================================
# Dos botones con los iconos de girar. Solo se muestran cuando hay
# algo que girar (un edificio en colocacion o un elemento en movimiento).
# Se colocan justo encima de la barra de construccion, sin importar
# su altura, porque la leen de la barra misma.
#
# Configuracion en el editor:
#   - Este nodo: Control con Mouse -> Filter -> Ignore
#   - Asignar la barra en "bar" (el Control de la barra de construccion)
#   - Asignar los iconos en rotate_left_icon y rotate_right_icon
#   - always_show: marcar para probar en PC

const ROTATE_STEP: float = 90.0

@export var rotate_left_icon: Texture2D    # flecha antihoraria -> Q
@export var rotate_right_icon: Texture2D   # flecha horaria -> E

# Barra de construccion: los botones se colocan encima de su borde superior
@export var bar: Control

# Separacion desde el borde izquierdo y desde la barra
@export var margin_side: float = 20.0
@export var margin_above_bar: float = 10.0

@export var button_size: Vector2 = Vector2(40, 40)

# Mostrar siempre (util para probar en PC sin pantalla tactil)
@export var always_show: bool = false

# Colores de la paleta naranja de la UI
const COLOR_BOX: Color = Color(0.93, 0.52, 0.15)
const COLOR_BOX_HOVER: Color = Color(0.329, 0.177, 0.0, 1.0)
const COLOR_BOX_PRESSED: Color = Color(0.76, 0.38, 0.09)
const COLOR_BOX_BORDER: Color = Color(0.55, 0.25, 0.05)

var _box: HBoxContainer = null
var _placer = null


func _ready() -> void:
	# El nodo raiz solo agrupa: no debe bloquear el mouse.
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Si la referencia no llego desde la escena, se busca la barra hermana.
	_resolve_bar()

	# En PC sin pantalla tactil no hace falta mostrar los botones
	if not always_show and not DisplayServer.is_touchscreen_available():
		visible = false
		set_process(false)
		return

	# Contenedor real de los dos botones, encima de la barra
	_box = HBoxContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_theme_constant_override("separation", 12)
	add_child(_box)

	_box.add_child(_make_button(rotate_left_icon, -ROTATE_STEP))
	_box.add_child(_make_button(rotate_right_icon, ROTATE_STEP))

	visible = false


func _resolve_bar() -> void:
	if bar != null:
		return

	var ui := get_parent()

	if ui != null:
		bar = ui.get_node_or_null("BuildMenu") as Control


func _process(_delta: float) -> void:
	var can_rotate := _can_rotate()
	visible = can_rotate

	if can_rotate:
		_place_above_bar()


# Coloca el grupo de botones justo encima del borde superior de la barra
func _place_above_bar() -> void:
	if bar == null or _box == null:
		return

	var box_size := _box.get_combined_minimum_size()
	_box.size = box_size

	var bar_top: float = bar.get_global_rect().position.y
	_box.global_position = Vector2(
		margin_side,
		bar_top - box_size.y - margin_above_bar
	)


# Crea un boton con icono y estilo naranja de la UI
func _make_button(icon: Texture2D, amount: float) -> Button:
	var b := Button.new()
	b.icon = icon
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = button_size
	b.focus_mode = Control.FOCUS_NONE

	# Limitar el tamano del icono dentro del boton (si no, sale enorme)
	b.add_theme_constant_override("icon_max_width", int(button_size.x) - 16)

	b.add_theme_stylebox_override("normal", _box_style(COLOR_BOX))
	b.add_theme_stylebox_override("hover", _box_style(COLOR_BOX_HOVER))
	b.add_theme_stylebox_override("pressed", _box_style(COLOR_BOX_PRESSED))
	b.add_theme_stylebox_override("focus", _box_style(COLOR_BOX))

	# Registrar como UI para que el placer no construya al tocarlos
	b.add_to_group("ui_blocker")

	b.pressed.connect(_on_rotate_pressed.bind(amount))
	return b


func _box_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = COLOR_BOX_BORDER
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	return style


func _on_rotate_pressed(amount: float) -> void:
	var placer = _get_placer()

	if placer != null:
		placer.rotate_by(amount)


# Muestra los botones solo si hay una pieza que girar
func _can_rotate() -> bool:
	var placer = _get_placer()

	if placer == null:
		return false

	var mode: int = placer.get("mode")

	# Mode.BUILD = 0: hay un edificio fantasma seleccionado
	if mode == 0:
		return placer.get("preview") != null

	# Mode.MOVE = 2: hay un elemento levantado
	if mode == 2:
		return placer.get("moving_item") != null

	return false


func _get_placer():
	if _placer == null or not is_instance_valid(_placer):
		_placer = get_tree().get_first_node_in_group("building_placer")

	return _placer
