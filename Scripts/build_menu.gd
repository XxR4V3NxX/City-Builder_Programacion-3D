extends Control


# ============================================================
# BARRA DE CONSTRUCCION (PARTE INFERIOR)
# ============================================================

# Catalogo compartido de edificios y carreteras
const BuildingCatalog = preload("res://Scripts/building_catalog.gd")

@onready var building_placer: Node3D = $"../../BuildingPlacer"
@onready var items: HBoxContainer = $HBoxContainer/ScrollContainer/Items
@onready var money_label: Label = $"../MoneyPanel/Money"


# Tamano en pixeles de la miniatura renderizada en 3D
const THUMB_SIZE: int = 160

# Aviso "+$N" que aparece bajo el dinero: compras y ventas/mejoras
const GAIN_TIME: float = 1.4
const COLOR_GAIN_BG: Color = Color(0.12, 0.09, 0.06, 0.92)
const COLOR_GAIN_BORDER: Color = Color(0.93, 0.52, 0.15)
const COLOR_GAIN_TEXT: Color = Color(0.45, 0.90, 0.45)


# Paleta naranja de las cajas de la UI
const COLOR_BOX: Color = Color(0.93, 0.52, 0.15)
const COLOR_BOX_HOVER: Color = Color(0.329, 0.177, 0.0, 1.0)
const COLOR_BOX_PRESSED: Color = Color(0.76, 0.38, 0.09)
const COLOR_BOX_DISABLED: Color = Color(0.55, 0.42, 0.32)
const COLOR_BOX_BORDER: Color = Color(0.55, 0.25, 0.05)

# Texto oscuro para que se lea sobre el naranja
const COLOR_TEXT: Color = Color(0.18, 0.08, 0.02)

# Colores del costo segun si alcanza el presupuesto
const COLOR_COST_OK: Color = Color(0.04, 0.32, 0.06)
const COLOR_COST_BAD: Color = Color(0.62, 0.05, 0.05)


# Edificios y carreteras disponibles en la barra.
# La lista es unica y vive en el catalogo compartido
# (res://Scripts/building_catalog.gd): no duplicarla aqui.
var _buildings: Array = []

# Placer que coloca, vende y mueve los elementos
var _placer: Node = null


# Solo una tarjeta puede quedar activa a la vez
var _group: ButtonGroup = ButtonGroup.new()


# Tarjetas creadas: {"card": Button, "def": Dictionary, "cost": int,
# "lock": Label, "cost_label": Label}
var _cards: Array = []

# Popup de ingreso (+$N) mostrado bajo el panel de dinero
var _gain_panel: PanelContainer = null
var _gain_label: Label = null
var _gain_timer: float = 0.0


# ============================================================
# INICIO
# ============================================================

func _ready() -> void:

	
	$HBoxContainer.add_to_group("ui_blocker")
	money_label.get_parent().add_to_group("ui_blocker")

	# Sincronizar la barra cuando el placer cancela la construccion
	if building_placer.has_signal("selection_changed"):
		building_placer.connect(
			"selection_changed",
			Callable(self, "_on_selection_changed")
		)

	# Reaccionar cuando se coloca, vende o mueve un elemento
	if building_placer.has_signal("buildings_changed"):
		building_placer.connect(
			"buildings_changed",
			Callable(self, "_on_buildings_changed")
		)

	# Actualizar el saldo y las tarjetas cuando cambia el dinero
	Economy.money_changed.connect(_update_money)

	# Avisar "+$N" bajo el dinero: compras de habitantes y ventas/mejoras
	_build_gain_popup()
	Economy.income_registered.connect(_on_income_registered)

	if building_placer.has_signal("gain_requested"):
		building_placer.gain_requested.connect(_on_gain_requested)

	# Catalogo compartido de edificios y carreteras
	_buildings = BuildingCatalog.all()

	# Crear una tarjeta por cada edificio y carretera disponible
	for entry in _buildings:

		# Las piezas que elige el autotiling no se muestran en la barra
		if bool(entry.get("auto", false)):
			continue

		var scene_path: String = entry["scene"]
		# ...el resto sigue igual

		if not ResourceLoader.exists(scene_path):
			continue

		var packed: PackedScene = load(scene_path)

		if packed == null:
			continue

		items.add_child(_create_card(entry, packed))

	# Mostrar el saldo inicial y el estado inicial de bloqueos
	_update_money(Economy.money)
	_refresh()

	# Reubicar el aviso de ganancia cuando el layout ya tenga su tamano
	call_deferred("_reposition_gain_popup")


# ============================================================
# AVISO DE INGRESO (+$N)
# ============================================================
# Se muestra bajo el panel de dinero cada vez que un habitante
# completa una compra (ingreso comercial). El ingreso pasivo por
# edificio ocurre todo el tiempo, asi que no se avisa.

func _build_gain_popup() -> void:

	# Se coloca bajo el panel de dinero, como hijo del mismo padre,
	# para que la ganancia se vea junta al saldo.
	var money_panel := money_label.get_parent() if money_label != null else null

	var host: Node = money_panel.get_parent() if money_panel != null else get_parent()

	if host == null:
		return

	_gain_panel = PanelContainer.new()
	_gain_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gain_panel.add_theme_stylebox_override("panel", _gain_style())

	# El padre (UI) aun esta montando sus hijos durante _ready, asi que
	# hay que diferir el alta: si no, add_child falla y el aviso nunca
	# llega al arbol (esa era la razon de que no se viera).
	host.add_child.call_deferred(_gain_panel)

	_gain_label = Label.new()
	_gain_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gain_label.add_theme_font_size_override("font_size", 16)
	_gain_label.add_theme_color_override("font_color", COLOR_GAIN_TEXT)
	_gain_panel.add_child(_gain_label)

	_gain_panel.visible = false


# Reubica el aviso justo debajo del panel de dinero. Se llama de nuevo
# cuando el layout ya tiene tamano, por si al crearlo aun valia cero.
func _reposition_gain_popup() -> void:

	if _gain_panel == null or money_label == null:
		return

	var money_panel := money_label.get_parent()

	if money_panel == null:
		return

	_gain_panel.position = Vector2(
		money_panel.position.x,
		money_panel.position.y + money_panel.size.y + 4.0
	)


func _on_income_registered(source: int, amount: int) -> void:

	if source != Economy.IncomeSource.COMMERCIAL:
		return

	_show_gain("+%s" % Economy.format(amount))


# Ventas y mejoras: el mismo aviso bajo el dinero, con prefijo opcional
func _on_gain_requested(amount: int, prefix: String) -> void:

	_show_gain("%s+%s" % [prefix, Economy.format(amount)])


func _show_gain(text: String) -> void:

	if _gain_panel == null or _gain_label == null:
		return

	# Reubicar en cada aviso: el panel de dinero puede haber cambiado
	# de tamano o posicion desde que se creo el aviso.
	_reposition_gain_popup()
	_gain_label.text = text
	_gain_panel.visible = true
	_gain_timer = GAIN_TIME


func _gain_style() -> StyleBoxFlat:

	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_GAIN_BG
	style.border_color = COLOR_GAIN_BORDER
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0

	return style


func _process(delta: float) -> void:

	if _gain_timer <= 0.0:
		return

	_gain_timer -= delta

	if _gain_timer <= 0.0 and _gain_panel != null:
		_gain_panel.visible = false


# ============================================================
# CREAR TARJETA (MINIATURA + NOMBRE + COSTO)
# ============================================================

func _create_card(entry: Dictionary, scene: PackedScene) -> Button:

	var label_text: String = str(entry.get("name", "Edificio"))
	var cost: int = int(entry.get("cost", 0))

	var card := Button.new()
	card.custom_minimum_size = Vector2(92, 122)
	card.toggle_mode = true
	card.button_group = _group
	card.focus_mode = Control.FOCUS_NONE
	card.tooltip_text = "%s (%s)" % [label_text, Economy.format(cost)]

	# Caja naranja de la tarjeta
	_style_card(card)

	# Contenido de la tarjeta (ignora el mouse para que el clic
	# llegue siempre al boton)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT,
		Control.PRESET_MODE_MINSIZE,
		8
	)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 2)
	card.add_child(box)

	# Miniatura en vivo del modelo 3D
	var thumb := TextureRect.new()
	thumb.texture = _create_thumbnail(scene)
	thumb.custom_minimum_size = Vector2(72, 62)
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(thumb)

	# Nombre debajo de la miniatura
	var caption := Label.new()
	caption.text = label_text
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.add_theme_font_size_override("font_size", 11)
	caption.add_theme_color_override("font_color", COLOR_TEXT)
	box.add_child(caption)

	# Costo del edificio
	var cost_label := Label.new()
	cost_label.text = Economy.format(cost)
	cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cost_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost_label.add_theme_font_size_override("font_size", 12)
	cost_label.add_theme_color_override("font_color", COLOR_COST_OK)
	box.add_child(cost_label)

	# Aviso de bloqueo por nivel (oculto por defecto)
	var lock := Label.new()
	lock.text = "Bloqueado\nRequiere %s" % BuildingCatalog.requirement_label(
		str(entry.get("category", "")),
		int(entry.get("level", 0))
	)
	lock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lock.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lock.add_theme_font_size_override("font_size", 10)
	lock.add_theme_color_override("font_color", COLOR_TEXT)
	lock.add_theme_stylebox_override("normal", _lock_style())
	lock.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT,
		Control.PRESET_MODE_MINSIZE,
		6
	)
	lock.visible = false
	card.add_child(lock)

	card.pressed.connect(_on_card_pressed.bind(entry, scene))

	# Recordar la tarjeta para poder bloquearla por nivel o por saldo
	_cards.append({
		"card": card,
		"def": entry,
		"cost": cost,
		"lock": lock,
		"cost_label": cost_label,
	})

	return card


# ============================================================
# ESTILO NARANJA DE LAS CAJAS
# ============================================================

func _style_card(card: Button) -> void:

	card.add_theme_stylebox_override("normal", _box_style(COLOR_BOX))
	card.add_theme_stylebox_override("hover", _box_style(COLOR_BOX_HOVER))
	card.add_theme_stylebox_override("pressed", _box_style(COLOR_BOX_PRESSED))
	card.add_theme_stylebox_override("disabled", _box_style(COLOR_BOX_DISABLED))
	card.add_theme_stylebox_override("focus", _box_style(COLOR_BOX))


func _box_style(color: Color) -> StyleBoxFlat:

	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = COLOR_BOX_BORDER
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.content_margin_left = 6.0
	style.content_margin_right = 6.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0

	return style


# ============================================================
# MINIATURA 3D (SUBVIEWPORT)
# ============================================================

func _create_thumbnail(scene: PackedScene) -> ViewportTexture:

	var viewport := SubViewport.new()
	viewport.size = Vector2i(THUMB_SIZE, THUMB_SIZE)
	viewport.transparent_bg = true
	viewport.own_world_3d = true

	# La miniatura es fija: se dibuja una vez y se refresca una sola vez
	# mas en el frame siguiente (materiales ya listos). En movil esto
	# evita 10 renders 3D extra por frame.
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)

	# Iluminacion suave para que el modelo se vea bien
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.75

	var world_env := WorldEnvironment.new()
	world_env.environment = env
	viewport.add_child(world_env)

	var light := DirectionalLight3D.new()
	light.shadow_enabled = false
	light.light_energy = 1.4
	light.rotation_degrees = Vector3(-45.0, -35.0, 0.0)
	viewport.add_child(light)

	# Modelo del edificio
	var model: Node3D = scene.instantiate()
	viewport.add_child(model)

	# Encuadrar el modelo con una camara ortografica
	var box := _model_aabb(model)
	var center := box.get_center()
	var extent: float = maxf(box.size.x, maxf(box.size.y, box.size.z))
	extent = maxf(extent, 0.5)

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = extent * 1.35
	camera.near = 0.05
	camera.far = extent * 20.0 + 50.0
	viewport.add_child(camera)

	var direction := Vector3(1.0, 0.75, 1.0).normalized()
	camera.look_at_from_position(
		center + direction * (extent * 4.0 + 5.0),
		center,
		Vector3.UP
	)
	camera.current = true

	_refresh_thumbnail_once(viewport)

	return viewport.get_texture()


# Un unico render extra al frame siguiente: ya estan los materiales listos.
func _refresh_thumbnail_once(viewport: SubViewport) -> void:
	await get_tree().process_frame

	if is_instance_valid(viewport):
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


# ============================================================
# CAJA DE COLISION VISUAL DEL MODELO
# ============================================================

func _model_aabb(root: Node) -> AABB:

	var result := AABB()
	var found := false
	var pending: Array = [root]

	while not pending.is_empty():

		var node: Node = pending.pop_back()

		for child in node.get_children():
			pending.push_back(child)

		if node is MeshInstance3D:
			var mesh_node := node as MeshInstance3D
			var box: AABB = mesh_node.global_transform * mesh_node.get_aabb()
			if not found:
				result = box
				found = true
			else:
				result = result.merge(box)

	if not found:
		return AABB(Vector3(-1, 0, -1), Vector3(2, 2, 2))

	return result


# ============================================================
# SELECCION
# ============================================================

func _on_card_pressed(entry: Dictionary, scene: PackedScene) -> void:

	building_placer.select_building(entry, scene)


func _on_selection_changed(has_selection: bool) -> void:

	if has_selection:
		return

	var active: BaseButton = _group.get_pressed_button()

	if active != null:
		active.set_pressed_no_signal(false)


# ============================================================
# PRESUPUESTO
# ============================================================

func _update_money(value: int) -> void:

	# Saldo actual en la barra
	if money_label != null:
		money_label.text = Economy.format(value)

	# Bloquear las tarjetas que no se pueden pagar
	var algo_costea: bool = false

	for entry in _cards:

		var card: Button = entry["card"]

		if not is_instance_valid(card):
			continue

		var cost: int = int(entry["cost"])
		var affordable: bool = value >= cost

		if affordable:
			algo_costea = true

		# Nunca bloquear una tarjeta que sigue presionada: primero el
		# placer la suelta y el ButtonGroup queda en un estado limpio
		if card.button_pressed and not affordable:
			continue

		card.disabled = not affordable

		var cost_label: Label = entry["cost_label"]

		if is_instance_valid(cost_label):
			cost_label.add_theme_color_override(
				"font_color",
				COLOR_COST_OK if affordable else COLOR_COST_BAD
			)

	# Avisar en el saldo cuando no alcanza para nada
	if not algo_costea and money_label != null:
		money_label.text = "%s (sin fondos)" % Economy.format(value)

	# Aplicar bloqueos por nivel y por saldo
	_refresh()


# ============================================================
# ESTILO DEL AVISO DE BLOQUEO
# ============================================================

func _lock_style() -> StyleBoxFlat:

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.10, 0.08, 0.06, 0.72)
	style.border_color = Color(0.35, 0.22, 0.10)
	style.set_border_width_all(1)
	style.set_corner_radius_all(7)
	style.content_margin_left = 4.0
	style.content_margin_right = 4.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0

	return style


# ============================================================
# ESTADO DE LAS TARJETAS (BLOQUEO POR NIVEL Y POR SALDO)
# ============================================================

func _find_placer() -> void:

	if _placer != null and is_instance_valid(_placer):
		return

	var nodes := get_tree().get_nodes_in_group("building_placer")

	if not nodes.is_empty():
		_placer = nodes[0]


func _on_buildings_changed() -> void:

	_refresh()


func _refresh() -> void:

	_find_placer()

	for entry in _cards:

		var card: Button = entry["card"]

		if not is_instance_valid(card):
			continue

		var def: Dictionary = entry["def"]
		var cost: int = int(entry["cost"])

		var unlocked: bool = is_def_unlocked(def)
		var affordable: bool = Economy.can_afford(cost)

		# No bloquear una tarjeta presionada: primero el placer la suelta
		# y el ButtonGroup queda en un estado limpio. Si sigue bloqueada,
		# el placer cancela la seleccion y aqui se suelta.
		if card.button_pressed:
			if unlocked and affordable:
				continue

			if _placer != null:
				_placer.cancel_building()

			continue

		card.disabled = (not unlocked) or (not affordable)

		var lock: Label = entry["lock"]

		if is_instance_valid(lock):
			lock.visible = not unlocked

		var cost_label: Label = entry["cost_label"]

		if is_instance_valid(cost_label):
			cost_label.add_theme_color_override(
				"font_color",
				COLOR_COST_OK if affordable else COLOR_COST_BAD
			)


func is_def_unlocked(def: Dictionary) -> bool:

	var required: int = BuildingCatalog.required_level(
		str(def.get("category", "")),
		int(def.get("level", 0))
	)

	if required <= 0:
		return true

	return _count_residence_level(required) > 0


func _count_residence_level(level: int) -> int:

	var container: Node = _buildings_container()

	if container == null:
		return 0

	var count: int = 0

	for child in container.get_children():
		if str(child.get_meta("category", "")) != BuildingCatalog.CATEGORY_RESIDENCE:
			continue

		if int(child.get_meta("level", 0)) == level:
			count += 1

	return count


func _buildings_container() -> Node:

	if _placer == null:
		return null

	var container = _placer.get("buildings_container")

	if container is Node:
		return container

	return null
