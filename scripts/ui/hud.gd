extends Control

@export var rig: CharacterRig
@export var springs: SpringSystem
@export var idle: IdleAnimator
@export var stage: StageLayout

@onready var _name: Label = %CharacterName
@onready var _fps: Label = %Fps
@onready var _mode: Button = %FpsMode
@onready var _timer: Timer = %FpsTimer


func _ready() -> void:
	rig.built.connect(_show_name)
	_show_name()
	_mode.pressed.connect(func() -> void: Settings.set_economy_mode(not Settings.economy_mode))
	Settings.economy_mode_changed.connect(_show_mode)
	_show_mode(Settings.economy_mode)
	# Contador apenas em compilações de teste, atualizado 2x por segundo.
	_fps.visible = OS.is_debug_build()
	if _fps.visible:
		_timer.timeout.connect(func() -> void: _fps.text = str(roundi(Engine.get_frames_per_second())))
		_timer.start()
		_create_tuner()


func _create_tuner() -> void:
	var tuner := SpringTuner.new()
	tuner.visible = false
	add_child(tuner)
	tuner.setup(rig, springs, idle)
	var button: Button = %Tune
	button.visible = true
	button.toggled.connect(func(on: bool) -> void:
		tuner.visible = on
		stage.bottom_inset = tuner.get_combined_minimum_size().y if on else 0.0)


func _show_name() -> void:
	if rig.data:
		_name.text = rig.data.display_name


func _show_mode(economy: bool) -> void:
	_mode.text = "HUD_FPS_30" if economy else "HUD_FPS_60"
