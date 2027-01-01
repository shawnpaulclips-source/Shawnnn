extends Spike
## Snaps if you miss. Goes in easily if you don't.


func _ready() -> void:
	build("pencil", "Pencil", 0.02)
	set_spike(0.15, 0.03)
