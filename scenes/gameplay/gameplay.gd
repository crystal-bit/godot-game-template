extends Node

var t := 0.0


func _ready() -> void:
	var scene_data = GGT.get_current_scene_data()
	print("[GGT/Gameplay] scene params are ", scene_data.params)
	if DebugMenu != null: # need to check as DebugMenu is not available on release builds
		DebugMenu.update_settings_label() # this is just to show the correct 3D scaling option in the advanced section

	if GGT.is_changing_scene(): # this will be false if starting the scene with "Run current scene" or F6 shortcut
		move_objects(0.0) # update positions in order to avoid a sudden layout shift (due to _process not working during scene changes)
		await GGT.scene_transition_finished

	print("[GGT/Gameplay] scene transition animation finished")


func _process(delta: float) -> void:
	t += delta
	move_objects(delta)


func move_objects(delta: float):
	var size = get_viewport().get_visible_rect().size
	t += delta * 1.5
	$MeshInstance3D.rotation.x += delta
	$MeshInstance3D.rotation.y += delta
	$Sprite2D.position.x = size.x * 0.7 + 100.0 * sin(t)
	$Sprite2D.position.y = size.y / 2.0 + 70.0 * sin(t*1.5)
