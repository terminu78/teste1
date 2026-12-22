class_name ExpressionData
extends Resource
## Pose do rosto. A boca é uma camada PNG do grupo "mouth".

@export var id: StringName
@export var mouth: StringName = &"mouth"
## Pálpebra: 0 aberta, 1 fechada.
@export_range(0.0, 1.0) var lid := 0.3
## Positivo levanta as sobrancelhas (px).
@export_range(-20.0, 20.0) var brow_raise := 0.0
## Positivo = preocupada ou tímida; negativo = brava (graus).
@export_range(-25.0, 25.0) var brow_tilt := 0.0
@export_range(0.0, 1.0) var blush := 0.4
## Tremor de riso no tronco (graus).
@export_range(0.0, 4.0) var wiggle := 0.0
@export_range(0.3, 10.0) var duration := 2.0
