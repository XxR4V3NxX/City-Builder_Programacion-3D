extends Control


# ============================================================
# REFERENCIAS
# ============================================================

@onready var building_placer: Node3D = $"../../BuildingPlacer"
@onready var casa_button: Button = $HBoxContainer/Casa


# ============================================================
# INICIO
# ============================================================

func _ready() -> void:

	casa_button.pressed.connect(_on_casa_pressed)


# ============================================================
# BOTÓN CASA
# ============================================================

func _on_casa_pressed() -> void:

	var building_scene: PackedScene = preload(
		"res://Scenes/Buildings/Building_A2.tscn"
	)

	building_placer.select_building(building_scene)
