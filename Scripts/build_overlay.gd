extends Control


# ============================================================
# OVERLAY DE CONSTRUCCION
# ============================================================
# Anade a la UI:
#   - una barra con los modos Construir / Vender / Mover
#   - alertas (toasts) poco intrusivas pero notables
#   - un dialogo modal para confirmar o cancelar una venta
# Escucha al BuildingPlacer (grupo "building_placer") y actua
# sobre el.

# Valores de los modos del BuildingPlacer (enum Mode)
const MODE_BUILD: int = 0
const MODE_SELL: int = 1
const MODE_MOVE: int = 2

# Colores tomados de la paleta naranja de la UI existente
const COLOR_PANEL: Color = Color(0.93, 0.52, 0.15)
const COLOR_BORDER: Color = Color(0.55, 0.25, 0.05)
const COLOR_TEXT: Color = Color(0.18, 0.08, 0.02)
const COLOR_HOVER: Color = Color(0.80, 0.42, 0.10)
const COLOR_PRESSED: Color = Color(0.70, 0.34, 0.07)
const COLOR_TOAST_BG: Color = Color(0.12, 0.09, 0.06, 0.92)
const COLOR_TOAST_TEXT: Color = Color(1.0, 0.97, 0.92)
const COLOR_DANGER: Color = Color(0.72, 0.16, 0.10)
const COLOR_NEUTRAL: Color = Color(0.55, 0.55, 0.55)
const COLOR_LIGHT_TEXT: Color = Color(1.0, 0.98, 0.95)

# Duracion de cada alerta
const TOAST_TIME: float = 3.2

# Iconos dibujados (martillo / vender / mover) para la barra de modos
const StatIcon = preload("res://Scripts/stat_icon.gd")

# Alto de la barra de construccion inferior (BuildMenu) mas un margen,
# para dejar la barra de modos justo encima de ella.
const BUILD_BAR_CLEARANCE: float = 190.0

# Tamano del icono de los botones de modo y espacio que se reserva a su
# izquierda para que el texto no lo pise.
const MODE_ICON_SIZE: float = 22.0
const MODE_BUTTON_TEXT_INSET: float = 40.0

var _placer: Node = null

# UI
var _mode_bar: HBoxContainer = null
var _mode_group: ButtonGroup = null
var _toast_bar: PanelContainer = null
var _toast_label: Label = null
var _dimmer: Control = null
var _confirm_panel: PanelContainer = null
var _confirm_label: Label = null
var _toast_timer: float = 0.0

# Ayuda: boton "?" y panel de controles que muestra/oculta
var _help_button: Button = null
var _hints_panel: Control = null


# ============================================================
# INICIO
# ============================================================

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_build_mode_bar()
	_build_toast()
	_build_confirm()
	_build_help_button()

	_find_placer()


func _find_placer() -> void:
	var nodes := get_tree().get_nodes_in_group("building_placer")

	if nodes.is_empty():
		push_warning("BuildOverlay: no se encontro el BuildingPlacer.")
		return

	_placer = nodes[0]

	_placer.alert_requested.connect(_show_alert)
	_placer.sale_confirmation_requested.connect(_open_sale_dialog)
	_placer.mode_changed.connect(_on_mode_changed)

	_on_mode_changed(int(_placer.mode))


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta

		if _toast_timer <= 0.0 and _toast_bar != null:
			_toast_bar.visible = false


# ============================================================
# BARRA DE MODOS
# ============================================================

func _build_mode_bar() -> void:
	_mode_group = ButtonGroup.new()

	_mode_bar = HBoxContainer.new()
	_mode_bar.alignment = BoxContainer.ALIGNMENT_END
	_mode_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mode_bar.add_theme_constant_override("separation", 8)
	add_child(_mode_bar)

	# Abajo a la derecha, justo encima de la barra de construccion
	_mode_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_mode_bar.offset_right = -16.0
	_mode_bar.offset_left = -400.0
	_mode_bar.offset_bottom = -BUILD_BAR_CLEARANCE
	_mode_bar.offset_top = -BUILD_BAR_CLEARANCE - 50.0

	var holder := PanelContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_STOP
	holder.add_theme_stylebox_override("panel", _panel_style(COLOR_PANEL, 1.0))
	_mode_bar.add_child(holder)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	holder.add_child(row)

	_add_mode_button(row, "Construir", MODE_BUILD, StatIcon.Shape.HAMMER)
	_add_mode_button(row, "Vender", MODE_SELL, StatIcon.Shape.SELL)
	_add_mode_button(row, "Mover", MODE_MOVE, StatIcon.Shape.MOVE)


func _add_mode_button(row: HBoxContainer, text: String, mode_value: int, icon_shape: int) -> void:
	var button := Button.new()
	button.text = text
	button.toggle_mode = true
	button.button_group = _mode_group
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(112, 34)
	button.add_theme_stylebox_override("normal", _button_style(COLOR_PANEL, MODE_BUTTON_TEXT_INSET))
	button.add_theme_stylebox_override("hover", _button_style(COLOR_HOVER, MODE_BUTTON_TEXT_INSET))
	button.add_theme_stylebox_override("pressed", _button_style(COLOR_PRESSED, MODE_BUTTON_TEXT_INSET))
	button.add_theme_stylebox_override("focus", _button_style(COLOR_PANEL, MODE_BUTTON_TEXT_INSET))
	button.add_theme_color_override("font_color", COLOR_TEXT)
	button.add_theme_color_override("font_hover_color", COLOR_TEXT)
	button.add_theme_color_override("font_pressed_color", COLOR_TEXT)
	button.set_meta("mode_value", mode_value)
	button.pressed.connect(_on_mode_button.bind(mode_value))
	row.add_child(button)

	_add_mode_icon(button, icon_shape)


# Icono dibujado a la izquierda del texto del boton. El texto queda
# centrado dentro del margen izquierdo extra que reserva el estilo.
func _add_mode_icon(button: Button, icon_shape: int) -> void:
	var glyph := StatIcon.new(icon_shape, COLOR_TEXT, COLOR_LIGHT_TEXT, MODE_ICON_SIZE)
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(glyph)
	glyph.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	glyph.offset_left = 10.0
	glyph.offset_right = 10.0 + MODE_ICON_SIZE
	glyph.offset_top = -MODE_ICON_SIZE * 0.5
	glyph.offset_bottom = MODE_ICON_SIZE * 0.5


func _on_mode_button(mode_value: int) -> void:
	if _placer == null:
		return

	_placer.set_mode(mode_value)


func _on_mode_changed(mode: int) -> void:
	if _mode_group == null:
		return

	for button in _mode_group.get_buttons():
		var value: int = int(button.get_meta("mode_value", -1))
		button.set_pressed_no_signal(value == mode)


# ============================================================
# AYUDA (BOTON "?")
# ============================================================
# El panel de controles (HintsPanel) empieza oculto. El boton "?"
# de la esquina superior derecha lo muestra u oculta.

func _build_help_button() -> void:

	var ui := get_parent()

	if ui != null:
		_hints_panel = ui.get_node_or_null("HintsPanel")

	if _hints_panel != null:
		_hints_panel.visible = false
		# Colocar el panel de controles justo debajo del boton "?"
		_hints_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		_hints_panel.offset_top = 62.0
		_hints_panel.offset_bottom = 170.0
		_hints_panel.offset_right = -16.0
		_hints_panel.offset_left = -380.0

	_help_button = Button.new()
	_help_button.text = "?"
	_help_button.toggle_mode = true
	_help_button.focus_mode = Control.FOCUS_NONE
	_help_button.custom_minimum_size = Vector2(38, 38)
	_help_button.add_theme_font_size_override("font_size", 20)
	_help_button.add_theme_stylebox_override("normal", _button_style(COLOR_PANEL))
	_help_button.add_theme_stylebox_override("hover", _button_style(COLOR_HOVER))
	_help_button.add_theme_stylebox_override("pressed", _button_style(COLOR_PRESSED))
	_help_button.add_theme_stylebox_override("focus", _button_style(COLOR_PANEL))
	_help_button.add_theme_color_override("font_color", COLOR_TEXT)
	_help_button.add_theme_color_override("font_hover_color", COLOR_TEXT)
	_help_button.add_theme_color_override("font_pressed_color", COLOR_TEXT)
	add_child(_help_button)

	_help_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_help_button.offset_left = -54.0
	_help_button.offset_top = 16.0
	_help_button.offset_right = -16.0
	_help_button.offset_bottom = 54.0

	_help_button.toggled.connect(_on_help_toggled)


func _on_help_toggled(pressed: bool) -> void:

	if _hints_panel != null:
		_hints_panel.visible = pressed


# ============================================================
# ALERTAS (TOASTS)
# ============================================================

func _build_toast() -> void:
	_toast_bar = PanelContainer.new()
	_toast_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_bar.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	add_child(_toast_bar)
	_toast_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_toast_bar.offset_top = 70.0
	_toast_bar.offset_bottom = 110.0

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_bar.add_child(center)

	var box := PanelContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_stylebox_override("panel", _toast_box_style())
	center.add_child(box)

	_toast_label = Label.new()
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 15)
	_toast_label.add_theme_color_override("font_color", COLOR_TOAST_TEXT)
	box.add_child(_toast_label)

	_toast_bar.visible = false


func _show_alert(message: String) -> void:
	if _toast_label == null or _toast_bar == null:
		return

	_toast_label.text = message
	_toast_bar.visible = true
	_toast_timer = TOAST_TIME


# ============================================================
# DIALOGO DE VENTA
# ============================================================

func _build_confirm() -> void:
	_dimmer = Control.new()
	_dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	_dimmer.visible = false
	add_child(_dimmer)
	_dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.45)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_dimmer.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_confirm_panel = PanelContainer.new()
	_confirm_panel.add_theme_stylebox_override("panel", _panel_style(COLOR_PANEL, 1.4))
	_dimmer.add_child(_confirm_panel)

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(340, 0)
	box.add_theme_constant_override("separation", 16)
	_confirm_panel.add_child(box)

	_confirm_label = Label.new()
	_confirm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_label.add_theme_font_size_override("font_size", 16)
	_confirm_label.add_theme_color_override("font_color", COLOR_TEXT)
	box.add_child(_confirm_label)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 14)
	box.add_child(buttons)

	var confirm := _dialog_button("Confirmar venta", COLOR_DANGER, COLOR_LIGHT_TEXT)
	confirm.pressed.connect(_on_confirm_pressed)
	buttons.add_child(confirm)

	var cancel := _dialog_button("Cancelar", COLOR_NEUTRAL, COLOR_LIGHT_TEXT)
	cancel.pressed.connect(_on_cancel_pressed)
	buttons.add_child(cancel)

	_confirm_panel.set_anchors_and_offsets_preset(
		Control.PRESET_CENTER,
		Control.PRESET_MODE_MINSIZE
	)


func _dialog_button(text: String, bg: Color, fg: Color) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(150, 40)
	button.add_theme_stylebox_override("normal", _button_style(bg))
	button.add_theme_stylebox_override("hover", _button_style(bg.lightened(0.12)))
	button.add_theme_stylebox_override("pressed", _button_style(bg.darkened(0.12)))
	button.add_theme_stylebox_override("focus", _button_style(bg))
	button.add_theme_color_override("font_color", fg)
	button.add_theme_color_override("font_hover_color", fg)
	button.add_theme_color_override("font_pressed_color", fg)
	return button


func _open_sale_dialog(_item: Node3D, refund: int, item_name: String) -> void:
	if _confirm_label != null:
		_confirm_label.text = "Vender %s\nReembolso: %s" % [item_name, Economy.format(refund)]

	if _dimmer != null:
		_dimmer.visible = true


func _on_confirm_pressed() -> void:
	if _dimmer != null:
		_dimmer.visible = false

	if _placer != null:
		_placer.confirm_sale()


func _on_cancel_pressed() -> void:
	if _dimmer != null:
		_dimmer.visible = false

	if _placer != null:
		_placer.cancel_sale()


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


func _button_style(color: Color, left_margin: float = 12.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = COLOR_BORDER
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.content_margin_left = left_margin
	style.content_margin_right = 12.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	return style


func _toast_box_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_TOAST_BG
	style.border_color = COLOR_PANEL
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.content_margin_left = 18.0
	style.content_margin_right = 18.0
	style.content_margin_top = 9.0
	style.content_margin_bottom = 9.0
	return style
