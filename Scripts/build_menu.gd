extends Control


# ============================================================
# BARRA DE CONSTRUCCION (PARTE INFERIOR)
# ============================================================

@onready var building_placer: Node3D = $"../../BuildingPlacer"
@onready var items: HBoxContainer = $HBoxContainer/ScrollContainer/Items


# Tamano en pixeles de la miniatura renderizada en 3D
const THUMB_SIZE: int = 160


# Edificios disponibles en la barra
var _buildings: Array = [
	{"name": "Casa A", "scene": "res://Scenes/Buildings/Building_A2.tscn"},
	{"name": "Casa B", "scene": "res://Scenes/Buildings/Building_B2.tscn"},
	{"name": "Casa C", "scene": "res://Scenes/Buildings/Building_C2.tscn"},
	{"name": "Casa D", "scene": "res://Scenes/Buildings/Building_D2.tscn"},
	{"name": "Casa E", "scene": "res://Scenes/Buildings/Building_E2.tscn"},
	{"name": "Casa F", "scene": "res://Scenes/Buildings/Building_F2.tscn"},
	{"name": "Casa G", "scene": "res://Scenes/Buildings/Building_G2.tscn"},
	{"name": "Casa H", "scene": "res://Scenes/Buildings/Building_H2.tscn"},
	{"name": "Bloque A", "scene": "res://Scenes/Buildings/Build_A.tscn"},
	{"name": "Bloque B", "scene": "res://Scenes/Buildings/Build_B.tscn"},
	{"name": "Bloque C", "scene": "res://Scenes/Buildings/Build_C.tscn"},
	{"name": "Bloque D", "scene": "res://Scenes/Buildings/Build_D.tscn"},
	{"name": "Bloque E", "scene": "res://Scenes/Buildings/Build_E.tscn"},
	{"name": "Bloque F", "scene": "res://Scenes/Buildings/Build_F.tscn"},
	{"name": "Bloque G", "scene": "res://Scenes/Buildings/Build_G.tscn"},
	{"name": "Bloque H", "scene": "res://Scenes/Buildings/Build_H.tscn"},
]


# Solo una tarjeta puede quedar activa a la vez
var _group: ButtonGroup = ButtonGroup.new()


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

	# Crear una tarjeta por cada edificio disponible
	for entry in _buildings:

		var scene_path: String = entry["scene"]

		if not ResourceLoader.exists(scene_path):
			continue

		var packed: PackedScene = load(scene_path)

		if packed == null:
			continue

		items.add_child(_create_card(entry["name"], packed))


# ============================================================
# CREAR TARJETA (MINIATURA + NOMBRE)
# ============================================================

func _create_card(label_text: String, scene: PackedScene) -> Button:

	var card := Button.new()
	card.custom_minimum_size = Vector2(120, 150)
	card.toggle_mode = true
	card.button_group = _group
	card.focus_mode = Control.FOCUS_NONE
	card.tooltip_text = label_text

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
	thumb.custom_minimum_size = Vector2(104, 104)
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
	box.add_child(caption)

	card.pressed.connect(_on_card_pressed.bind(scene))

	return card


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

func _on_card_pressed(scene: PackedScene) -> void:

	building_placer.select_building(scene)


func _on_selection_changed(has_selection: bool) -> void:

	if has_selection:
		return

	var active: BaseButton = _group.get_pressed_button()

	if active != null:
		active.set_pressed_no_signal(false)
