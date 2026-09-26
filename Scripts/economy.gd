extends Node


# ============================================================
# ECONOMIA (AUTOLOAD)
# ============================================================
# Presupuesto compartido del juego. El dinero solo se modifica
# por aqui, y cualquier sistema interesado escucha money_changed.

signal money_changed(value: int)


# Dinero disponible al empezar la partida
@export var starting_money: int = 1000

# Dinero que genera cada edificio colocado, por segundo
@export var income_per_building: float = 2.0


var money: int = 0

# Acumulador de ingresos (para poder ganar fracciones de dinero)
var _income_fraction: float = 0.0


# ============================================================
# INICIO
# ============================================================

func _ready() -> void:

	reset()
	set_process(true)


func _process(delta: float) -> void:

	# Ingreso pasivo: una cantidad fija por cada celda ocupada
	var cells: int = _count_building_cells()

	if cells <= 0:
		return

	_income_fraction += income_per_building * cells * delta

	if _income_fraction < 1.0:
		return

	var earned: int = int(_income_fraction)
	_income_fraction -= float(earned)

	add(earned)


# ============================================================
# CONSULTAS
# ============================================================

func can_afford(cost: int) -> bool:

	return money >= cost


func format(value: int) -> String:

	return "$" + str(value)


# ============================================================
# CAMBIOS DE DINERO
# ============================================================

func add(amount: int) -> void:

	if amount == 0:
		return

	money += amount
	money_changed.emit(money)


func spend(amount: int) -> bool:

	# No gastar si no alcanza
	if amount > money:
		return false

	money -= amount
	money_changed.emit(money)

	return true


func reset() -> void:

	money = starting_money
	_income_fraction = 0.0
	money_changed.emit(money)


# ============================================================
# INTERNO
# ============================================================

func _count_building_cells() -> int:

	var tree := get_tree()

	if tree == null:
		return 0

	var world := tree.current_scene

	if world == null:
		return 0

	var placer := world.get_node_or_null("BuildingPlacer")

	if placer == null:
		return 0

	var buildings = placer.get("buildings")

	if buildings is Dictionary:
		return (buildings as Dictionary).size()

	return 0
