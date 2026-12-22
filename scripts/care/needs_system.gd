class_name NeedsSystem
extends Node
## Quatro necessidades de 0 a 100. No zero elas apenas param: ela nunca morre.

signal changed(need: Need, value: float)
signal woke_up

enum Need { HUNGER, HYGIENE, ENERGY, CARE }

const KEYS: Array[StringName] = [&"hunger", &"hygiene", &"energy", &"care"]
const START := 70.0
const FULL := 100.0
const HOUR := 3600.0
## Horas para ir de 100 a 0.
const HOURS_TO_EMPTY: Array[float] = [10.0, 24.0, 14.0, 16.0]
const HOURS_TO_REST := 6.0
## Dormindo, as outras necessidades caem mais devagar.
const SLEEP_FACTOR := 0.5
const TICK := 1.0

var sleeping := false
var _values: Array[float] = [START, START, START, START]
var _elapsed := 0.0


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= TICK:
		advance(_elapsed)
		_elapsed = 0.0


func value(need: Need) -> float:
	return _values[need]


func add(need: Need, amount: float) -> void:
	set_value(need, _values[need] + amount)


func set_value(need: Need, amount: float) -> void:
	if not is_finite(amount):
		return
	var clamped := clampf(amount, 0.0, FULL)
	if clamped != _values[need]:
		_values[need] = clamped
		changed.emit(need, clamped)


func lowest() -> Need:
	var result := Need.HUNGER
	for need: Need in Need.values():
		if _values[need] < _values[result]:
			result = need
	return result


## Passa o tempo, com o jogo aberto ou fechado. Acorda sozinha ao descansar.
func advance(seconds: float) -> void:
	if not is_finite(seconds) or seconds <= 0.0:
		return
	if sleeping:
		var to_full := (FULL - _values[Need.ENERGY]) / FULL * HOURS_TO_REST * HOUR
		var asleep := minf(seconds, to_full)
		_decay(asleep * SLEEP_FACTOR, false)
		add(Need.ENERGY, asleep / (HOURS_TO_REST * HOUR) * FULL)
		seconds -= asleep
		if asleep < to_full:
			return
		set_value(Need.ENERGY, FULL)
		sleeping = false
		woke_up.emit()
	_decay(seconds, true)


func _decay(seconds: float, with_energy: bool) -> void:
	for need: Need in Need.values():
		if need != Need.ENERGY or with_energy:
			add(need, -seconds / (HOURS_TO_EMPTY[need] * HOUR) * FULL)
