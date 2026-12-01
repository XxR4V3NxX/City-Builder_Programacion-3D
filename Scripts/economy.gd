extends Node

# ============================================================
# ECONOMIA (AUTOLOAD)
# ============================================================
# Presupuesto compartido del juego. El dinero solo se modifica
# por aqui, y cualquier sistema interesado escucha money_changed.

enum IncomeSource { PASSIVE, COMMERCIAL }  # NUEVO

signal money_changed(value: int)
signal income_registered(source: IncomeSource, amount: int)  # NUEVO


# Dinero disponible al empezar la partida
@export var starting_money: int = 1000

# Dinero que genera cada edificio colocado, por segundo
@export var income_per_building: float = 2.0


var money: int = 0

# NUEVO: ingresos separados por origen (Regla 5)
var passive_income_total: int = 0
var commercial_income_total: int = 0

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

	add_income(earned, IncomeSource.PASSIVE)  # CAMBIO: antes era add(earned)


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


# NUEVO: ingreso con origen. Suma al dinero y registra el origen por separado.
func add_income(amount: int, source: IncomeSource) -> void:

	if amount == 0:
		return

	money += amount

	match source:
		IncomeSource.PASSIVE:
			passive_income_total += amount
		IncomeSource.COMMERCIAL:
			commercial_income_total += amount

	income_registered.emit(source, amount)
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
	passive_income_total = 0       # NUEVO
	commercial_income_total = 0    # NUEVO
	money_changed.emit(money)


# Fija el dinero a un valor guardado (partida cargada del backend).
func load_money(value: int) -> void:

	reset()

	if value < 0:
		return

	money = value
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

	if not buildings is Dictionary:
		return 0

	# Solo cuentan las celdas productivas (viviendas y tiendas).
	# Las carreteras ocupan celda pero no generan ingreso pasivo.
	var cells: int = 0

	for cell in buildings:

		var entry = buildings[cell]

		# Formato actual: cada celda guarda un Node3D con metadatos
		# (category, level, cost). Las carreteras ocupan celda pero no
		# generan ingreso pasivo.
		if entry is Node:
			if str(entry.get_meta("category", "")) == "road":
				continue
		elif entry is Dictionary and str(entry.get("type", "")) == "road":
			continue

		cells += 1

	return cells
