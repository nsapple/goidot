extends CanvasLayer
## BeQuail Debug Overlay — Godot 4.5 compatible performance HUD

@onready var label: Label = $Panel/Label
@export var update_rate := 0.25
var time_accum := 0.0

func _ready() -> void:
	if not has_node("Panel"):
		var panel := Panel.new()
		panel.name = "Panel"
		panel.anchor_left = 0
		panel.anchor_top = 0
		panel.offset_left = 10
		panel.offset_top = 10
		panel.modulate = Color(0, 0, 0, 0.4)
		add_child(panel)

		var lbl := Label.new()
		lbl.name = "Label"
		lbl.add_theme_color_override("font_color", Color.WHITE)
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.text = "Loading..."
		panel.add_child(lbl)
		label = lbl

func _process(delta: float) -> void:
	time_accum += delta
	if time_accum >= update_rate:
		time_accum = 0.0
		update_debug_info()

func update_debug_info() -> void:
	var fps           = Engine.get_frames_per_second()
	var frame_time_ms = (1.0 / max(fps, 0.001)) * 1000.0
	var physics_fps   = Engine.physics_ticks_per_second

	# ✅ Rendering stats (still available)
	var draw_calls    = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var objects_drawn = Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)

	# ✅ Scene stats
	var node_count    = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var object_count  = Performance.get_monitor(Performance.OBJECT_COUNT)

	# ✅ Memory stats (4.5-valid)
	var mem_static    = Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	var tex_mem       = Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0
	var mesh_mem      = Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0

	# ✅ Audio
	var audio_latency = Performance.get_monitor(Performance.AUDIO_OUTPUT_LATENCY)

	label.text = """preformance stats f3 to disable
FPS: %3d (%.2f ms)
Physics FPS: %d
Draw Calls: %d
Objects Drawn: %d
Nodes: %d
Objects: %d
VRAM (Meshes): %.2f MB
VRAM (Textures): %.2f MB
Memory Static: %.2f MB
Audio Latency: %.2f ms
""" % [
		fps, frame_time_ms,
		physics_fps,
		draw_calls,
		objects_drawn,
		node_count,
		object_count,
		mesh_mem,
		tex_mem,
		mem_static,
		audio_latency
	]

func _unhandled_input(event):
	if event is InputEventKey and event.pressed and event.keycode == KEY_F3:
		visible = !visible
