class_name CityResident
extends RefCounted

# ============================================================
# HABITANTE
# ============================================================
# Datos y estado de un habitante. La logica esta en CityActivity.

enum State { AT_HOME, TO_STORE, SHOPPING, RETURNING }

var id: int
var house_cell: Vector2i
var state: State = State.AT_HOME

var timer: float = 0.0            # Tiempo restante en espera o compra (s)
var store_id: String = ""         # Tienda destino actual
var path: Array[Vector2i] = []    # Celdas de camino del viaje actual
var travel_time: float = 0.0      # Duracion del viaje actual (s)
var elapsed: float = 0.0          # Tiempo transcurrido del viaje (s)

var car: Node3D = null            # Solo visual, nunca afecta al dinero


func _init(p_id: int, p_house: Vector2i, first_wait: float) -> void:

	id = p_id
	house_cell = p_house
	timer = first_wait  # Espera inicial aleatoria para no salir todos juntos
