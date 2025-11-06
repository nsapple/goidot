extends PathFollow3D
signal cinematic_finished

@export var travel_time: float = 8.0
@export var auto_start: bool = true
@export var start_delay: float = 0.5
@export var look_at_target: NodePath
@export var ease_in_out: bool = true

var _t: float = 0.0
var _running: bool = false
var _camera: Camera3D = null

func _ready() -> void:
	_camera = get_node_or_null("Camera3D") as Camera3D
	if auto_start:
		await get_tree().create_timer(start_delay).timeout
		_running = true

func _process(delta: float) -> void:
	if not _running:
		return

	_t += delta / travel_time
	var progress: float = clamp(_t, 0.0, 1.0)

	if ease_in_out:
		progress = ease_in_out_sine(progress)

	progress_ratio = progress

	if _camera and look_at_target != NodePath():
		var target_node := get_node_or_null(look_at_target)
		if target_node:
			var target_pos = target_node.global_position
			var desired_basis = Basis().looking_at((target_pos - _camera.global_position).normalized(), Vector3.UP)
			_camera.global_transform.basis = _camera.global_transform.basis.slerp(desired_basis, delta * 2.0)

	if progress_ratio >= 1.0:
		_running = false
		emit_signal("cinematic_finished")

func ease_in_out_sine(x: float) -> float:
	return -(cos(PI * x) - 1.0) / 2.0
