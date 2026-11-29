extends Node

# Keeps the garage model workers honest at shutdown. The engine waits for pool
# tasks before it frees the scene, so a quarter-second build still running when
# the player closes the game has to stop between steps instead of touching
# nodes and materials that are already coming apart.

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _exit_tree() -> void:
	CarBuild.shutdown()
