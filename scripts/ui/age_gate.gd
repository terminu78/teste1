extends Control
## Primeira tela. A cena principal só é carregada depois da aprovação.

const MAIN_SCENE := "res://scenes/main.tscn"

var verifier: AgeVerifier = SelfDeclaredAgeVerifier.new()

@onready var _day: LineEdit = %Day
@onready var _month: LineEdit = %Month
@onready var _year: LineEdit = %Year
@onready var _message: Label = %Message
@onready var _confirm: Button = %Confirm


func _ready() -> void:
	if Settings.age_gate_passed:
		_open_game.call_deferred()
		return
	verifier.completed.connect(_on_completed)
	_confirm.pressed.connect(_on_confirm)


func _on_confirm() -> void:
	_confirm.disabled = true
	verifier.verify(_read(_day), _read(_month), _read(_year))


func _read(field: LineEdit) -> int:
	return field.text.to_int() if field.text.is_valid_int() else -1


func _on_completed(result: AgeVerifier.Result) -> void:
	match result:
		AgeVerifier.Result.APPROVED:
			Settings.mark_age_gate_passed()
			_open_game()
		AgeVerifier.Result.INVALID:
			_message.text = "AGE_INVALID"
			_confirm.disabled = false
		_:
			# O botão permanece desativado até reabrir o app.
			_message.text = "AGE_DENIED"
			for field: LineEdit in [_day, _month, _year]:
				field.clear()
				field.editable = false


func _open_game() -> void:
	get_tree().change_scene_to_file(MAIN_SCENE)
