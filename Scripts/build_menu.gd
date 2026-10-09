extends Control


# ============================================================
# BARRA DE CONSTRUCCION (PARTE INFERIOR)
# ============================================================

@onready var building_placer: Node3D = $"../../BuildingPlacer"
@onready var items: HBoxContainer = $HBoxContainer/ScrollContainer/Items
@onready var money_label: Label = $"../MoneyPanel/Money"


# Tamano en pixeles de la miniatura renderizada en 3D
const THUMB_SIZE: int = 160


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


# Edificios disponibles en la barra (nombre, escena y costo)
#Cambiar pricing y requisitos para residencias 
#si se genera un mapa prehecho se pueden usar bloques
var _buildings: Array = [
	{"name": "Tienda", "scene": "res://Scenes/Buildings/Building_A2.tscn", "cost": 150, "type": "store", "level": 0},
	{"name": "Residencia LVL 1", "scene": "res://Scenes/Buildings/Building_B2.tscn", "cost": 150, "type": "house", "level": 1},
	{"name": "Residencia LVL 2", "scene": "res://Scenes/Buildings/Building_C2.tscn", "cost": 300, "type": "house", "level": 2},
	{"name": "Residencia LVL 3", "scene": "res://Scenes/Buildings/Building_D2.tscn", "cost": 450, "type": "house", "level": 3},
	{"name": "Tienda B", "scene": "res://Scenes/Buildings/Building_E2.tscn", "cost": 450, "type": "store", "level": 0},
	{"name": "Residencia LVL 4", "scene": "res://Scenes/Buildings/Building_F2.tscn", "cost": 750, "type": "house", "level": 4},
	{"name": "Residencia LVL 5", "scene": "res://Scenes/Buildings/Building_G2.tscn", "cost": 800, "type": "house", "level": 5},
	{"name": "Residencia LVL 6", "scene": "res://Scenes/Buildings/Building_H2.tscn", "cost": 800, "type": "house", "level": 6},
	{"name": "Carretera", "scene": "res://Scenes/Roads/Road_Straight.tscn", "cost":50, "type": "road", "level": 0},
	{"name": "Carretera", "scene": "res://Scenes/Roads/Road_Split.tscn", "cost":50, "type": "road", "level": 0},
	{"name": "Carretera camino", "scene": "res://Scenes/Roads/Road_Straight_Crossing.tscn", "cost":50, "type": "road", "level": 0},
	{"name": "Carretera Conjuncion", "scene": "res://Scenes/Roads/Road_Junction.tscn", "cost":50, "type": "road", "level": 0},
	{"name": "Carretera Esquina", "scene": "res://Scenes/Roads/Road_Corner.tscn", "cost":51, "type": "road", "level": 0}
	#{"name": "Bloque A", "scene": "res://Scenes/Buildings/Build_A.tscn", "cost": 500},
	#{"name": "Bloque B", "scene": "res://Scenes/Buildings/Build_B.tscn", "cost": 500},
	#{"name": "Bloque C", "scene": "res://Scenes/Buildings/Build_C.tscn", "cost": 600},
	#{"name": "Bloque D", "scene": "res://Scenes/Buildings/Build_D.tscn", "cost": 600},
	#{"name": "Bloque E", "scene": "res://Scenes/Buildings/Build_E.tscn", "cost": 700},
	#{"name": "Bloque F", "scene": "res://Scenes/Buildings/Build_F.tscn", "cost": 700},
	#{"name": "Bloque G", "scene": "res://Scenes/Buildings/Build_G.tscn", "cost": 800},
	#{"name": "Bloque H", "scene": "res://Scenes/Buildings/Build_H.tscn", "cost": 800},
]


# Solo una tarjeta puede quedar activa a la vez
var _group: ButtonGroup = ButtonGroup.new()


# Tarjetas creadas: {"card": Button, "cost": int, "cost_label": Label}
var _cards: Array = []


# ============================================================
# INICIO
# ============================================================

func _ready() -> void:

	# Sincronizar la barra cuando el placer cancela la construccion
	if building_placer.has_signal("selection_changed"):
		building_placer.connect(
			"selection_changed",
			Callable(self, "_on_selection_changed")
		)

	# Actualizar el saldo y las tarjetas cuando cambia el dinero
	Economy.money_changed.connect(_update_money)

	# Crear una tarjeta por cada edificio disponible
	for entry in _buildings:

		var scene_path: String = entry["scene"]

		if not ResourceLoader.exists(scene_path):
			continue

		var packed: PackedScene = load(scene_path)

		if packed == null:
			continue

		items.add_child(
			_create_card(
				entry["name"],
				packed,
				entry.get("cost", 0),
				entry.get("type", ""),
				entry.get("level", 0)
			)
		)

	# Mostrar el saldo inicial
	_update_money(Economy.money)


# ============================================================
# CREAR TARJETA (MINIATURA + NOMBRE + COSTO)
# ============================================================

func _create_card(label_text: String, scene: PackedScene, cost: int, type: String = "", level: int = 0) -> Button:

	var card := Button.new()
	card.custom_minimum_size = Vector2(120, 168)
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
	thumb.custom_minimum_size = Vector2(104, 100)
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(thumb)

	# Nombre debajo de la miniatura
	var caption := Label.new()
	caption.text = label_text
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.add_theme_font_size_override("font_size", 12)
	caption.add_theme_color_override("font_color", COLOR_TEXT)
	box.add_child(caption)

	# Costo del edificio
	var cost_label := Label.new()
	cost_label.text = Economy.format(cost)
	cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cost_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost_label.add_theme_font_size_override("font_size", 13)
	cost_label.add_theme_color_override("font_color", COLOR_COST_OK)
	box.add_child(cost_label)

	card.pressed.connect(_on_card_pressed.bind(scene, cost, type, level))

	# Recordar la tarjeta para poder bloquearla si no alcanza el saldo
	_cards.append({
		"card": card,
		"cost": cost,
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
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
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

	return viewport.get_texture()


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

func _on_card_pressed(scene: PackedScene, cost: int, type: String = "", level: int = 0) -> void:

	building_placer.select_building(scene, cost, type, level)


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
