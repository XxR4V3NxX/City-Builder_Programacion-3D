extends Control

# ============================================================
# MENU DE PAUSA
# ============================================================
# Boton "Pausa" arriba a la derecha (junto al "?" de ayuda) y panel
# con: Reanudar, Guardar, Guardar y salir, Menu principal y Salir.
#
# El guardado pasa por DatabaseManager (autoload), la unica puerta
# al backend. Aqui solo se reunen los datos de la partida:
#   dinero      -> Economy
#   habitantes  -> CityActivity
#   edificios   -> BuildingPlacer.get_save_data()
#
# Teclas: P abre/cierra la pausa; ESC tambien la cierra mientras
# esta abierta (ESC libre se lo queda el BuildingPlacer).

const START_MENU_SCENE: String = "res://Scenes/StartMenu.tscn"

# Paleta naranja de la UI existente
const COLOR_PANEL: Color = Color(0.93, 0.52, 0.15)
const COLOR_BORDER: Color = Color(0.55, 0.25, 0.05)
const COLOR_TEXT: Color = Color(0.18, 0.08, 0.02)
const COLOR_HOVER: Color = Color(0.80, 0.42, 0.10)
const COLOR_PRESSED: Color = Color(0.70, 0.34, 0.07)
const COLOR_NEUTRAL: Color = Color(0.42, 0.44, 0.50)
const COLOR_DANGER: Color = Color(0.72, 0.16, 0.10)
const COLOR_LIGHT_TEXT: Color = Color(1.0, 0.98, 0.95)

# Boton de pausa: esquina superior derecha, a la izquierda del "?"
const PAUSE_BUTTON_WIDTH: float = 78.0
const PAUSE_BUTTON_HEIGHT: float = 38.0
const HELP_BUTTON_LEFT: float = -54.0
const BUTTON_GAP: float = 8.0

var _pause_button: Button = null
var _dimmer: Control = null
var _city_label: Label = null
var _status_label: Label = null

var _resume_button: Button = null
var _save_button: Button = null
var _save_exit_button: Button = null
var _menu_button: Button = null
var _quit_button: Button = null

# True mientras el backend responde a un guardado
var _busy: bool = false


# ============================================================
# INICIO
# ============================================================

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	# El menu debe seguir respondiendo con el juego en pausa
	process_mode = Node.PROCESS_MODE_ALWAYS

	_build_pause_button()
	_build_panel()

	var db := _database()

	if db != null and not db.save_finished.is_connected(_on_save_finished):
		db.save_finished.connect(_on_save_finished)


# ============================================================
# BOTON DE PAUSA
# ============================================================

func _build_pause_button() -> void:
	_pause_button = Button.new()
	_pause_button.text = "Pausa"
	_pause_button.focus_mode = Control.FOCUS_NONE
	_pause_button.add_theme_font_size_override("font_size", 15)
	_pause_button.add_theme_stylebox_override("normal", _button_style(COLOR_PANEL))
	_pause_button.add_theme_stylebox_override("hover", _button_style(COLOR_HOVER))
	_pause_button.add_theme_stylebox_override("pressed", _button_style(COLOR_PRESSED))
	_pause_button.add_theme_stylebox_override("focus", _button_style(COLOR_PANEL))
	_pause_button.add_theme_color_override("font_color", COLOR_TEXT)
	_pause_button.add_theme_color_override("font_hover_color", COLOR_TEXT)
	_pause_button.add_theme_color_override("font_pressed_color", COLOR_TEXT)
	add_child(_pause_button)

	_pause_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_pause_button.offset_right = HELP_BUTTON_LEFT - BUTTON_GAP
	_pause_button.offset_left = _pause_button.offset_right - PAUSE_BUTTON_WIDTH
	_pause_button.offset_top = 16.0
	_pause_button.offset_bottom = 16.0 + PAUSE_BUTTON_HEIGHT

	_pause_button.pressed.connect(_open_pause)


# ============================================================
# PANEL DE PAUSA
# ============================================================

func _build_panel() -> void:
	_dimmer = Control.new()
	_dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	_dimmer.visible = false
	add_child(_dimmer)
	_dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.6)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_dimmer.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style(COLOR_PANEL, 1.6))
	_dimmer.add_child(panel)

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(340, 0)
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	var title := Label.new()
	title.text = "PAUSA"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", COLOR_TEXT)
	box.add_child(title)

	_city_label = Label.new()
	_city_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_city_label.add_theme_font_size_override("font_size", 13)
	_city_label.add_theme_color_override("font_color", COLOR_TEXT)
	box.add_child(_city_label)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 8)
	box.add_child(spacer)

	_resume_button = _add_menu_button(box, "Reanudar", COLOR_NEUTRAL)
	_resume_button.pressed.connect(_resume)

	_save_button = _add_menu_button(box, "Guardar", COLOR_NEUTRAL)
	_save_button.pressed.connect(_on_save_pressed)

	_save_exit_button = _add_menu_button(box, "Guardar y salir", COLOR_NEUTRAL)
	_save_exit_button.pressed.connect(_on_save_exit_pressed)

	_menu_button = _add_menu_button(box, "Menu principal", COLOR_NEUTRAL)
	_menu_button.pressed.connect(_on_main_menu_pressed)

	_quit_button = _add_menu_button(box, "Salir", COLOR_DANGER)
	_quit_button.pressed.connect(_on_quit_pressed)

	_status_label = Label.new()
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.custom_minimum_size = Vector2(300, 0)
	_status_label.add_theme_font_size_override("font_size", 13)
	_status_label.add_theme_color_override("font_color", COLOR_TEXT)
	_status_label.text = ""
	box.add_child(_status_label)

	panel.set_anchors_and_offsets_preset(
		Control.PRESET_CENTER,
		Control.PRESET_MODE_MINSIZE
	)


func _add_menu_button(box: VBoxContainer, text: String, bg: Color) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(300, 42)
	button.add_theme_font_size_override("font_size", 18)
	button.add_theme_stylebox_override("normal", _button_style(bg))
	button.add_theme_stylebox_override("hover", _button_style(bg.lightened(0.12)))
	button.add_theme_stylebox_override("pressed", _button_style(bg.darkened(0.12)))
	button.add_theme_stylebox_override("focus", _button_style(bg))
	button.add_theme_color_override("font_color", COLOR_LIGHT_TEXT)
	button.add_theme_color_override("font_hover_color", COLOR_LIGHT_TEXT)
	button.add_theme_color_override("font_pressed_color", COLOR_LIGHT_TEXT)
	box.add_child(button)
	return button


# ============================================================
# ABRIR / CERRAR
# ============================================================

func _open_pause() -> void:
	if _dimmer == null or _dimmer.visible:
		return

	_set_status("")
	_update_city_label()

	_dimmer.visible = true
	get_tree().paused = true

	if _resume_button != null:
		_resume_button.grab_focus()


func _resume() -> void:
	# No cerrar mientras el backend esta guardando
	if _busy:
		return

	if _dimmer != null:
		_dimmer.visible = false

	get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if _dimmer == null:
		return

	if event.is_action_pressed("pause_game"):
		if _dimmer.visible:
			_resume()
		else:
			_open_pause()

		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") and _dimmer.visible:
		_resume()
		get_viewport().set_input_as_handled()


# ============================================================
# OPCIONES
# ============================================================

func _on_save_pressed() -> void:
	_save(false)


func _on_save_exit_pressed() -> void:
	_save(true)


func _on_main_menu_pressed() -> void:
	if _busy:
		return

	get_tree().paused = false
	get_tree().change_scene_to_file(START_MENU_SCENE)


func _on_quit_pressed() -> void:
	get_tree().quit()


# ============================================================
# GUARDAR
# ============================================================

func _save(quit_after: bool) -> void:
	if _busy:
		return

	var db := _database()

	if db == null:
		_set_status("El administrador de partidas no esta disponible.")
		return

	_busy = true
	_set_buttons_enabled(false)
	_set_status("Guardando partida...")

	db.save_city(
		Economy.money,
		_city_population(),
		_buildings_data(),
		quit_after
	)


# Edificios y carreteras colocados, en el formato del backend.
func _buildings_data() -> Array:
	var placer := _find_placer()

	if placer == null or not placer.has_method("get_save_data"):
		return []

	var data = placer.get_save_data()

	if data is Array:
		return data

	return []


func _city_population() -> int:
	var activity := get_tree().current_scene.get_node_or_null("CityActivity")

	if activity != null and activity.has_method("get_population"):
		return int(activity.get_population())

	return 0


func _on_save_finished(success: bool, saved_id: int, message: String) -> void:
	_busy = false
	_set_buttons_enabled(true)

	if success:
		_set_status("Partida guardada (ID %d)." % saved_id)
	else:
		_set_status(message)

	_update_city_label()


func _set_buttons_enabled(enabled: bool) -> void:
	for button in [
		_resume_button,
		_save_button,
		_save_exit_button,
		_menu_button,
		_quit_button,
	]:
		if button != null:
			button.disabled = not enabled


# ============================================================
# UTILIDADES
# ============================================================

# Autoload de partidas (res://Scripts/database_manager.gd)
func _database() -> Node:

	return get_node_or_null("/root/DatabaseManager")


func _find_placer() -> Node:
	var nodes := get_tree().get_nodes_in_group("building_placer")

	if nodes.is_empty():
		return null

	return nodes[0]


func _update_city_label() -> void:
	if _city_label == null:
		return

	var db := _database()

	if db == null:
		return

	var city_id: int = int(db.city_id)
	var city_name: String = str(db.get_city_name())

	if city_id > 0:
		_city_label.text = "%s  |  ID %d" % [city_name, city_id]
	else:
		_city_label.text = "%s  |  sin guardar" % city_name


func _set_status(text: String) -> void:
	if _status_label != null:
		_status_label.text = text


# ============================================================
# ESTILOS
# ============================================================

func _panel_style(color: Color, scale: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = COLOR_BORDER
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.content_margin_left = 14.0 * scale
	style.content_margin_right = 14.0 * scale
	style.content_margin_top = 10.0 * scale
	style.content_margin_bottom = 10.0 * scale
	return style


func _button_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = COLOR_BORDER
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	return style
