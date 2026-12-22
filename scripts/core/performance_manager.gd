extends Node
## Limita os quadros por segundo e pausa tudo quando o app vai para segundo plano.

const FPS_NORMAL := 60
const FPS_ECONOMY := 30


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Settings.economy_mode_changed.connect(_apply)
	_apply(Settings.economy_mode)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			get_tree().paused = true
		NOTIFICATION_APPLICATION_RESUMED:
			get_tree().paused = false


func _apply(economy: bool) -> void:
	Engine.max_fps = FPS_ECONOMY if economy else FPS_NORMAL
