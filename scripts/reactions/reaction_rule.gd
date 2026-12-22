class_name ReactionRule
extends Resource
## Uma reação possível. Listas vazias aceitam qualquer valor.

enum MoodEffect { NONE, ANNOY, CALM }

@export var zones: Array[StringName] = []
@export var gestures: Array[GestureRecognizer.Gesture] = []
@export var moods: Array[MoodState.Mood] = []
@export_range(0, 100) var min_affection := 0
@export_range(0, 100) var max_affection := 100
@export var expression: StringName
## Chaves de tradução; uma é sorteada.
@export var lines: Array[StringName] = []
@export var mood_effect := MoodEffect.NONE


func matches(zone: StringName, gesture: GestureRecognizer.Gesture, mood: MoodState.Mood, affection: float) -> bool:
	return (zones.is_empty() or zones.has(zone)) \
		and (gestures.is_empty() or gestures.has(gesture)) \
		and matches_state(mood, affection)


func matches_state(mood: MoodState.Mood, affection: float) -> bool:
	# Arredonda para baixo: 29,9 ainda pertence à faixa que termina em 29.
	var level := floori(affection)
	return (moods.is_empty() or moods.has(mood)) and level >= min_affection and level <= max_affection
