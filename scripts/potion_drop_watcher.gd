extends Node
## Autoload: gives EVERY enemy kill the health-potion roll (DataChips.potion_drop_chance, set on health_hud.gd), bosses included,
## without editing each enemy or car. It listens for any node with a `defeated` signal (car_enemy_base.gd enemies, every
## *_boss.gd, the Forest Monster, mimics, ...) and rolls once when it fires. Kills that already rolled through
## DataChips.on_enemy_defeated / custom chip code are marked (meta _potion_rolled), so nothing rolls twice.

const DataChips := preload("res://scripts/data_chips.gd")

func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)

func _on_node_added(n: Node) -> void:
	if not (n is Node3D) or n.get_script() == null or not n.has_signal(&"defeated"):
		return
	if not n.is_connected(&"defeated", _on_defeated.bind(n)):
		n.connect(&"defeated", _on_defeated.bind(n))

## `defeated` passes the enemy; the bound node comes last, so take whichever arg is the node.
func _on_defeated(a = null, b = null) -> void:
	var e = b if b != null else a
	if e is Node3D:
		DataChips.roll_potion_for(e)
