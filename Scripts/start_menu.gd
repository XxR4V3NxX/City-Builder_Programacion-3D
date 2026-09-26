extends Control

# ============================================================
# PANTALLA DE INICIO
# ============================================================
# Se muestra al ejecutar el juego. El boton "Jugar" carga la
# partida (res://Scenes/Game.tscn) y "Salir" cierra el juego.


const GAME_SCENE: String = "res://Scenes/Game.tscn"


@onready var _play_button: Button = $Center/Menu/PlayButton
@onready var _quit_button: Button = $Center/Menu/QuitButton


func _ready() -> void:

	_play_button.pressed.connect(_on_play_pressed)
	_quit_button.pressed.connect(_on_quit_pressed)

	# Para que se pueda entrar con Enter sin usar el raton
	_play_button.grab_focus()


func _unhandled_input(event: InputEvent) -> void:

	if event.is_action_pressed("ui_cancel"):
		get_tree().quit()


func _on_play_pressed() -> void:

	# Partida nueva: reinicia la economia antes de entrar.
	Economy.reset()
	get_tree().change_scene_to_file(GAME_SCENE)


func _on_quit_pressed() -> void:

	get_tree().quit()
