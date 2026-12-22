class_name AgilitySystem
extends Node
## Agilidade de 0 a 100. Em 100, libera o espacate para sempre.

signal changed(value: float)
signal unlocked

const FULL := 100.0
const STRETCH := 10.0
const DODGE := 1.0
const PILLOW := 3.0

var value := 0.0


func is_unlocked() -> bool:
	return value >= FULL


func add(amount: float) -> void:
	if not is_finite(amount) or amount <= 0.0 or is_unlocked():
		return
	value = minf(value + amount, FULL)
	changed.emit(value)
	if is_unlocked():
		unlocked.emit()


## Usado ao carregar o save: não comemora de novo.
func restore(saved: float) -> void:
	value = clampf(saved, 0.0, FULL) if is_finite(saved) else 0.0
	changed.emit(value)
