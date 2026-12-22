class_name TouchControls
extends Control
## Alavanca flutuante à esquerda e seis botões à direita, com multitoque.

const RADIUS := 78.0
const BUTTONS := {
	"jump": [Vector2(-120, -110), 62.0, Color("4aa3ff"), "PULO"],
	"attack": [Vector2(-255, -90), 54.0, Color("ff4f97"), "BOLSA"],
	"dash": [Vector2(-105, -250), 50.0, Color("3fd6a0"), "DASH"],
	"heal": [Vector2(-235, -215), 42.0, Color("ffc53d"), "CAFÉ"],
	"ragdoll": [Vector2(-345, -205), 34.0, Color("a06bff"), "MOLE"],
	"sleep": [Vector2(-385, -80), 34.0, Color("7f8bff"), "SONO"],
	"trocar": [Vector2(-400, -320), 34.0, Color("ff8f3d"), "TROCA"],
	"amor": [Vector2(-255, -330), 46.0, Color("ff3f74"), "AMOR"],
}

var off := {"trocar": true, "amor": true} ## botões que não valem agora
var arms := Callable() ## diz se o dedo está perto o bastante para mover a mão
var _arm := -1
var _stick := -1
var _origin := Vector2.ZERO
var _tip := Vector2.ZERO
var _held := {} # dedo -> ação
var _font: Font = load("res://fonts/LilitaOne.ttf")


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	visibility_changed.connect(release_all)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_press(event.index, event.position)
		else:
			_release(event.index)
	elif event is InputEventScreenDrag and event.index == _arm:
		Game.finger = event.position
	elif event is InputEventScreenDrag and event.index == _stick:
		_steer(event.position)


## Quem trata o toque antes dos botões (cartas dos gatinhos). Botões do motor só ouvem o primeiro dedo.
var grab := Callable()


func _press(finger: int, at: Vector2) -> void:
	if grab.is_valid() and grab.call(at):
		return
	for action: String in BUTTONS:
		if off.get(action, false):
			continue
		var b: Array = BUTTONS[action]
		if at.distance_to(size + b[0]) < b[1] * 1.25:
			_held[finger] = action
			Input.action_press(action)
			queue_redraw()
			return
	if _arm < 0 and at.distance_to(Vector2(150, size.y - 140)) > RADIUS * 1.6 and arms.is_valid() and arms.call(at):
		_arm = finger
		Game.finger = at
		Input.action_press("hand_r")
		return
	if at.x < size.x * 0.5 and at.y > size.y * 0.25 and _stick < 0:
		_stick = finger
		_origin = at
		_steer(at)


func _steer(at: Vector2) -> void:
	_tip = (at - _origin).limit_length(RADIUS)
	var v := _tip / RADIUS
	_axis("left", "right", v.x)
	_axis("up", "down", v.y)
	queue_redraw()


func _axis(neg: String, pos: String, v: float) -> void:
	for pair: Array in [[neg, -v], [pos, v]]:
		if pair[1] > 0.32:
			Input.action_press(pair[0], pair[1])
		elif Input.is_action_pressed(pair[0]):
			Input.action_release(pair[0])


func _release(finger: int) -> void:
	if finger == _arm:
		_arm = -1
		Input.action_release("hand_r")
	elif finger == _stick:
		_stick = -1
		_tip = Vector2.ZERO
		for a in ["left", "right", "up", "down"]:
			Input.action_release(a)
	elif _held.has(finger):
		Input.action_release(_held[finger])
		_held.erase(finger)
	queue_redraw()


func release_all() -> void:
	for f: int in _held.keys():
		_release(f)
	if _stick >= 0:
		_release(_stick)
	if _arm >= 0:
		_release(_arm)


func _draw() -> void:
	var base := _origin if _stick >= 0 else Vector2(150, size.y - 140)
	draw_circle(base, RADIUS, Color(1, 1, 1, 0.10))
	draw_arc(base, RADIUS, 0, TAU, 40, Color(1, 1, 1, 0.45), 3.0, true)
	draw_circle(base + _tip, 34, Color(1, 1, 1, 0.45))
	for action: String in BUTTONS:
		if off.get(action, false):
			continue
		var b: Array = BUTTONS[action]
		var p: Vector2 = size + b[0]
		var c: Color = b[2]
		c.a = 0.85 if _held.values().has(action) else 0.45
		draw_circle(p, b[1], c)
		draw_arc(p, b[1], 0, TAU, 40, Color(0.03, 0.03, 0.05, 0.7), 4.0, true)
		var fs := 20 if b[1] > 45 else 17
		draw_string(_font, p + Vector2(-60, fs * 0.36), b[3], HORIZONTAL_ALIGNMENT_CENTER, 120, fs, Color.WHITE)
