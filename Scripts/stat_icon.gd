extends Control

# ============================================================
# ICONO DE ESTADISTICA (CASA / PERSONA / TIENDA)
# ============================================================
# Dibuja un icono vectorial simple a la izquierda y muestra un
# numero a la derecha. No usa imagenes: se dibuja en tiempo de
# ejecucion, asi que se mantiene nitido a cualquier tamano y no
# requiere importar archivos.

enum Shape { HOUSE, PERSON, SHOP }

# Ancho del cuadro del icono y separacion hasta el numero
const ICON_SIZE: float = 34.0  # lado del icono en pixeles
const GAP: float = 8.0


# Cual de los tres iconos se dibuja
var shape: int = Shape.HOUSE

# Color de las formas y color de los recortes (puerta, franjas)
var icon_color: Color = Color(1, 1, 1)
var bg_color: Color = Color(0.12, 0.09, 0.06)

var _count_label: Label = null


func _init(p_shape: int = Shape.HOUSE, p_color: Color = Color(1, 1, 1)) -> void:
	shape = p_shape
	icon_color = p_color


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(ICON_SIZE + GAP + 44.0, ICON_SIZE)
	resized.connect(queue_redraw)
	_ensure_label()


# Devuelve la etiqueta del numero para ir actualizandola
func set_count_label() -> Label:
	_ensure_label()
	return _count_label


func _ensure_label() -> void:
	if _count_label != null:
		return

	_count_label = Label.new()
	_count_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_count_label.add_theme_font_size_override("font_size", 20)
	_count_label.add_theme_color_override("font_color", Color(1.0, 0.97, 0.92))
	_count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_count_label.position = Vector2(ICON_SIZE + GAP, 0.0)
	add_child(_count_label)


func _draw() -> void:
	var o := Vector2(0.0, (size.y - ICON_SIZE) * 0.5)

	match shape:
		Shape.HOUSE:
			_draw_house(o)
		Shape.PERSON:
			_draw_person(o)
		Shape.SHOP:
			_draw_store(o)


# Casa: techo triangular, cuerpo rectangular y puerta
func _draw_house(o: Vector2) -> void:
	var s: float = ICON_SIZE

	draw_colored_polygon(PackedVector2Array([
		o + Vector2(0.02 * s, 0.48 * s),
		o + Vector2(0.50 * s, 0.06 * s),
		o + Vector2(0.98 * s, 0.48 * s),
	]), icon_color)

	draw_rect(Rect2(o + Vector2(0.16 * s, 0.46 * s), Vector2(0.68 * s, 0.50 * s)), icon_color)
	draw_rect(Rect2(o + Vector2(0.42 * s, 0.68 * s), Vector2(0.16 * s, 0.28 * s)), bg_color)


# Persona: cabeza redonda y torso
func _draw_person(o: Vector2) -> void:
	var s: float = ICON_SIZE

	draw_circle(o + Vector2(0.50 * s, 0.28 * s), 0.19 * s, icon_color)

	draw_colored_polygon(PackedVector2Array([
		o + Vector2(0.16 * s, 0.98 * s),
		o + Vector2(0.22 * s, 0.58 * s),
		o + Vector2(0.50 * s, 0.50 * s),
		o + Vector2(0.78 * s, 0.58 * s),
		o + Vector2(0.84 * s, 0.98 * s),
	]), icon_color)


# Tienda: toldo con franjas, cuerpo y puerta
func _draw_store(o: Vector2) -> void:
	var s: float = ICON_SIZE

	draw_rect(Rect2(o + Vector2(0.16 * s, 0.36 * s), Vector2(0.68 * s, 0.60 * s)), icon_color)
	draw_rect(Rect2(o + Vector2(0.06 * s, 0.22 * s), Vector2(0.88 * s, 0.16 * s)), icon_color)

	# Franjas del toldo
	draw_rect(Rect2(o + Vector2(0.22 * s, 0.22 * s), Vector2(0.10 * s, 0.16 * s)), bg_color)
	draw_rect(Rect2(o + Vector2(0.46 * s, 0.22 * s), Vector2(0.10 * s, 0.16 * s)), bg_color)
	draw_rect(Rect2(o + Vector2(0.70 * s, 0.22 * s), Vector2(0.10 * s, 0.16 * s)), bg_color)

	# Puerta
	draw_rect(Rect2(o + Vector2(0.42 * s, 0.66 * s), Vector2(0.16 * s, 0.30 * s)), bg_color)
