extends Node

# ============================================================
# ADMINISTRADOR DE PARTIDAS (AUTOLOAD)
# ============================================================
# Unica puerta al backend Node.js + PostgreSQL (res://Backend).
# Guarda la partida en curso y la carga por id.
#
# Sesion en memoria:
#   city_id      0 = partida nueva (el backend asigna id al guardar)
#   city_name    nombre de la ciudad (lo pide la pantalla de inicio)
#   _pending_load  datos que game.gd aplica al entrar al gameplay
#
# Senales:
#   save_finished(success, city_id, message)
#   load_finished(success, message)

signal save_finished(success: bool, city_id: int, message: String)
signal load_finished(success: bool, message: String)

const BASE_URL: String = "http://127.0.0.1:3000"
const DEFAULT_CITY_NAME: String = "Mi Ciudad"

enum Request { NONE, SAVE, LOAD }

# Partida en curso
var city_id: int = 0
var city_name: String = ""

var _http: HTTPRequest = null
var _request: int = Request.NONE
var _quit_after_save: bool = false
var _pending_load: Dictionary = {}


# ============================================================
# INICIO
# ============================================================

func _ready() -> void:
	# El guardado se lanza desde el menu de pausa: la peticion HTTP debe
	# seguir avanzando aunque el arbol este en pausa.
	process_mode = Node.PROCESS_MODE_ALWAYS

	_http = HTTPRequest.new()
	_http.name = "HTTPRequest"
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)


# ============================================================
# SESION
# ============================================================

# Empieza una partida nueva con el nombre elegido en el menu.
func start_new_city(new_name: String) -> void:
	city_id = 0
	city_name = new_name.strip_edges()

	if city_name.is_empty():
		city_name = DEFAULT_CITY_NAME

	_pending_load.clear()


func get_city_name() -> String:
	if city_name.is_empty():
		return DEFAULT_CITY_NAME

	return city_name


# Datos cargados que aun se aplicaron a la escena de juego.
# OJO: los Dictionary en Godot son por referencia. Hay que devolver una
# COPIA, porque si se limpiara el original tambien se vaciaria lo devuelto
# y el gameplay recibiria un diccionario vacio.
func take_pending_load() -> Dictionary:
	var payload: Dictionary = _pending_load.duplicate(true)
	_pending_load = {}
	return payload


func is_busy() -> bool:
	return _request != Request.NONE


# ============================================================
# GUARDAR
# ============================================================
# Si la partida ya existe (city_id > 0) se sobreescribe; si no
# existe, el backend la crea y devuelve su id.
# quit_after: cierra el juego cuando el guardado termina bien.

func save_city(money: int, population: int, buildings: Array, quit_after: bool = false) -> void:
	if _request != Request.NONE:
		save_finished.emit(false, city_id, "Ya hay una operacion en curso.")
		return

	var data: Dictionary = {
		"name": get_city_name(),
		"money": maxi(money, 0),
		"population": maxi(population, 0),
		"buildings": buildings,
	}

	if city_id > 0:
		data["id"] = city_id

	_quit_after_save = quit_after
	_request = Request.SAVE

	var error: Error = _http.request(
		BASE_URL + "/city/save",
		["Content-Type: application/json"],
		HTTPClient.METHOD_POST,
		JSON.stringify(data)
	)

	if error != OK:
		_request = Request.NONE
		_quit_after_save = false
		save_finished.emit(false, city_id, "No se pudo enviar la solicitud al servidor.")


# ============================================================
# CARGAR
# ============================================================

func load_city(id: int) -> void:
	if _request != Request.NONE:
		load_finished.emit(false, "Ya hay una operacion en curso.")
		return

	if id < 1:
		load_finished.emit(false, "ID de partida invalido.")
		return

	_request = Request.LOAD

	var error: Error = _http.request(BASE_URL + "/city/load/" + str(id))

	if error != OK:
		_request = Request.NONE
		load_finished.emit(false, "No se pudo enviar la solicitud al servidor.")


# ============================================================
# RESPUESTAS DEL BACKEND
# ============================================================

func _on_request_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray
) -> void:
	var kind: int = _request
	_request = Request.NONE

	if kind == Request.NONE:
		return

	if result != HTTPRequest.RESULT_SUCCESS:
		var offline: String = "No se pudo conectar con el servidor (%s)." % BASE_URL

		if kind == Request.SAVE:
			_quit_after_save = false
			save_finished.emit(false, city_id, offline)
		else:
			load_finished.emit(false, offline)
		return

	var response = JSON.parse_string(body.get_string_from_utf8())

	if not response is Dictionary:
		_fail_request(kind, "Respuesta del servidor no valida.")
		return

	var ok: bool = response_code >= 200 and response_code < 300 \
		and bool(response.get("success", false))
	var message: String = str(response.get("message", ""))

	if kind == Request.SAVE:
		_finish_save(response, ok, message)
	else:
		_finish_load(response, ok, message)


func _fail_request(kind: int, message: String) -> void:
	if kind == Request.SAVE:
		_quit_after_save = false
		save_finished.emit(false, city_id, message)
	else:
		load_finished.emit(false, message)


func _finish_save(response: Dictionary, ok: bool, message: String) -> void:
	if not ok:
		_quit_after_save = false

		var error: String = message
		if error.is_empty():
			error = "No se pudo guardar la partida."

		save_finished.emit(false, city_id, error)
		return

	city_id = int(response.get("city_id", city_id))
	save_finished.emit(true, city_id, "Partida guardada (ID %d)." % city_id)

	if _quit_after_save:
		_quit_after_save = false
		get_tree().quit()


func _finish_load(response: Dictionary, ok: bool, message: String) -> void:
	if not ok:
		var error: String = message
		if error.is_empty():
			error = "No se pudo cargar la partida."

		load_finished.emit(false, error)
		return

	var city = response.get("city", {})
	var buildings = response.get("buildings", [])

	if city is Dictionary:
		city_id = int(city.get("id", 0))
		city_name = str(city.get("name", get_city_name()))
	else:
		city = {}

	if not buildings is Array:
		buildings = []

	_pending_load = {
		"city": city,
		"buildings": buildings,
	}

	load_finished.emit(true, "Partida %d cargada." % city_id)
