extends Node3D

@onready var animation_player = $AnimationPlayer
var camera: Camera3D
var is_open = false
var animation_name = "Armature|ArmatureAction"

# Transition/UI elements
var fade_overlay: ColorRect
var loading_screen: Control
var quit_confirmation: ConfirmationDialog
var button_label: Label  # Shows button name
var is_transitioning = false

# Cinematic camera
var camera_base_position: Vector3
var camera_base_rotation: Vector3
const CAMERA_MOUSE_INFLUENCE = 0.02  # How much mouse moves camera
const CAMERA_SMOOTH_SPEED = 3.0  # How smoothly camera follows
const CAMERA_MAX_OFFSET = 0.5  # Maximum camera offset in units
var camera_target_offset = Vector3.ZERO

# Collision layers
const CARTON_LAYER = 1  # Layer 1 for carton
const EGG_LAYER = 2     # Layer 2 for eggs

# List of egg names to check for hover (ordered left-to-right, top-to-bottom)
var egg_names = ["Credits Egg", "Continue Game Egg", "New Game Egg", "Settings Egg", "Achievements Egg", "Quit Egg"]
var egg_nodes = []

# Audio configuration - map egg names to audio file paths (DISABLED FOR NOW)
var egg_audio_files = {
	# "Credits Egg": "res://Main Menu/Assets/audio/hover_credits.ogg",
	# "Settings Egg": "res://Main Menu/Assets/audio/hover_settings.ogg",
	# "Continue Game Egg": "res://Main Menu/Assets/audio/hover_continue.ogg",
	# "Achievements Egg": "res://Main Menu/Assets/audio/hover_achievements.ogg",
	# "New Game Egg": "res://Main Menu/Assets/audio/hover_newgame.ogg",
	# "Quit Egg": "res://Main Menu/Assets/audio/hover_quit.ogg",
}

# Click sound (same for all eggs)
var egg_click_sound = "res://Main Menu/Assets/audio/click.ogg"

# Audio players
var hover_audio_player: AudioStreamPlayer
var click_audio_player: AudioStreamPlayer

# Click tracking - only register click if released on same egg
var mouse_pressed_on_egg = null  # Track which egg was pressed on
var mouse_pressed_on_carton = false  # Track if carton was pressed

# Gamepad/Keyboard navigation
var selected_egg_index = 0  # Currently selected egg for gamepad/keyboard
var navigation_enabled = true  # Enable keyboard/gamepad navigation

# Egg grid layout (3 columns x 2 rows)
const EGG_GRID_COLS = 3
const EGG_GRID_ROWS = 2

# Egg hover state
var currently_hovered_egg = null
var egg_original_positions = {}
var egg_bounce_time = {}
var egg_mesh_instances = {}  # Store the visual mesh for each egg

# Animation parameters for egg bounce
const HOVER_RISE_HEIGHT = 1.0     # How high eggs rise (much more dramatic!)
const RISE_DURATION = 0.4         # How long the rise takes
const FALL_DURATION = 0.3         # How long the fall takes
const BOUNCE_HEIGHT = 0.2         # Bigger bounce at the peak

func _ready():
	# Check if AnimationPlayer exists
	if animation_player == null:
		push_error("AnimationPlayer not found at path: AnimationPlayer")
		return
	
	# Make sure the animation doesn't loop
	if animation_player.has_animation(animation_name):
		var animation = animation_player.get_animation(animation_name)
		animation.loop_mode = Animation.LOOP_NONE
	else:
		push_error("Animation '%s' not found in AnimationPlayer" % animation_name)
		return
	
	# Setup BoneAttachment3D to follow the lid bone
	var bone_attachment_path = "Armature/Skeleton3D/Plane/BoneAttachment3D"
	if has_node(bone_attachment_path):
		var bone_attachment = get_node(bone_attachment_path)
		bone_attachment.bone_name = "lid"
		print("BoneAttachment3D configured to follow 'lid' bone")
	else:
		push_warning("BoneAttachment3D not found at path: ", bone_attachment_path)
		push_warning("Lid collision will not follow animation")
	
	# Get the camera
	camera = get_viewport().get_camera_3d()
	if camera == null:
		push_error("No camera found in the scene")
		return
	
	# Store camera's base position and rotation for cinematic movement
	camera_base_position = camera.global_position
	camera_base_rotation = camera.global_rotation
	
	# Create UI elements
	_create_fade_overlay()
	_create_loading_screen()
	_create_quit_confirmation()
	_create_button_label()
	
	# Setup audio players
	hover_audio_player = AudioStreamPlayer.new()
	add_child(hover_audio_player)
	hover_audio_player.bus = "Master"
	
	click_audio_player = AudioStreamPlayer.new()
	add_child(click_audio_player)
	click_audio_player.bus = "Master"
	
	print("Audio players initialized")
	
	# Find all egg nodes and store their original positions
	for egg_name in egg_names:
		if has_node(egg_name):
			var egg = get_node(egg_name)
			egg_nodes.append(egg)
			egg_original_positions[egg] = egg.position
			egg_bounce_time[egg] = 0.0
			print("Found egg: ", egg_name, " at position: ", egg.position)
			
			# Find the mesh instance inside the egg for visual animation
			var mesh_instance = _find_mesh_instance(egg)
			if mesh_instance:
				egg_mesh_instances[egg] = mesh_instance
				print("  - Found mesh instance: ", mesh_instance.name)
			else:
				print("  - WARNING: No MeshInstance3D found!")
			
			# Debug: Check if egg has collision
			if egg.has_node("StaticBody3D"):
				var static_body = egg.get_node("StaticBody3D")
				print("  - Has StaticBody3D, collision layers: ", static_body.collision_layer)
				print("  - Collision mask: ", static_body.collision_mask)
			else:
				print("  - WARNING: No StaticBody3D found!")
		else:
			push_warning("Egg node not found: %s" % egg_name)
	
	print("Found %d eggs" % egg_nodes.size())
	print("Egg collision layer should be: ", 1 << (EGG_LAYER - 1), " (Layer 2)")
	print("Carton collision layer should be: ", 1 << (CARTON_LAYER - 1), " (Layer 1)")

func _find_mesh_instance(node: Node) -> MeshInstance3D:
	# Recursively search for MeshInstance3D in children
	if node is MeshInstance3D:
		return node
	
	for child in node.get_children():
		var result = _find_mesh_instance(child)
		if result:
			return result
	
	return null

func _input(event):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			# Mouse button pressed down
			_handle_mouse_press()
		else:
			# Mouse button released
			_handle_mouse_release()

func _handle_mouse_press():
	if camera == null:
		return
	
	# Get mouse position
	var mouse_pos = get_viewport().get_mouse_position()
	
	# Create ray from camera through mouse position
	var from = camera.project_ray_origin(mouse_pos)
	var to = from + camera.project_ray_normal(mouse_pos) * 1000.0
	
	var space_state = get_world_3d().direct_space_state
	
	# Check if pressing on eggs first (Layer 2) when carton is open
	var mostly_open = is_animation_mostly_open()
	
	if mostly_open:
		var egg_query = PhysicsRayQueryParameters3D.create(from, to)
		egg_query.collide_with_areas = false
		egg_query.collide_with_bodies = true
		egg_query.collision_mask = 1 << (EGG_LAYER - 1)
		
		var egg_result = space_state.intersect_ray(egg_query)
		
		if egg_result:
			var collider = egg_result.collider
			if collider:
				for egg in egg_nodes:
					if egg.is_ancestor_of(collider) or collider == egg:
						mouse_pressed_on_egg = egg
						print("Mouse pressed on egg: ", egg.name)
						return
	
	# Check if pressing on carton (Layer 1)
	var carton_query = PhysicsRayQueryParameters3D.create(from, to)
	carton_query.collide_with_areas = false
	carton_query.collide_with_bodies = true
	carton_query.collision_mask = 1 << (CARTON_LAYER - 1)
	
	var carton_result = space_state.intersect_ray(carton_query)
	
	if carton_result:
		var collider = carton_result.collider
		if collider and is_ancestor_of(collider):
			mouse_pressed_on_carton = true
			mouse_pressed_on_egg = null
			print("Mouse pressed on carton")
			return
	
	mouse_pressed_on_egg = null
	mouse_pressed_on_carton = false

func _handle_mouse_release():
	if camera == null:
		return
	
	print("\n=== MOUSE RELEASE ===")
	print("Was pressed on egg: ", mouse_pressed_on_egg.name if mouse_pressed_on_egg else "none")
	print("Was pressed on carton: ", mouse_pressed_on_carton)
	
	# Get mouse position at release
	var mouse_pos = get_viewport().get_mouse_position()
	
	# Create ray from camera through mouse position
	var from = camera.project_ray_origin(mouse_pos)
	var to = from + camera.project_ray_normal(mouse_pos) * 1000.0
	
	var space_state = get_world_3d().direct_space_state
	
	# Check if releasing on eggs first (Layer 2) when carton is open
	var mostly_open = is_animation_mostly_open()
	
	if mostly_open and mouse_pressed_on_egg != null and mouse_pressed_on_egg is Node3D:
		var egg_query = PhysicsRayQueryParameters3D.create(from, to)
		egg_query.collide_with_areas = false
		egg_query.collide_with_bodies = true
		egg_query.collision_mask = 1 << (EGG_LAYER - 1)
		
		var egg_result = space_state.intersect_ray(egg_query)
		
		if egg_result:
			var collider = egg_result.collider
			if collider:
				for egg in egg_nodes:
					if egg.is_ancestor_of(collider) or collider == egg:
						# Check if released on same egg that was pressed
						if mouse_pressed_on_egg != null and egg == mouse_pressed_on_egg:
							print("Click confirmed on egg: ", egg.name)
							_on_egg_clicked(egg)
							mouse_pressed_on_egg = null
							return
						else:
							print("Released on different egg - click cancelled")
							mouse_pressed_on_egg = null
							return
	
	# Check if releasing on carton (Layer 1)
	if mouse_pressed_on_carton:
		var carton_query = PhysicsRayQueryParameters3D.create(from, to)
		carton_query.collide_with_areas = false
		carton_query.collide_with_bodies = true
		carton_query.collision_mask = 1 << (CARTON_LAYER - 1)
		
		var carton_result = space_state.intersect_ray(carton_query)
		
		if carton_result:
			var collider = carton_result.collider
			if collider and is_ancestor_of(collider):
				print("Click confirmed on carton")
				toggle_carton()
				mouse_pressed_on_egg = null
				mouse_pressed_on_carton = false
				return
		
		print("Released off carton - click cancelled")
	
	mouse_pressed_on_egg = null
	mouse_pressed_on_carton = false
	print("Click cancelled - released on nothing")

func toggle_carton():
	# Resume if paused
	if not animation_player.is_playing() and animation_player.current_animation:
		var current_pos = animation_player.current_animation_position
		
		# Determine direction based on current state
		if is_open:
			# Close from current position
			animation_player.play_backwards(animation_name)
			animation_player.seek(current_pos, true)
			is_open = false
		else:
			# Open from current position  
			animation_player.play(animation_name)
			animation_player.seek(current_pos, true)
			is_open = true
	# Can interrupt at any time - just reverse direction
	elif animation_player.is_playing():
		# Get current position
		var current_pos = animation_player.current_animation_position
		
		# Reverse direction
		if is_open:
			# Was opening, now close
			animation_player.play_backwards(animation_name)
			animation_player.seek(current_pos, true)
			is_open = false
		else:
			# Was closing, now open
			animation_player.play(animation_name)
			animation_player.seek(current_pos, true)
			is_open = true
	else:
		# Start new animation from beginning
		if is_open:
			# Close the carton
			animation_player.play_backwards(animation_name)
			is_open = false
		else:
			# Open the carton
			animation_player.play(animation_name)
			is_open = true
	
	# Wait for animation to finish and hold at final position
	await animation_player.animation_finished
	
	# Keep animation at final position
	if is_open:
		# Hold at last frame
		animation_player.seek(animation_player.current_animation_length, true)
		animation_player.pause()
		
		# Auto-select first egg for gamepad users when opening
		if egg_nodes.size() > 0:
			selected_egg_index = 0
			var first_egg = egg_nodes[0]
			if currently_hovered_egg != first_egg:
				if currently_hovered_egg != null:
					_on_egg_hover_exit(currently_hovered_egg)
				_on_egg_hover_enter(first_egg)
				currently_hovered_egg = first_egg
	else:
		# Hold at first frame
		animation_player.seek(0.0, true)
		animation_player.pause()
		
		# Clear selection when closing
		if currently_hovered_egg != null:
			_on_egg_hover_exit(currently_hovered_egg)
			currently_hovered_egg = null

func is_animation_mostly_open() -> bool:
	# Use is_open state directly - it's more reliable
	if is_open:
		return true
	
	# During animation, check if we're past 50%
	if animation_player and animation_player.is_playing():
		var current_pos = animation_player.current_animation_position
		var total_length = animation_player.current_animation_length
		if total_length > 0:
			return current_pos >= total_length * 0.5
	
	return false

func _on_egg_clicked(egg):
	print("Clicked on egg: ", egg.name)
	
	# Play click sound
	if ResourceLoader.exists(egg_click_sound):
		var audio_stream = load(egg_click_sound)
		click_audio_player.stream = audio_stream
		click_audio_player.play()
		print("  - Playing click audio")
	else:
		print("  - WARNING: Click audio file not found: ", egg_click_sound)
	
	# Execute action based on egg
	match egg.name:
		"New Game Egg":
			print("  -> Starting new game...")
			_start_new_game()
		"Continue Game Egg":
			print("  -> Loading saved game...")
			_continue_game()
		"Settings Egg":
			print("  -> Opening settings...")
			_open_settings()
		"Achievements Egg":
			print("  -> Showing achievements...")
			_open_achievements()
		"Credits Egg":
			print("  -> Rolling credits...")
			_open_credits()
		"Quit Egg":
			print("  -> Quitting game...")
			_quit_game()

func _start_new_game():
	if is_transitioning:
		return
	_fade_to_scene("res://Game/Scenes/game.tscn", "Starting New Game...")

func _continue_game():
	if is_transitioning:
		return
	# Check if save file exists
	if FileAccess.file_exists("user://savegame.save"):
		_fade_to_scene("res://Game/Scenes/game.tscn", "Loading Save Game...")
	else:
		print("No save file found - starting new game")
		_start_new_game()

func _open_settings():
	if is_transitioning:
		return
	_fade_to_scene("res://Game/Scenes/settings.tscn", "Loading Settings...")

func _open_achievements():
	if is_transitioning:
		return
	_fade_to_scene("res://Game/Scenes/achievements.tscn", "Loading Achievements...")

func _open_credits():
	if is_transitioning:
		return
	_fade_to_scene("res://Game/Scenes/credits.tscn", "Loading Credits...")

func _quit_game():
	# Show confirmation dialog
	quit_confirmation.popup_centered()

func _create_fade_overlay():
	# Create full-screen black overlay for fade transitions
	fade_overlay = ColorRect.new()
	fade_overlay.color = Color.BLACK
	fade_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_overlay.modulate.a = 0.0  # Start transparent
	
	# Add to root so it's on top of everything
	get_tree().root.add_child(fade_overlay)

func _create_loading_screen():
	# Create loading screen overlay
	loading_screen = Control.new()
	loading_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	loading_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	loading_screen.visible = false
	
	# Background
	var bg = ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	loading_screen.add_child(bg)
	
	# Loading text
	var label = Label.new()
	label.text = "Loading..."
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.set_anchors_preset(Control.PRESET_CENTER)
	label.position = Vector2(-100, -25)
	label.size = Vector2(200, 50)
	label.add_theme_font_size_override("font_size", 32)
	loading_screen.add_child(label)
	
	get_tree().root.add_child(loading_screen)

func _create_quit_confirmation():
	# Create quit confirmation dialog
	quit_confirmation = ConfirmationDialog.new()
	quit_confirmation.dialog_text = "Are you sure you want to quit?"
	quit_confirmation.title = "Quit Game"
	quit_confirmation.initial_position = Window.WINDOW_INITIAL_POSITION_CENTER_MAIN_WINDOW_SCREEN
	
	# Connect signals
	quit_confirmation.confirmed.connect(_on_quit_confirmed)
	quit_confirmation.canceled.connect(_on_quit_canceled)
	
	get_tree().root.add_child(quit_confirmation)

func _create_button_label():
	# Create label to show button names
	button_label = Label.new()
	button_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	
	# Position at bottom center of screen
	button_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	button_label.position = Vector2(-200, -100)  # Offset from bottom
	button_label.size = Vector2(400, 60)
	
	# Styling
	button_label.add_theme_font_size_override("font_size", 32)
	button_label.modulate = Color(1, 1, 1, 0)  # Start invisible
	
	get_tree().root.add_child(button_label)

func _on_quit_confirmed():
	print("Quit confirmed - exiting...")
	_fade_out_and_quit()

func _on_quit_canceled():
	print("Quit canceled")

func _fade_to_scene(scene_path: String, loading_text: String = "Loading..."):
	if is_transitioning:
		return
	
	is_transitioning = true
	
	# Update loading screen text
	if loading_screen and loading_screen.get_child_count() > 1:
		var label = loading_screen.get_child(1) as Label
		if label:
			label.text = loading_text
	
	# Fade out
	var tween = create_tween()
	tween.tween_property(fade_overlay, "modulate:a", 1.0, 0.5)
	await tween.finished
	
	# Show loading screen
	if loading_screen:
		loading_screen.visible = true
	
	# Small delay for loading screen to be visible
	await get_tree().create_timer(0.3).timeout
	
	# Change scene
	var error = get_tree().change_scene_to_file(scene_path)
	if error != OK:
		print("Error loading scene: ", scene_path)
		print("Scene doesn't exist yet - staying on menu")
		
		# Hide loading screen
		if loading_screen:
			loading_screen.visible = false
		
		# Fade back in
		var fade_in_tween = create_tween()
		fade_in_tween.tween_property(fade_overlay, "modulate:a", 0.0, 0.5)
		await fade_in_tween.finished
		
		is_transitioning = false

func _fade_out_and_quit():
	# Fade to black then quit
	var tween = create_tween()
	tween.tween_property(fade_overlay, "modulate:a", 1.0, 0.5)
	await tween.finished
	
	await get_tree().create_timer(0.2).timeout
	get_tree().quit()

func _process(delta):
	if camera == null:
		return
	
	# Update cinematic camera
	_update_cinematic_camera(delta)
	
	# Handle gamepad/keyboard navigation
	_handle_gamepad_navigation()
	
	# Check for egg hover (mouse)
	var mouse_pos = get_viewport().get_mouse_position()
	var from = camera.project_ray_origin(mouse_pos)
	var to = from + camera.project_ray_normal(mouse_pos) * 1000.0
	
	var space_state = get_world_3d().direct_space_state
	var hovered_egg = null
	
	var is_mostly_open = is_animation_mostly_open()
	
	# Only check egg hover when carton is mostly open
	if is_mostly_open:
		var egg_query = PhysicsRayQueryParameters3D.create(from, to)
		egg_query.collide_with_areas = false
		egg_query.collide_with_bodies = true
		egg_query.collision_mask = 1 << (EGG_LAYER - 1)
		
		var egg_result = space_state.intersect_ray(egg_query)
		
		if egg_result:
			var collider = egg_result.collider
			
			if collider:
				for egg in egg_nodes:
					if egg.is_ancestor_of(collider) or collider == egg:
						hovered_egg = egg
						break
	
	# Handle hover state changes (only update if mouse is actually over something OR if explicitly clearing)
	# This prevents mouse from canceling gamepad selection when not hovering
	if hovered_egg != currently_hovered_egg:
		# Mouse is hovering a new egg - take over from gamepad
		if hovered_egg != null:
			if currently_hovered_egg != null:
				print("Hover EXIT: ", currently_hovered_egg.name)
				_on_egg_hover_exit(currently_hovered_egg)
			
			print("Hover ENTER (mouse): ", hovered_egg.name, " - Y position: ", hovered_egg.position.y)
			_on_egg_hover_enter(hovered_egg)
			currently_hovered_egg = hovered_egg
		# Mouse moved away - only clear if there was a mouse hover (not gamepad selection)
		elif currently_hovered_egg != null and hovered_egg == null:
			# Check if mouse actually moved (to distinguish from gamepad)
			# Only clear hover if we detect actual mouse movement away from eggs
			var mouse_moved_recently = Input.get_last_mouse_velocity().length() > 0.1
			if mouse_moved_recently:
				print("Hover EXIT (mouse moved away): ", currently_hovered_egg.name)
				_on_egg_hover_exit(currently_hovered_egg)
				currently_hovered_egg = null
	
	# Update egg animations
	for egg in egg_nodes:
		_update_egg_animation(egg, delta)

func _get_parent_chain(node: Node) -> String:
	var chain = node.name
	var current = node.get_parent()
	while current != null:
		chain = current.name + " -> " + chain
		current = current.get_parent()
	return chain

func _on_egg_hover_enter(egg):
	print("Hovering over egg: ", egg.name)
	egg_bounce_time[egg] = 0.0
	
	# Update button label
	_update_button_label(egg.name)
	
	# Play hover audio if configured for this egg (DISABLED FOR NOW)
	# if egg_audio_files.has(egg.name):
	# 	var audio_path = egg_audio_files[egg.name]
	# 	if ResourceLoader.exists(audio_path):
	# 		var audio_stream = load(audio_path)
	# 		hover_audio_player.stream = audio_stream
	# 		hover_audio_player.play()
	# 		print("  - Playing hover audio: ", audio_path)
	# 	else:
	# 		print("  - WARNING: Hover audio file not found: ", audio_path)

func _on_egg_hover_exit(egg):
	# Egg will smoothly return to original position
	print("Stopped hovering egg: ", egg.name)
	
	# Hide button label
	_hide_button_label()

func _update_button_label(egg_name: String):
	if not button_label:
		return
	
	# Convert egg name to readable button text
	var button_text = ""
	match egg_name:
		"New Game Egg":
			button_text = "New Game"
		"Continue Game Egg":
			button_text = "Continue"
		"Settings Egg":
			button_text = "Settings"
		"Achievements Egg":
			button_text = "Achievements"
		"Credits Egg":
			button_text = "Credits"
		"Quit Egg":
			button_text = "Quit"
	
	button_label.text = button_text
	
	# Fade in label
	var tween = create_tween()
	tween.tween_property(button_label, "modulate:a", 1.0, 0.2)

func _hide_button_label():
	if not button_label:
		return
	
	# Fade out label
	var tween = create_tween()
	tween.tween_property(button_label, "modulate:a", 0.0, 0.2)

func _update_egg_animation(egg, delta):
	var is_hovered = (egg == currently_hovered_egg)
	
	# Get the mesh instance for this egg
	var mesh_instance = egg_mesh_instances.get(egg)
	if not mesh_instance:
		return  # No mesh found, skip animation
	
	if is_hovered:
		# Animate rise and bounce
		egg_bounce_time[egg] += delta
		var time = egg_bounce_time[egg]
		
		# Rise up smoothly with ease-out (POSITIVE Y to go UP!)
		var rise_progress = min(time / RISE_DURATION, 1.0)
		var rise_offset = HOVER_RISE_HEIGHT * ease(rise_progress, -0.5)  # Positive for upward
		
		# Add bouncy sine wave at the peak
		var bounce_offset = 0.0
		if time > RISE_DURATION:
			var bounce_time = time - RISE_DURATION
			bounce_offset = sin(bounce_time * 10.0) * BOUNCE_HEIGHT * exp(-bounce_time * 3.0)  # Positive
		
		# Move only the visual mesh, collision stays in place
		var new_y = rise_offset + bounce_offset
		mesh_instance.position.y = new_y
	else:
		# Return to original position smoothly (faster fall)
		var current_y = mesh_instance.position.y
		if abs(current_y) > 0.001:
			mesh_instance.position.y = lerp(current_y, 0.0, delta * 12.0)
		else:
			mesh_instance.position.y = 0.0
		
		egg_bounce_time[egg] = 0.0

func _handle_gamepad_navigation():
	if not navigation_enabled or egg_nodes.size() == 0:
		return
	
	var carton_is_open = is_animation_mostly_open()
	
	# If carton is closed, any button press opens it
	if not carton_is_open:
		if Input.is_action_just_pressed("ui_accept") or \
		   Input.is_action_just_pressed("ui_up") or \
		   Input.is_action_just_pressed("ui_down") or \
		   Input.is_action_just_pressed("ui_left") or \
		   Input.is_action_just_pressed("ui_right") or \
		   Input.is_action_just_pressed("ui_cancel"):
			print("Gamepad opening carton")
			toggle_carton()
		return
	
	# Carton is open - handle egg navigation using spatial raycasting
	var nav_direction = Vector3.ZERO
	
	if Input.is_action_just_pressed("ui_left"):
		nav_direction = Vector3.LEFT
	elif Input.is_action_just_pressed("ui_right"):
		nav_direction = Vector3.RIGHT
	elif Input.is_action_just_pressed("ui_up"):
		nav_direction = Vector3.FORWARD  # Toward camera (inverted fix)
	elif Input.is_action_just_pressed("ui_down"):
		nav_direction = Vector3.BACK  # Away from camera (inverted fix)
	
	if nav_direction != Vector3.ZERO:
		var current_egg = egg_nodes[selected_egg_index] if selected_egg_index < egg_nodes.size() else null
		var next_egg = _find_closest_egg_in_direction(current_egg, nav_direction)
		
		# If no egg found in that direction, wrap around to opposite side
		if next_egg == null:
			next_egg = _find_closest_egg_in_direction(current_egg, -nav_direction)
		
		if next_egg != null:
			# Update selection
			for i in range(egg_nodes.size()):
				if egg_nodes[i] == next_egg:
					selected_egg_index = i
					break
			
			# Hover the selected egg
			if next_egg != currently_hovered_egg:
				if currently_hovered_egg != null:
					_on_egg_hover_exit(currently_hovered_egg)
				_on_egg_hover_enter(next_egg)
				currently_hovered_egg = next_egg
				print("Navigated to: ", next_egg.name)
	
	# Handle A button / Enter / Space - Activate
	if Input.is_action_just_pressed("ui_accept"):
		if currently_hovered_egg != null:
			print("Gamepad activated egg: ", currently_hovered_egg.name)
			_on_egg_clicked(currently_hovered_egg)
	
	# Handle B button / Escape - Close carton
	if Input.is_action_just_pressed("ui_cancel"):
		print("Gamepad closing carton")
		toggle_carton()

func _find_closest_egg_in_direction(from_egg, direction: Vector3):
	if from_egg == null:
		return egg_nodes[0] if egg_nodes.size() > 0 else null
	
	var from_pos = from_egg.global_position
	var best_egg = null
	var best_score = -999999.0
	
	for egg in egg_nodes:
		if egg == from_egg:
			continue  # Skip current egg
		
		var to_pos = egg.global_position
		var to_egg_vec = (to_pos - from_pos).normalized()
		
		# Calculate how aligned this egg is with our desired direction
		var dot_product = to_egg_vec.dot(direction)
		
		# Only consider eggs that are generally in the right direction (dot > 0.3)
		if dot_product > 0.3:
			# Calculate distance
			var distance = from_pos.distance_to(to_pos)
			
			# Score: favor alignment and closeness
			# Higher dot product = more aligned (max 1.0)
			# Divide by distance so closer eggs score higher
			var score = dot_product * 100.0 / distance
			
			if score > best_score:
				best_score = score
				best_egg = egg
	
	return best_egg

func _update_cinematic_camera(delta):
	# Get normalized mouse position (-1 to 1)
	var viewport_size = get_viewport().get_visible_rect().size
	var mouse_pos = get_viewport().get_mouse_position()
	
	var normalized_x = (mouse_pos.x / viewport_size.x - 0.5) * 2.0
	var normalized_y = (mouse_pos.y / viewport_size.y - 0.5) * 2.0
	
	# Calculate target offset based on mouse position
	camera_target_offset.x = -normalized_x * CAMERA_MOUSE_INFLUENCE
	camera_target_offset.y = normalized_y * CAMERA_MOUSE_INFLUENCE
	
	# Clamp to max offset
	camera_target_offset = camera_target_offset.limit_length(CAMERA_MAX_OFFSET)
	
	# Get current offset from base position
	var current_offset = camera.global_position - camera_base_position
	
	# Smoothly interpolate to target offset
	var new_offset = current_offset.lerp(camera_target_offset, delta * CAMERA_SMOOTH_SPEED)
	
	# Apply offset to camera
	camera.global_position = camera_base_position + new_offset
	
	# Subtle rotation toward mouse (optional - makes it feel more dynamic)
	var target_rotation = camera_base_rotation
	target_rotation.y += normalized_x * 0.02  # Slight yaw
	target_rotation.x += -normalized_y * 0.02  # Slight pitch
	
	# Smoothly interpolate rotation
	camera.global_rotation = camera.global_rotation.lerp(target_rotation, delta * CAMERA_SMOOTH_SPEED)
