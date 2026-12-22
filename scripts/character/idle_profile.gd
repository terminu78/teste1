class_name IdleProfile
extends Resource
## Ajustes da animação parada.

@export_range(1.0, 10.0) var breath_period := 3.8
@export_range(0.0, 0.05) var breath_scale := 0.009
@export_range(0.0, 10.0) var sway_degrees := 1.4
@export_range(1.0, 20.0) var sway_period := 6.3
@export_range(0.0, 3.0) var torso_sway_degrees := 0.5
@export_range(0.5, 10.0) var blink_min_interval := 2.0
@export_range(0.5, 15.0) var blink_max_interval := 5.5
@export_range(0.05, 1.0) var blink_duration := 0.18
@export_range(0.0, 1.0) var double_blink_chance := 0.15
## Escala vertical do PNG da pálpebra que fecha o olho por completo.
@export_range(0.5, 4.0) var lid_closed_scale := 1.0
## Pálpebra com o olho aberto (0 = toda aberta, 1 = fechada).
@export_range(0.0, 1.0) var lid_open := 0.3
