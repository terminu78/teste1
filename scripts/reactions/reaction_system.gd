class_name ReactionSystem
extends Node
## Escolhe a reação a um toque e avisa os outros sistemas por signals.

signal expression_requested(id: StringName)
signal line_requested(key: StringName)
signal dodged(direction: Vector2)
signal hand_refused(point: Vector2)

## Evita trocar de fala a cada pedaço de carinho.
const LINE_COOLDOWN := 2.2
const REFUSAL_COOLDOWN := 0.9

@export var rig: CharacterRig
@export var touch: TouchSystem
@export var mood: MoodState

## Zona cujos gestos são ignorados por enquanto.
var muted_zone: StringName
var _line_wait := 0.0
var _refusal_wait := 0.0
var _last_line: StringName


func _ready() -> void:
	touch.gesture_made.connect(_on_gesture)
	touch.intimate_touched.connect(_on_intimate)


func _physics_process(delta: float) -> void:
	_line_wait = maxf(_line_wait - delta, 0.0)
	_refusal_wait = maxf(_refusal_wait - delta, 0.0)


func find_rule(zone: StringName, gesture: GestureRecognizer.Gesture) -> ReactionRule:
	for rule in rig.data.reactions.touch_rules:
		if rule.matches(zone, gesture, mood.current(), mood.affection):
			return rule
	return null


## Reage a um evento que não é toque, como um beijo ou uma comida.
func trigger(event: StringName) -> bool:
	for rule in rig.data.reactions.event_rules:
		if rule.zones.has(event) and rule.matches_state(mood.current(), mood.affection):
			_play(rule, true)
			return true
	return false


func _on_gesture(zone: TouchZone, gesture: GestureRecognizer.Gesture, _point: Vector2) -> void:
	if zone.id == muted_zone:
		return
	if gesture == GestureRecognizer.Gesture.SWIPE:
		dodged.emit(touch.swipe_direction())
		trigger(&"dodge")
		return
	var rule := find_rule(zone.id, gesture)
	if rule:
		_play(rule, gesture != GestureRecognizer.Gesture.STROKE)


func _on_intimate(_zone: TouchZone, point: Vector2) -> void:
	if _refusal_wait > 0.0:
		return
	_refusal_wait = REFUSAL_COOLDOWN
	hand_refused.emit(point)
	for rule in rig.data.reactions.refusal_rules:
		if rule.matches_state(mood.current(), mood.affection):
			_play(rule, true)
			return


func _play(rule: ReactionRule, speak_now: bool) -> void:
	match rule.mood_effect:
		ReactionRule.MoodEffect.ANNOY:
			mood.annoy()
		ReactionRule.MoodEffect.CALM:
			mood.calm_down()
	expression_requested.emit(rule.expression)
	if rule.lines.is_empty() or (_line_wait > 0.0 and not speak_now):
		return
	_line_wait = LINE_COOLDOWN
	var index := randi() % rule.lines.size()
	if rule.lines[index] == _last_line:
		index = (index + 1) % rule.lines.size()
	_last_line = rule.lines[index]
	line_requested.emit(_last_line)
