extends Node

# ============================================================
# ACTIVIDAD DE LA CIUDAD
# ============================================================
# Habitantes, viajes y compras. Genera el ingreso comercial
# (Economy.add_income con fuente COMMERCIAL); el ingreso pasivo por
# edificio lo maneja economy.gd. Los autos son solo visuales.

@export var building_placer: Node
@export var car_scenes: Array[PackedScene] = []

# Parametros de diseño (valores iniciales sugeridos)
@export var waiting_time: float = 20.0      # Espera en casa (s)
@export var travel_speed: float = 5.0       # Unidades de mapa por segundo
@export var min_shopping_time: float = 2.0  # Tiempo minimo de compra (s)
@export var purchase_value: int = 10        # $ por compra completada
@export var update_interval: float = 1.0    # Tick de actividad (s)

# Conversion de celda a mundo. AJUSTAR para que coincida con BuildingPlacer.
@export var cell_size: float = 2.0
@export var cell_origin: Vector3 = Vector3.ZERO

# Correccion de orientacion del modelo de auto (grados). 0 si el frente
# del modelo apunta hacia -Z; 180 si mira al reves.
@export var car_face_offset_deg: float = 0.0

# Panel de depuracion: muestra el estado interno de la simulacion en pantalla.
@export var show_debug: bool = true

var _network := RoadNetwork.new()
var _residents: Array[CityResident] = []
var _next_id: int = 0
var _tick_acc: float = 0.0

# Contadores de depuracion (no afectan a la simulacion)
var _debug_label: Label = null
var _trips_started: int = 0
var _purchases: int = 0

# Diagnostico crudo de la ultima lectura de la ciudad
var _raw_status: String = "sin lectura"
var _last_logged: String = ""


func _ready() -> void:

	_create_debug_overlay()


func _process(delta: float) -> void:

	# La logica se actualiza cada update_interval segundos
	_tick_acc += delta

	while _tick_acc >= update_interval:
		_tick_acc -= update_interval
		_tick(update_interval)

	# Los autos se mueven suavemente cada frame (solo visual)
	_update_cars()


# ============================================================
# TICK DE ACTIVIDAD
# ============================================================

func _tick(dt: float) -> void:

	var city := _read_city()

	_network.set_roads(city["roads"])
	_sync_residents(city["houses"])

	for r in _residents:
		_update_resident(r, dt, city["stores"])

	_update_debug(city)


# Lee del BuildingPlacer las viviendas, tiendas y caminos
func _read_city() -> Dictionary:

	var result := {"houses": {}, "stores": [], "roads": []}

	# Resolver el placer de forma robusta: la referencia exportada puede
	# haber quedado sin asignar en la escena.
	var placer: Node = building_placer

	if placer == null:
		placer = get_node_or_null("../BuildingPlacer")

	if placer == null:
		_raw_status = "Placer: NO ENCONTRADO"
		return result

	var buildings = placer.get("buildings")

	if not buildings is Dictionary:
		_raw_status = "Placer OK | buildings no es Dictionary"
		return result

	var first := "vacio"
	var unknown: int = 0

	for cell in buildings:

		# Formato actual: cada celda guarda un Node3D con metadatos
		# puestos por el BuildingPlacer (category, level, cost, cell).
		var entry = buildings[cell]

		var btype := ""
		var blevel := 0

		if entry is Node:
			btype = _type_from_category(str(entry.get_meta("category", "")))
			blevel = int(entry.get_meta("level", 0))
		elif entry is Dictionary:
			# Compatibilidad con celdas del formato viejo
			# {"node": Node3D, "type": String, "level": int}
			btype = str(entry.get("type", ""))
			blevel = int(entry.get("level", 0))

		if first == "vacio":
			first = "tipo='%s' nivel=%d" % [btype, blevel]

		match btype:
			"house":
				result["houses"][cell] = blevel
			"store":
				result["stores"].append({"id": "%d,%d" % [cell.x, cell.y], "cell": cell})
			"road":
				result["roads"].append(cell)
			_:
				unknown += 1

	_raw_status = "Placer OK | celdas=%d | casa=%d tienda=%d calle=%d | otra=%d | 1a: %s" % [
		buildings.size(),
		result["houses"].size(),
		result["stores"].size(),
		result["roads"].size(),
		unknown,
		first,
	]

	return result


# Traduce la categoria del catalogo ("residence"/"shop"/"road") al
# vocabulario interno de la simulacion ("house"/"store"/"road").
func _type_from_category(category: String) -> String:

	match category:
		"residence":
			return "house"
		"shop":
			return "store"
		"road":
			return "road"

	return category


# ============================================================
# DEPURACION EN PANTALLA
# ============================================================

func _create_debug_overlay() -> void:

	if not show_debug:
		return

	var layer := CanvasLayer.new()
	layer.name = "ActivityDebug"
	layer.layer = 1
	add_child(layer)

	var panel := PanelContainer.new()
	panel.position = Vector2(16.0, 66.0)
	layer.add_child(panel)

	_debug_label = Label.new()
	_debug_label.add_theme_font_size_override("font_size", 14)
	panel.add_child(_debug_label)

	_debug_label.text = "Actividad: sin datos"


func _update_debug(city: Dictionary) -> void:

	if _debug_label == null:
		return

	_debug_label.text = "Casas: %d   Tiendas: %d   Carreteras: %d\nHabitantes: %d   Viajes: %d   Compras: %d\nIngreso comercial: %s\n[%s]" % [
		city["houses"].size(),
		city["stores"].size(),
		city["roads"].size(),
		_residents.size(),
		_trips_started,
		_purchases,
		Economy.format(Economy.commercial_income_total),
		_raw_status,
	]

	# Tambien a la consola, para poder leerlo sin captura de pantalla.
	# Solo cuando cambia, para no llenar la salida cada segundo.
	var line := _debug_label.text.replace("\n", " | ")

	if line != _last_logged:
		_last_logged = line
		print("[CityActivity] ", line)


# Un habitante por cada nivel de vivienda (Regla 1)
func _sync_residents(houses: Dictionary) -> void:

	var kept: Array[CityResident] = []
	var count := {}

	# Conservar habitantes que aun tienen vivienda, quitar los que sobran
	for r in _residents:

		var level: int = houses.get(r.house_cell, 0)
		var n: int = count.get(r.house_cell, 0)

		if n < level:
			count[r.house_cell] = n + 1
			kept.append(r)
		else:
			_free_car(r)

	_residents = kept

	# Crear los habitantes que faltan
	for cell in houses:

		var n: int = count.get(cell, 0)

		for i in range(n, int(houses[cell])):
			_residents.append(CityResident.new(_next_id, cell, randf_range(0.0, waiting_time)))
			_next_id += 1


func _update_resident(r: CityResident, dt: float, stores: Array) -> void:

	match r.state:

		CityResident.State.AT_HOME:
			r.timer -= dt
			if r.timer <= 0.0:
				_try_start_trip(r, stores)

		CityResident.State.TO_STORE, CityResident.State.RETURNING:
			r.elapsed += dt
			if r.elapsed < r.travel_time:
				return

			# Llego al destino
			_free_car(r)

			if r.state == CityResident.State.TO_STORE:
				r.state = CityResident.State.SHOPPING
				r.timer = min_shopping_time
			else:
				r.state = CityResident.State.AT_HOME
				r.timer = waiting_time

		CityResident.State.SHOPPING:
			r.timer -= dt
			if r.timer <= 0.0:
				_complete_purchase(r)


# Reglas para escoger destino: usa la red de caminos
func _try_start_trip(r: CityResident, stores: Array) -> void:

	var trip := _network.find_closest_store(r.house_cell, stores)

	if trip.is_empty():
		r.timer = waiting_time  # Sin tiendas accesibles: volver a comprobar luego
		return

	r.store_id = trip["store_id"]
	r.path = trip["path"]
	_start_travel(r, CityResident.State.TO_STORE)


# Una compra completada: genera ingreso comercial y regresa a casa
func _complete_purchase(r: CityResident) -> void:

	Economy.add_income(purchase_value, Economy.IncomeSource.COMMERCIAL)
	_purchases += 1

	r.path.reverse()
	_start_travel(r, CityResident.State.RETURNING)


func _start_travel(r: CityResident, new_state: CityResident.State) -> void:

	r.state = new_state
	r.elapsed = 0.0

	var distance := float(r.path.size() - 1) * cell_size
	r.travel_time = maxf(distance / travel_speed, 0.1)

	_trips_started += 1
	_spawn_car(r)


# ============================================================
# VISUAL (no afecta al dinero)
# ============================================================

func _spawn_car(r: CityResident) -> void:

	_free_car(r)

	if car_scenes.is_empty():
		return

	var scene: PackedScene = car_scenes[r.id % car_scenes.size()]
	r.car = scene.instantiate()
	add_child(r.car)


func _free_car(r: CityResident) -> void:

	if r.car != null:
		r.car.queue_free()
		r.car = null


# Mueve cada auto a lo largo de su ruta segun el progreso del viaje
func _update_cars() -> void:

	for r in _residents:

		if r.car == null:
			continue

		var t := clampf((r.elapsed + _tick_acc) / r.travel_time, 0.0, 1.0)
		var pos := _point_on_path(r.path, t)
		r.car.global_position = pos

		# Orientar el auto hacia su avance (solo visual). Si el modelo
		# mirara al reves, ajustar car_face_offset_deg a 180.
		var ahead := _point_on_path(r.path, minf(t + 0.05, 1.0))

		if pos.distance_to(ahead) > 0.01:
			r.car.look_at(ahead, Vector3.UP)
			r.car.rotate_y(deg_to_rad(car_face_offset_deg))


func _point_on_path(path: Array[Vector2i], t: float) -> Vector3:

	if path.is_empty():
		return cell_origin

	if path.size() == 1:
		return _cell_to_world(path[0])

	var f := t * float(path.size() - 1)
	var i := mini(int(f), path.size() - 2)
	var local := f - float(i)

	return _cell_to_world(path[i]).lerp(_cell_to_world(path[i + 1]), local)


func _cell_to_world(cell: Vector2i) -> Vector3:

	return cell_origin + Vector3(cell.x * cell_size, 0.0, cell.y * cell_size)
