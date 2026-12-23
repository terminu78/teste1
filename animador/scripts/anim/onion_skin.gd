class_name OnionSkin
extends RefCounted
## Quadros "fantasma" (anteriores em vermelho, seguintes em verde) para guiar
## a animação. Função pura: devolve só frame + opacidade + cor.


static func ghosts(current: int, before: int, after: int, length: int, loop: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	before = clampi(before, 0, 8)
	after = clampi(after, 0, 8)
	for i in range(1, before + 1):
		_add(out, current - i, i, before, Color(1, 0.3, 0.3), length, loop, current)
	for i in range(1, after + 1):
		_add(out, current + i, i, after, Color(0.3, 1, 0.4), length, loop, current)
	return out


static func _add(out: Array[Dictionary], f: int, step: int, max_steps: int, tint: Color, length: int, loop: bool, current: int) -> void:
	if loop and length > 0:
		f = posmod(f, length)
	if f < 0 or f >= length or f == current:
		return
	out.append({"frame": f, "alpha": 0.5 * (1.0 - float(step - 1) / float(max_steps)), "tint": tint})
