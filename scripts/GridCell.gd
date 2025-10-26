# scripts/GridCell.gd
extends RefCounted
class_name GridCell

# Types: "empty", "heat", "cold", "conductor", "insulator", "sensor"
var type: String = "empty"
var temperature: float = 0.5  # 0.0 cold -> 1.0 hot
var next_temperature: float = 0.5
var target_temp: float = 0.5    # used only for sensors (in 0..1)
var sensor_health: float = 100.0 # health ticks before fail

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass
