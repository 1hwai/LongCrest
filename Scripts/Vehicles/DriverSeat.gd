extends Interactable


func interact(player: CharacterBody3D) -> void:
	if player is LongCrestPlayer:
		(get_parent() as DriveableVehicle).enter(player)
