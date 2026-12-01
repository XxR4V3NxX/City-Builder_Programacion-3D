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

# Muestra la fila de estadisticas (casas / habitantes / tiendas).
@export var show_debug: bool = true

# Iconos dibujados en tiempo de ejecucion y colores de la fila
const StatIcon = preload("res://Scripts/stat_icon.gd")
const STATS_BG: Color = Color(0.93, 0.52, 0.15)
const STATS_TEXT: Color = Color(0.18, 0.08, 0.02)

# Estilo de los iconos: forma clara + acento naranja (hoja de iconos)
const STATS_ICON: Color = Color(1.0, 0.96, 0.90)
const STATS_ACCENT: Color = Color(0.93, 0.52, 0.15)

var _network := RoadNetwork.new()
var _residents: Array[CityResident] = []
var _next_id: int = 0
var _tick_acc: float = 0.0

# Etiquetas de la fila de estadisticas (casas, habitantes, tiendas)
var _stat_house_label: Label = null
var _stat_people_label: Label = null
var _stat_store_label: Label = null

# Panel que contiene la fila, para poder colocarlo junto al dinero
var _stats_panel: PanelContainer = null

# Contadores internos (no afectan a la simulacion)
var _trips_started: int = 0
var _purchases: int = 0

# Diagnostico crudo de la ultima lectura de la ciudad
var _raw_status: String = "sin lectura"
var _last_logged: String = ""


func _ready() -> void:

	_create_stats_hud()

	# El panel de dinero aun no tiene tamano en _ready: colocar la fila
	# cuando el layout ya este resuelto.
	call_deferred("_reposition_stats_panel")


# Numero de habitantes de la ciudad (lo usa el guardado).
func get_population() -> int:

	return _residents.size()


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

	_update_stats(city)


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
# ESTADISTICAS EN PANTALLA (ICONOS)
# ============================================================
# Muestra solo lo esencial: casas, habitantes y tiendas, cada uno
# con un icono dibujado y su numero. Los contadores internos de la
# simulacion (viajes, compras) ya no se muestran.

func _create_stats_hud() -> void:

	if not show_debug:
		return

	var layer := CanvasLayer.new()
	layer.name = "ActivityStats"
	layer.layer = 1
	add_child(layer)

	_stats_panel = PanelContainer.new()
	_stats_panel.add_theme_stylebox_override("panel", _stats_panel_style())
	layer.add_child(_stats_panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	_stats_panel.add_child(row)

	var house := StatIcon.new(StatIcon.Shape.HOUSE, STATS_ICON, STATS_ACCENT)
	row.add_child(house)
	_stat_house_label = house.set_count_label()

	var person := StatIcon.new(StatIcon.Shape.PERSON, STATS_ICON, STATS_ACCENT)
	row.add_child(person)
	_stat_people_label = person.set_count_label()

	var store := StatIcon.new(StatIcon.Shape.SHOP, STATS_ICON, STATS_ACCENT)
	row.add_child(store)
	_stat_store_label = store.set_count_label()


# Coloca la fila de estadisticas justo a la derecha del panel de dinero.
# Se vuelve a llamar en cada tick porque el panel de dinero cambia de
# ancho (por ejemplo al mostrar "sin fondos").
func _reposition_stats_panel() -> void:

	if _stats_panel == null:
		return

	var money_panel := get_node_or_null("../UI/MoneyPanel")

	if money_panel is Control:
		var rect: Rect2 = (money_panel as Control).get_global_rect()
		_stats_panel.position = Vector2(
			rect.position.x + rect.size.x + 12.0,
			rect.position.y
		)
	else:
		_stats_panel.position = Vector2(16.0, 84.0)


func _stats_panel_style() -> StyleBoxFlat:

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.09, 0.06, 0.86)
	style.border_color = STATS_BG
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0

	return style


# Actualiza los tres numeros. Se llama en cada tick de simulacion.
func _update_stats(city: Dictionary) -> void:

	if _stat_house_label != null:
		_stat_house_label.text = str(city["houses"].size())

	if _stat_people_label != null:
		_stat_people_label.text = str(_residents.size())

	if _stat_store_label != null:
		_stat_store_label.text = str(city["stores"].size())

	# Mantener la fila pegada a la derecha del dinero aunque cambie de ancho
	_reposition_stats_panel()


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
