extends Control

# ============================================================
# PANTALLA DE INICIO
# ============================================================
# Nueva partida: pide el nombre de la ciudad y entra al gameplay
# (el backend crea la partida al primer guardado).
# Cargar partida: pide el ID y trae del backend la ciudad guardada.
#
# Los datos viajan por DatabaseManager (autoload), unica puerta al
# backend Node.js + PostgreSQL de res://Backend.

const GAME_SCENE: String = "res://Scenes/Game.tscn"
const DEFAULT_CITY_NAME: String = "Mi Ciudad"
const NAME_MAX_LENGTH: int = 40

@onready var _new_button: Button = $Center/Menu/NewGameButton
@onready var _load_button: Button = $Center/Menu/LoadGameButton
@onready var _quit_button: Button = $Center/Menu/QuitButton
@onready var _status: Label = $Center/Menu/Status

@onready var _name_dialog: Control = $NameDialog
@onready var _name_edit: LineEdit = $NameDialog/Center/Panel/Box/NameEdit
@onready var _name_error: Label = $NameDialog/Center/Panel/Box/NameError
@onready var _name_accept: Button = $NameDialog/Center/Panel/Box/Buttons/Accept
@onready var _name_cancel: Button = $NameDialog/Center/Panel/Box/Buttons/Cancel

@onready var _load_dialog: Control = $LoadDialog
@onready var _id_edit: LineEdit = $LoadDialog/Center/Panel/Box/IdEdit
@onready var _load_error: Label = $LoadDialog/Center/Panel/Box/LoadError
@onready var _load_accept: Button = $LoadDialog/Center/Panel/Box/Buttons/Accept
@onready var _load_cancel: Button = $LoadDialog/Center/Panel/Box/Buttons/Cancel

# True mientras el backend responde a la carga
var _busy: bool = false


func _ready() -> void:
	_new_button.pressed.connect(_open_name_dialog)
	_load_button.pressed.connect(_open_load_dialog)
	_quit_button.pressed.connect(_on_quit_pressed)

	_name_accept.pressed.connect(_confirm_new_game)
	_name_cancel.pressed.connect(_close_name_dialog)
	_name_edit.text_submitted.connect(_on_name_submitted)

	_load_accept.pressed.connect(_confirm_load)
	_load_cancel.pressed.connect(_close_load_dialog)
	_id_edit.text_submitted.connect(_on_id_submitted)

	_name_dialog.visible = false
	_load_dialog.visible = false
	_name_error.text = ""
	_load_error.text = ""
	_status.text = ""

	var db := _database()

	if db != null and not db.load_finished.is_connected(_on_load_finished):
		db.load_finished.connect(_on_load_finished)

	# Para que se pueda entrar con Enter sin usar el raton
	_new_button.grab_focus()


# Autoload de partidas (res://Scripts/database_manager.gd)
func _database() -> Node:

	return get_node_or_null("/root/DatabaseManager")


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return

	if _name_dialog.visible:
		_close_name_dialog()
	elif _load_dialog.visible:
		_close_load_dialog()
	else:
		get_tree().quit()


# ============================================================
# NUEVA PARTIDA
# ============================================================

func _open_name_dialog() -> void:
	if _busy:
		return

	_name_error.text = ""
	_name_edit.text = ""
	_name_dialog.visible = true
	_name_edit.grab_focus()


func _close_name_dialog() -> void:
	_name_dialog.visible = false
	_new_button.grab_focus()


func _on_name_submitted(_text: String) -> void:
	_confirm_new_game()


func _confirm_new_game() -> void:
	var city_name: String = _name_edit.text.strip_edges()

	if city_name.is_empty():
		_name_error.text = "Escribe un nombre para tu ciudad."
		return

	if city_name.length() > NAME_MAX_LENGTH:
		city_name = city_name.substr(0, NAME_MAX_LENGTH)

	# Partida nueva: el backend asignara el ID en el primer guardado.
	var db := _database()

	if db != null:
		db.start_new_city(city_name)

	Economy.reset()

	_close_name_dialog()
	get_tree().change_scene_to_file(GAME_SCENE)


# ============================================================
# CARGAR PARTIDA
# ============================================================

func _open_load_dialog() -> void:
	if _busy:
		return

	_load_error.text = ""
	_id_edit.text = ""
	_load_dialog.visible = true
	_id_edit.grab_focus()


func _close_load_dialog() -> void:
	if _busy:
		return

	_load_dialog.visible = false
	_load_button.grab_focus()


func _on_id_submitted(_text: String) -> void:
	_confirm_load()


func _confirm_load() -> void:
	if _busy:
		return

	var text: String = _id_edit.text.strip_edges()

	if not text.is_valid_int():
		_load_error.text = "El ID debe ser un numero. Ejemplo: 3"
		return

	var id: int = int(text)

	if id < 1:
		_load_error.text = "El ID debe ser mayor que 0."
		return

	var db := _database()

	if db == null:
		_load_error.text = "El administrador de partidas no esta disponible."
		return

	_busy = true
	_set_buttons_enabled(false)
	_load_error.text = ""
	_status.text = "Cargando partida %d..." % id

	db.load_city(id)


func _on_load_finished(success: bool, message: String) -> void:
	_busy = false
	_set_buttons_enabled(true)

	if not success:
		_status.text = ""
		_load_error.text = message
		return

	_status.text = message

	# La economia arranca limpia: game.gd aplica el dinero guardado.
	Economy.reset()

	_close_load_dialog()
	get_tree().change_scene_to_file(GAME_SCENE)


# ============================================================
# SALIR
# ============================================================

func _on_quit_pressed() -> void:
	get_tree().quit()


func _set_buttons_enabled(enabled: bool) -> void:
	_new_button.disabled = not enabled
	_load_button.disabled = not enabled
	_quit_button.disabled = not enabled
	_load_accept.disabled = not enabled
	_load_cancel.disabled = not enabled
