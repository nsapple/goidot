extends Control

func _ready():
	print("Settings scene loaded")
	_load_settings()

func _load_settings():
	# Load saved settings
	if FileAccess.file_exists("user://settings.save"):
		var settings_file = FileAccess.open("user://settings.save", FileAccess.READ)
		var settings_data = settings_file.get_var()
		settings_file.close()
		
		# Apply settings
		if "volume" in settings_data:
			$VBoxContainer/VolumeSlider.value = settings_data.volume
		if "fullscreen" in settings_data:
			$VBoxContainer/FullscreenCheck.button_pressed = settings_data.fullscreen

func _save_settings():
	var settings_data = {
		"volume": $VBoxContainer/VolumeSlider.value,
		"fullscreen": $VBoxContainer/FullscreenCheck.button_pressed
	}
	
	var settings_file = FileAccess.open("user://settings.save", FileAccess.WRITE)
	settings_file.store_var(settings_data)
	settings_file.close()

func _on_volume_changed(value):
	# Adjust master volume
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Master"), linear_to_db(value / 100.0))
	_save_settings()

func _on_fullscreen_toggled(pressed):
	if pressed:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	_save_settings()

func _on_back_pressed():
	get_tree().change_scene_to_file("res://Main Menu/Hub.tscn")
