extends Node3D

# This is your main game scene
# Add your game logic here

func _ready():
	print("Game scene loaded!")
	
	# Load save data if continuing
	_load_save_if_exists()

func _load_save_if_exists():
	if FileAccess.file_exists("user://savegame.save"):
		print("Loading save data...")
		# Implement your save loading logic here
		# var save_file = FileAccess.open("user://savegame.save", FileAccess.READ)
		# var save_data = save_file.get_var()
		# save_file.close()
	else:
		print("Starting fresh game")

func _input(event):
	# ESC to return to menu (for testing)
	if event.is_action_pressed("ui_cancel"):
		get_tree().change_scene_to_file("res://Main Menu/Hub.tscn")
