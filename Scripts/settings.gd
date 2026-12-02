extends Node

# Configuracion de video, compartida por todas las escenas.
# Se guarda en user://settings.cfg para recordarla entre sesiones.

signal changed

const SAVE_PATH: String = "user://settings.cfg"

# Resoluciones de la lista del menu (solo aplican en modo ventana)
const RESOLUTIONS = [
	Vector2i(1280, 720),
	Vector2i(1366, 768),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
]

const DEFAULT_RESOLUTION_INDEX: int = 3  # 1920 x 1080

var fullscreen: bool = true
var resolution_index: int = DEFAULT_RESOLUTION_INDEX


func _ready() -> void:
	_load()
	apply()


# Aplica la configuracion a la ventana actual
func apply() -> void:
	var win: Window = get_window()

	# En movil la app ya ocupa toda la pantalla: cambiar el modo de ventana
	# recrea la superficie y en algunos equipos provoca tearing.
	if not OS.has_feature("mobile"):
		if fullscreen:
			win.mode = Window.MODE_FULLSCREEN
		else:
			# Primero volver a ventana; si no, el tamano se ignora
			win.mode = Window.MODE_WINDOWED
			win.size = RESOLUTIONS[resolution_index]
			win.move_to_center()

	# Cualquier cambio de ventana puede reiniciar el swapchain:
	# se vuelve a pedir vsync para evitar tearing.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)

	changed.emit()


func set_fullscreen(value: bool) -> void:
	fullscreen = value
	apply()
	_save()


func set_resolution_index(index: int) -> void:
	resolution_index = clampi(index, 0, RESOLUTIONS.size() - 1)
	apply()
	_save()


func _load() -> void:
	var cfg := ConfigFile.new()

	if cfg.load(SAVE_PATH) != OK:
		return

	fullscreen = bool(cfg.get_value("video", "fullscreen", fullscreen))
	resolution_index = int(cfg.get_value("video", "resolution_index", resolution_index))


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("video", "resolution_index", resolution_index)
	cfg.save(SAVE_PATH)
