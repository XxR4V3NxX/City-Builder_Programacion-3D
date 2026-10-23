extends Node3D

# ============================================================
# PARTIDA EN CURSO
# ============================================================
# Al entrar al gameplay aplica lo que dejo la pantalla de inicio:
#   - partida nueva: ciudad vacia con el dinero inicial
#   - partida cargada: dinero, edificios y nombre que devolvio el backend
#
# Los datos llegan por el autoload DatabaseManager
# (res://Scripts/database_manager.gd), que los guarda al terminar la
# peticion /city/load/:id.

@onready var placer: Node = $BuildingPlacer


func _ready() -> void:

	var db := _database()

	if db == null:
		return

	var pending: Dictionary = db.take_pending_load()

	if pending.is_empty():
		# Partida nueva: la economia ya viene reiniciada por el menu.
		return

	_apply_loaded_city(pending)


func _apply_loaded_city(pending: Dictionary) -> void:

	var city = pending.get("city", {})
	var buildings = pending.get("buildings", [])

	if city is Dictionary:
		Economy.load_money(int(city.get("money", Economy.money)))

	if buildings is Array and placer != null and placer.has_method("load_from_data"):
		placer.load_from_data(buildings)


# Autoload de partidas. Se busca por ruta para no depender del orden de
# carga de los singletons.
func _database() -> Node:

	return get_node_or_null("/root/DatabaseManager")
