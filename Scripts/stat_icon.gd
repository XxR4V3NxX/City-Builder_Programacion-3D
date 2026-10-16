extends Control

# ============================================================
# ICONOS DIBUJADOS (ESTADISTICAS Y MODOS)
# ============================================================
# Dibuja iconos planos de dos tonos: una forma principal y un
# acento (techo, toldo, moneda, mango...), siguiendo la hoja de
# iconos del proyecto (silueta + naranja de la UI).
#
# Se dibujan en tiempo de ejecucion, asi que se mantienen nitidos
# a cualquier tamano y no requieren importar imagenes.
#
# Formas de la fila de estadisticas: casa, persona, tienda.
# Formas de la barra de modos: martillo, vender, mover.

enum Shape { HOUSE, PERSON, SHOP, HAMMER, SELL, MOVE }

# Separacion entre el icono y el numero, y ancho reservado al numero
const GAP: float = 8.0
const LABEL_WIDTH: float = 44.0


# Cual de los iconos se dibuja
var shape: int = Shape.HOUSE

# Lado del icono en pixeles
var icon_size: float = 34.0

# Forma principal, color de acento y color de los recortes
# (escaparate, puerta, franjas del toldo)
var icon_color: Color = Color(1.0, 0.96, 0.90)
var accent_color: Color = Color(0.93, 0.52, 0.15)
var bg_color: Color = Color(0.12, 0.09, 0.06)

var _count_label: Label = null


func _init(
	p_shape: int = Shape.HOUSE,
	p_color: Color = Color(1.0, 0.96, 0.90),
	p_accent: Color = Color(0.93, 0.52, 0.15),
	p_size: float = 34.0
) -> void:
	shape = p_shape
	icon_color = p_color
	accent_color = p_accent
	icon_size = p_size


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(icon_size, icon_size)
	resized.connect(queue_redraw)


# Crea la etiqueta del numero y reserva su espacio a la derecha.
# Solo se usa en la fila de estadisticas.
func set_count_label() -> Label:
	_ensure_label()
	custom_minimum_size = Vector2(icon_size + GAP + LABEL_WIDTH, icon_size)
	return _count_label


func _ensure_label() -> void:
	if _count_label != null:
		return

	_count_label = Label.new()
	_count_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_count_label.add_theme_font_size_override("font_size", 20)
	_count_label.add_theme_color_override("font_color", Color(1.0, 0.97, 0.92))
	_count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_count_label.position = Vector2(icon_size + GAP, 0.0)
	add_child(_count_label)


# ============================================================
# DIBUJO
# ============================================================

func _draw() -> void:
	var o := Vector2(0.0, (size.y - icon_size) * 0.5)

	match shape:
		Shape.HOUSE:
			_draw_house(o)
		Shape.PERSON:
			_draw_person(o)
		Shape.SHOP:
			_draw_shop(o)
		Shape.HAMMER:
			_draw_hammer(o)
		Shape.SELL:
			_draw_sell(o)
		Shape.MOVE:
			_draw_move(o)


# Punto en coordenadas relativas al icono (0..1 de su lado)
func _p(o: Vector2, x: float, y: float) -> Vector2:
	return o + Vector2(x, y) * icon_size


# Casa: chimenea, techo de dos aguas, cuerpo y puerta
func _draw_house(o: Vector2) -> void:
	var s: float = icon_size

	# Chimenea (detras del techo)
	draw_rect(Rect2(o + Vector2(0.70 * s, 0.14 * s), Vector2(0.12 * s, 0.22 * s)), accent_color)

	# Techo
	draw_colored_polygon(PackedVector2Array([
		_p(o, 0.50, 0.04),
		_p(o, 0.98, 0.52),
		_p(o, 0.02, 0.52),
	]), accent_color)

	# Cuerpo
	draw_rect(Rect2(o + Vector2(0.20 * s, 0.46 * s), Vector2(0.60 * s, 0.50 * s)), icon_color)

	# Puerta
	draw_rect(Rect2(o + Vector2(0.42 * s, 0.70 * s), Vector2(0.16 * s, 0.26 * s)), accent_color)


# Persona: cabeza redonda y torso con hombros redondeados
func _draw_person(o: Vector2) -> void:
	var s: float = icon_size

	var half: float = 0.30
	var dome_top: float = 0.58
	var bottom: float = 0.96
	var center_y: float = dome_top + half * 0.85

	# Torso (acento): domo superior y base plana
	var torso := PackedVector2Array()

	for i in range(17):
		var a: float = PI + PI * float(i) / 16.0
		torso.append(o + Vector2(
			0.50 + cos(a) * half,
			center_y + sin(a) * half * 0.85
		) * s)

	torso.append(o + Vector2(0.50 + half, bottom) * s)
	torso.append(o + Vector2(0.50 - half, bottom) * s)

	draw_colored_polygon(torso, accent_color)

	# Cabeza
	draw_circle(o + Vector2(0.50 * s, 0.30 * s), 0.20 * s, icon_color)


# Tienda: cuerpo, escaparate, puerta y toldo con ondas
func _draw_shop(o: Vector2) -> void:
	var s: float = icon_size

	# Cuerpo
	draw_rect(Rect2(o + Vector2(0.16 * s, 0.40 * s), Vector2(0.68 * s, 0.56 * s)), icon_color)

	# Escaparate (recorte oscuro)
	draw_rect(Rect2(o + Vector2(0.24 * s, 0.62 * s), Vector2(0.24 * s, 0.18 * s)), bg_color)

	# Puerta
	draw_rect(Rect2(o + Vector2(0.58 * s, 0.66 * s), Vector2(0.18 * s, 0.30 * s)), accent_color)

	# Toldo: barra y ondas colgando
	draw_rect(Rect2(o + Vector2(0.08 * s, 0.30 * s), Vector2(0.84 * s, 0.16 * s)), accent_color)

	for i in range(3):
		draw_circle(
			o + Vector2((0.215 + 0.285 * float(i)) * s, 0.46 * s),
			0.105 * s,
			accent_color
		)


# Martillo (Construir): mango diagonal y cabeza girada
func _draw_hammer(o: Vector2) -> void:
	var s: float = icon_size

	# Mango
	draw_line(_p(o, 0.18, 0.90), _p(o, 0.68, 0.40), accent_color, 0.14 * s, true)

	# Cabeza: rectangulo girado en la punta del mango
	var dir := Vector2(0.42, -0.42).normalized()
	var perp := Vector2(-dir.y, dir.x)
	var center := _p(o, 0.70, 0.32)
	var long: float = 0.24 * s
	var thick: float = 0.11 * s

	draw_colored_polygon(PackedVector2Array([
		center + perp * long + dir * thick,
		center + perp * long - dir * thick,
		center - perp * long - dir * thick,
		center - perp * long + dir * thick,
	]), icon_color)


# Vender: casa demolida con escombros y moneda
func _draw_sell(o: Vector2) -> void:
	var s: float = icon_size

	# Casa (silueta)
	draw_colored_polygon(PackedVector2Array([
		_p(o, 0.40, 0.08),
		_p(o, 0.76, 0.46),
		_p(o, 0.04, 0.46),
	]), icon_color)

	draw_rect(Rect2(o + Vector2(0.14 * s, 0.42 * s), Vector2(0.52 * s, 0.32 * s)), icon_color)

	# Escombros
	draw_rect(Rect2(o + Vector2(0.10 * s, 0.80 * s), Vector2(0.10 * s, 0.10 * s)), icon_color)
	draw_rect(Rect2(o + Vector2(0.26 * s, 0.84 * s), Vector2(0.08 * s, 0.08 * s)), icon_color)

	# Moneda con el signo $
	var center := o + Vector2(0.68 * s, 0.68 * s)
	var radius: float = 0.26 * s

	draw_circle(center, radius, accent_color)
	_draw_coin_sign(center, radius)


# Signo "$" centrado dentro de la moneda
func _draw_coin_sign(center: Vector2, radius: float) -> void:
	var font := ThemeDB.fallback_font

	if font == null:
		return

	var font_size: int = int(maxf(radius * 1.7, 8.0))
	var width: float = font.get_string_size("$", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var ascent: float = font.get_ascent(font_size)
	var descent: float = font.get_descent(font_size)

	draw_string(
		font,
		center + Vector2(-width * 0.5, (ascent - descent) * 0.5),
		"$",
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		icon_color
	)


# Mover: cuatro flechas desde el centro
func _draw_move(o: Vector2) -> void:
	var s: float = icon_size

	# Cruz central
	draw_rect(Rect2(o + Vector2(0.14 * s, 0.42 * s), Vector2(0.72 * s, 0.16 * s)), icon_color)
	draw_rect(Rect2(o + Vector2(0.42 * s, 0.14 * s), Vector2(0.16 * s, 0.72 * s)), icon_color)

	# Puntas de flecha
	draw_colored_polygon(PackedVector2Array([
		_p(o, 0.50, 0.02), _p(o, 0.70, 0.26), _p(o, 0.30, 0.26),
	]), icon_color)
	draw_colored_polygon(PackedVector2Array([
		_p(o, 0.50, 0.98), _p(o, 0.70, 0.74), _p(o, 0.30, 0.74),
	]), icon_color)
	draw_colored_polygon(PackedVector2Array([
		_p(o, 0.02, 0.50), _p(o, 0.26, 0.30), _p(o, 0.26, 0.70),
	]), icon_color)
	draw_colored_polygon(PackedVector2Array([
		_p(o, 0.98, 0.50), _p(o, 0.74, 0.30), _p(o, 0.74, 0.70),
	]), icon_color)
