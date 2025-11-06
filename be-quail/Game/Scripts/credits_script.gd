extends Control

const SCROLL_SPEED = 30.0  # Pixels per second

func _ready():
	print("Credits scene loaded")
	# Start scroll from bottom
	$ScrollContainer.scroll_vertical = 0

func _process(delta):
	# Auto-scroll credits
	var scroll = $ScrollContainer
	scroll.scroll_vertical += SCROLL_SPEED * delta
	
	# Loop back to top when reaching end
	var max_scroll = scroll.get_v_scroll_bar().max_value
	if scroll.scroll_vertical >= max_scroll:
		scroll.scroll_vertical = 0

func _on_back_pressed():
	get_tree().change_scene_to_file("res://Main Menu/Hub.tscn")

func _input(event):
	# ESC also goes back
	if event.is_action_pressed("ui_cancel"):
		_on_back_pressed()
