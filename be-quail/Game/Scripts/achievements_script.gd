extends Control

var achievements = [
	{"name": "First Steps", "desc": "Complete the tutorial", "unlocked": false},
	{"name": "Explorer", "desc": "Discover 10 locations", "unlocked": false},
	{"name": "Champion", "desc": "Win your first battle", "unlocked": false},
	{"name": "Collector", "desc": "Collect 100 items", "unlocked": false},
	{"name": "Master", "desc": "Reach level 50", "unlocked": false},
]

func _ready():
	print("Achievements scene loaded")
	_load_achievements()
	_populate_achievements()

func _load_achievements():
	# Load achievement progress
	if FileAccess.file_exists("user://achievements.save"):
		var achieve_file = FileAccess.open("user://achievements.save", FileAccess.READ)
		var saved_achievements = achieve_file.get_var()
		achieve_file.close()
		
		# Update unlocked status
		for i in range(min(achievements.size(), saved_achievements.size())):
			achievements[i].unlocked = saved_achievements[i].unlocked

func _populate_achievements():
	var list = $VBoxContainer/ScrollContainer/AchievementsList
	
	# Clear existing
	for child in list.get_children():
		child.queue_free()
	
	# Add achievements
	for achievement in achievements:
		var panel = PanelContainer.new()
		var hbox = HBoxContainer.new()
		
		# Checkbox/indicator
		var check = CheckBox.new()
		check.disabled = true
		check.button_pressed = achievement.unlocked
		hbox.add_child(check)
		
		# Achievement info
		var vbox = VBoxContainer.new()
		var name_label = Label.new()
		name_label.text = achievement.name
		var desc_label = Label.new()
		desc_label.text = achievement.desc
		desc_label.modulate = Color(0.7, 0.7, 0.7, 1)
		
		vbox.add_child(name_label)
		vbox.add_child(desc_label)
		hbox.add_child(vbox)
		
		panel.add_child(hbox)
		list.add_child(panel)

func _on_back_pressed():
	get_tree().change_scene_to_file("res://Main Menu/Hub.tscn")
