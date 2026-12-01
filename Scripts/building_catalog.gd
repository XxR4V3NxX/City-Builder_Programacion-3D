extends RefCounted


# ============================================================
# CATALOGO DE EDIFICIOS Y CARRETERAS
# ============================================================
# Fuente unica de verdad para la barra de construccion.
#
# Cada entrada define:
#   id        identificador unico
#   name      nombre mostrado en la barra
#   scene     ruta de la escena (.tscn)
#   cost      costo de compra
#   category  "residence", "shop" o "road"
#   level     nivel del edificio (1..6). 0 = sin niveles
#
# Los edificios residenciales forman una cadena de niveles: para
# construir el nivel N (N >= 2) debe existir al menos un edificio
# residencial de nivel N-1 ya colocado.

const CATEGORY_RESIDENCE: String = "residence"
const CATEGORY_SHOP: String = "shop"
const CATEGORY_ROAD: String = "road"


# Reembolso al vender o al reemplazar un edificio existente
const REFUND_ROAD: float = 1.0
const REFUND_BUILDING: float = 0.4


const BUILDINGS: Array = [
	{"id": "shop_a", "name": "Tienda", "scene": "res://Scenes/Buildings/Building_A2.tscn", "cost": 150, "category": CATEGORY_SHOP, "level": 0},
	{"id": "res_lvl1", "name": "Residencia LVL 1", "scene": "res://Scenes/Buildings/Building_B2.tscn", "cost": 150, "category": CATEGORY_RESIDENCE, "level": 1},
	{"id": "res_lvl2", "name": "Residencia LVL 2", "scene": "res://Scenes/Buildings/Building_C2.tscn", "cost": 300, "category": CATEGORY_RESIDENCE, "level": 2},
	{"id": "res_lvl3", "name": "Residencia LVL 3", "scene": "res://Scenes/Buildings/Building_D2.tscn", "cost": 450, "category": CATEGORY_RESIDENCE, "level": 3},
	{"id": "shop_b", "name": "Tienda B", "scene": "res://Scenes/Buildings/Building_E2.tscn", "cost": 450, "category": CATEGORY_SHOP, "level": 0},
	{"id": "res_lvl4", "name": "Residencia LVL 4", "scene": "res://Scenes/Buildings/Building_F2.tscn", "cost": 750, "category": CATEGORY_RESIDENCE, "level": 4},
	{"id": "res_lvl5", "name": "Residencia LVL 5", "scene": "res://Scenes/Buildings/Building_G2.tscn", "cost": 800, "category": CATEGORY_RESIDENCE, "level": 5},
	{"id": "res_lvl6", "name": "Residencia LVL 6", "scene": "res://Scenes/Buildings/Building_H2.tscn", "cost": 800, "category": CATEGORY_RESIDENCE, "level": 6},
	{"id": "road_straight", "name": "Carretera", "scene": "res://Scenes/Roads/Road_Straight.tscn", "cost": 50, "category": CATEGORY_ROAD, "level": 0},
	{"id": "road_split", "name": "Carretera", "scene": "res://Scenes/Roads/Road_Split.tscn", "cost": 50, "category": CATEGORY_ROAD, "level": 0, "auto": true},
	{"id": "road_crossing", "name": "Carretera camino", "scene": "res://Scenes/Roads/Road_Straight_Crossing.tscn", "cost": 50, "category": CATEGORY_ROAD, "level": 0},
	{"id": "road_junction", "name": "Carretera Conjuncion", "scene": "res://Scenes/Roads/Road_Junction.tscn", "cost": 50, "category": CATEGORY_ROAD, "level": 0, "auto": true},
	{"id": "road_corner", "name": "Carretera Esquina", "scene": "res://Scenes/Roads/Road_Corner.tscn", "cost": 51, "category": CATEGORY_ROAD, "level": 0, "auto": true},
]


# Lista completa de entradas disponibles en la barra
static func all() -> Array:
	return BUILDINGS


# Entrada a partir de la ruta de su escena ("" si no existe)
static func get_def(scene_path: String) -> Dictionary:
	for entry in BUILDINGS:
		if entry["scene"] == scene_path:
			return entry
	return {}


# Entrada a partir de su id ("" si no existe)
static func get_def_by_id(id: String) -> Dictionary:
	for entry in BUILDINGS:
		if entry["id"] == id:
			return entry
	return {}


# Nivel previo requerido para desbloquear este edificio.
# 0 significa que se puede construir desde el inicio.
static func required_level(category: String, level: int) -> int:
	if category == CATEGORY_RESIDENCE and level >= 2:
		return level - 1
	return 0


# Nombre del requisito para mostrar en la alerta ("" si no aplica)
static func requirement_label(category: String, level: int) -> String:
	var req: int = required_level(category, level)
	if req <= 0:
		return ""
	return "Residencia LVL %d" % req


# Reembolso justo al vender / reemplazar un elemento
static func refund_for(category: String, cost: int) -> int:
	var multiplier: float = REFUND_ROAD if category == CATEGORY_ROAD else REFUND_BUILDING
	return int(round(float(cost) * multiplier))
