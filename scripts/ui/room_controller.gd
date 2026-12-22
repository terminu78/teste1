class_name RoomController
extends Node
## Alterna entre a sala (nós do grupo `living_room`) e o quarto.

signal changed(bedroom: bool)

@export var bedroom: Node2D

var in_bedroom := false


func toggle() -> void:
	set_bedroom(not in_bedroom)


func set_bedroom(on: bool) -> void:
	in_bedroom = on
	bedroom.visible = on
	for node: Node2D in get_tree().get_nodes_in_group(&"living_room"):
		node.visible = not on
	changed.emit(on)
