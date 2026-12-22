class_name PhoneUi
extends Control
## Celular dentro do jogo: menu de apps e galeria. As fotos dão ciúmes nela: ao abrir
## fotos ela comenta e, passando do limite de suspeita, briga e toma o celular.

signal opened
signal closed
signal fight_started

const PHOTOS := 10
const PHOTO_PATH := "res://art/phone/photo_%02d.jpg"
const THUMB_PATH := "res://art/phone/thumb_%02d.jpg"
## Cada foto aberta soma 1; ao chegar no limite, ela briga.
const SUSPICION_LIMIT := 3.0
## A suspeita cai por segundo.
const CALM_RATE := 0.03
const AFFECTION_LOSS := 5.0
const FONT := 26
const COLUMNS := 3

@export var mood: MoodState
@export var reactions: ReactionSystem
@export var stage: StageLayout
@export var prank: PrankController
@export var touch: TouchSystem
@export var tray: ItemTray

var suspicion := 0.0
var is_open := false
var _open_button: Button
var _screen: PanelContainer
var _pages: Dictionary[StringName, Control] = {}
var _viewer: TextureRect
var _viewing := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_open_button = _button(tr("PHONE_OPEN"), open)
	_open_button.anchor_left = 1.0
	_open_button.anchor_right = 1.0
	_open_button.offset_left = -230.0
	_open_button.offset_right = -20.0
	_open_button.offset_top = 250.0
	_open_button.offset_bottom = 310.0
	add_child(_open_button)
	_screen = PanelContainer.new()
	_screen.visible = false
	_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in [SIDE_LEFT, SIDE_RIGHT]:
		_screen.set_offset(side, 90.0 if side == SIDE_LEFT else -90.0)
	_screen.offset_top = 260.0
	_screen.offset_bottom = -200.0
	add_child(_screen)
	var stack := VBoxContainer.new()
	_screen.add_child(stack)
	_pages[&"home"] = _home()
	_pages[&"gallery"] = _gallery()
	_pages[&"viewer"] = _photo_viewer()
	for page in _pages.values():
		stack.add_child(page)


func _process(delta: float) -> void:
	suspicion = maxf(suspicion - CALM_RATE * delta, 0.0)


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(190, 70)
	button.add_theme_font_size_override(&"font_size", FONT)
	button.pressed.connect(action)
	return button


func _home() -> Control:
	var box := VBoxContainer.new()
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var title := Label.new()
	title.text = tr("PHONE_TITLE")
	title.add_theme_font_size_override(&"font_size", FONT + 8)
	box.add_child(title)
	box.add_child(_button(tr("PHONE_GALLERY"), _show_gallery))
	box.add_child(_button(tr("PHONE_CLOSE"), close))
	return box


func _gallery() -> Control:
	var box := VBoxContainer.new()
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_button(tr("PHONE_BACK"), _show.bind(&"home")))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	scroll.add_child(grid)
	for i in range(1, PHOTOS + 1):
		var thumb := TextureButton.new()
		thumb.texture_normal = load(THUMB_PATH % i)
		thumb.ignore_texture_size = true
		thumb.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_COVERED
		thumb.custom_minimum_size = Vector2(240, 240)
		thumb.pressed.connect(_view.bind(i))
		grid.add_child(thumb)
	return box


func _photo_viewer() -> Control:
	var box := VBoxContainer.new()
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_button(tr("PHONE_BACK"), _show_gallery))
	_viewer = TextureRect.new()
	_viewer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_viewer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_viewer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_viewer)
	return box


func _show(page: StringName) -> void:
	for key in _pages:
		_pages[key].visible = key == page
	if page != &"viewer":
		# A foto grande não fica na memória fora da tela.
		_viewer.texture = null


func _show_gallery() -> void:
	_show(&"gallery")


func open() -> void:
	if is_open or not touch.enabled:
		return
	if prank.is_sulking():
		reactions.trigger(&"phone_taken")
		return
	is_open = true
	_screen.visible = true
	_open_button.visible = false
	tray.visible = false
	_show(&"home")
	opened.emit()


func close() -> void:
	if not is_open:
		return
	is_open = false
	_screen.visible = false
	_open_button.visible = true
	tray.visible = true
	_viewer.texture = null
	closed.emit()


func _view(index: int) -> void:
	_viewing = index
	_viewer.texture = load(PHOTO_PATH % index)
	_show(&"viewer")
	suspicion += 1.0
	if suspicion >= SUSPICION_LIMIT:
		_fight()
	else:
		reactions.trigger(&"phone_peek")


## Ela toma o celular, briga e fica emburrada por um tempo.
func _fight() -> void:
	suspicion = 0.0
	close()
	mood.affection -= AFFECTION_LOSS
	prank.sulk()
	stage.shake()
	reactions.trigger(&"phone_fight")
	fight_started.emit()
