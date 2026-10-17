class_name RoadAutotile
extends RefCounted

# ============================================================
# AUTO-ACOMODO DE CARRETERAS
# ============================================================
# Decide que pieza de carretera va en cada celda segun sus vecinos.
# Cada celda se describe con una mascara de 4 bits, uno por direccion:
#   N = 1 (y-1, arriba)   E = 2 (x+1, derecha)
#   S = 4 (y+1, abajo)    W = 8 (x-1, izquierda)
# Ejemplo: caminos al norte y al este -> mascara 1 | 2 = 3 (es un codo).
#
# Formato de roads: Dictionary Vector2i -> true (igual que RoadNetwork).

const BIT_N: int = 1
const BIT_E: int = 2
const BIT_S: int = 4
const BIT_W: int = 8

# Direcciones de vecinos. El orden coincide con los bits:
# DIRS[0] = N (bit 1), DIRS[1] = E (bit 2), DIRS[2] = S (bit 4), DIRS[3] = W (bit 8)
const DIRS = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

enum Kind { NONE, DEAD_END, STRAIGHT, CORNER, T, CROSS }


# ============================================================
# API PUBLICA
# ============================================================

# Devuelve la pieza que debe ir en una celda de camino.
# Resultado: {"kind": Kind, "rotation": int}
# rotation = pasos de 90° en sentido horario desde la orientacion base (0..3)
static func piece_for(cell: Vector2i, roads: Dictionary) -> Dictionary:

	return classify(mask_for(cell, roads))


# Celdas cuya pieza puede cambiar cuando cambia "cell":
# la propia celda y sus 4 vecinas.
static func affected_cells(cell: Vector2i) -> Array[Vector2i]:

	var out: Array[Vector2i] = [cell]

	for d in DIRS:
		out.append(cell + d)

	return out


# Grados de rotacion en Y para Godot correspondientes a "steps" pasos horarios.
# Asume que la celda (x, y) se dibuja en el mundo como (x, 0, y), por lo que
# el norte (y-1) es -Z. Ver nota en la documentacion si el mapa usa otra convencion.
static func rotation_degrees_y(steps: int) -> float:
	return -90.0 * steps


# ============================================================
# INTERNO
# ============================================================

# Construye la mascara de conexiones de una celda
static func mask_for(cell: Vector2i, roads: Dictionary) -> int:

	var mask: int = 0

	for i in range(DIRS.size()):
		if roads.has(cell + DIRS[i]):
			mask |= 1 << i

	return mask


# Busca que tipo de pieza y cuantas rotaciones producen exactamente esa mascara.
# Se prueba primero la orientacion 0, asi una recta nunca se marca como 2 rotaciones.
static func classify(mask: int) -> Dictionary:

	if mask == 0:
		return {"kind": Kind.NONE, "rotation": 0}

	for kind in [Kind.DEAD_END, Kind.STRAIGHT, Kind.CORNER, Kind.T, Kind.CROSS]:
		for steps in range(4):
			if _rotate(_base_mask(kind), steps) == mask:
				return {"kind": kind, "rotation": steps}

	return {"kind": Kind.NONE, "rotation": 0}


# Mascara de la pieza en su orientacion base (rotacion 0)
static func _base_mask(kind: Kind) -> int:

	match kind:
		Kind.DEAD_END:
			return BIT_N
		Kind.STRAIGHT:
			return BIT_N | BIT_S
		Kind.CORNER:
			return BIT_S | BIT_E
		Kind.T:
			return BIT_N | BIT_E | BIT_S
		Kind.CROSS:
			return BIT_N | BIT_E | BIT_S | BIT_W

	return 0


# Gira una mascara 90° en sentido horario, "steps" veces.
# El desplazamiento a la izquierda mueve cada bit al siguiente
# (N -> E -> S -> W) y el bit que sale por arriba (bit 8) vuelve a entrar
# por abajo (bit 1). El "& 15" mantiene solo los 4 bits.
static func _rotate(mask: int, steps: int) -> int:

	for _i in range(steps):
		mask = ((mask << 1) | (mask >> 3)) & 15

	return mask
