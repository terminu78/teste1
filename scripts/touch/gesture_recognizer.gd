class_name GestureRecognizer
extends RefCounted
## Transforma posições e tempos em gestos. Não conhece a cena, o que facilita testar.

enum Gesture { TAP, LONG_PRESS, STROKE, REPEATED, SWIPE }

signal recognized(gesture: Gesture)

const LONG_PRESS_TIME := 0.5
const TAP_SLOP := 26.0
const STROKE_LENGTH := 150.0
## Movimento curto e rápido: um tapinha, do qual ela desvia.
const SWIPE_TIME := 0.22
const SWIPE_LENGTH := 110.0
const REPEAT_COUNT := 4
const REPEAT_WINDOW := 1.8

var pressed := false
var swipe_direction := Vector2.ZERO
var _stroked := false
var _start: Vector2
var _last: Vector2
var _start_time := 0.0
var _path := 0.0
var _moved := false
var _long_done := false
var _taps := 0
var _last_tap := -100.0
var _zone: StringName
var _tap_zone: StringName


func press(point: Vector2, zone: StringName, time: float) -> void:
	pressed = true
	_start = point
	_last = point
	_start_time = time
	_path = 0.0
	_moved = false
	_long_done = false
	_stroked = false
	_zone = zone


func move(point: Vector2, zone: StringName, time: float) -> void:
	if not pressed:
		return
	if zone != _zone:
		_zone = zone
		_path = 0.0
	_path += _last.distance_to(point)
	_last = point
	_moved = _moved or _start.distance_to(point) > TAP_SLOP
	if _moved and _path >= STROKE_LENGTH and time - _start_time > SWIPE_TIME:
		_path = 0.0
		_stroked = true
		recognized.emit(Gesture.STROKE)


func tick(time: float) -> void:
	if pressed and not _moved and not _long_done and time - _start_time >= LONG_PRESS_TIME:
		_long_done = true
		recognized.emit(Gesture.LONG_PRESS)


func release(time: float) -> void:
	if not pressed:
		return
	pressed = false
	if _moved and not _stroked and time - _start_time <= SWIPE_TIME and _start.distance_to(_last) >= SWIPE_LENGTH:
		swipe_direction = _start.direction_to(_last)
		recognized.emit(Gesture.SWIPE)
	if _moved or _long_done:
		return
	var continues := _tap_zone == _zone and time - _last_tap <= REPEAT_WINDOW
	_taps = _taps + 1 if continues else 1
	_last_tap = time
	_tap_zone = _zone
	recognized.emit(Gesture.REPEATED if _taps >= REPEAT_COUNT else Gesture.TAP)


func cancel() -> void:
	pressed = false
