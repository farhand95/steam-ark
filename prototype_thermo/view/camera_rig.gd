class_name CameraRig
extends Node

## Manages the mirrored dimetric orthographic Camera3D, zoom/pan clamping,
## pointer/touch input, screen-to-grid raycasting, world-to-screen projection,
## and zoom-adaptive pixelation.

signal grid_tapped(cell: Vector2i)
signal grid_hovered(cell: Vector2i)
signal grid_drag_ended(start_cell: Vector2i, end_cell: Vector2i)
signal layer_toggle_requested

const ZOOM_MIN: float = 4.5
const DEBUG_ZOOM_MIN: float = 1.5
const ZOOM_MAX: float = 13.5
const ZOOM_STEP: float = 0.75
const PAN_X_MIN: float = 1.0
const PAN_X_MAX: float = 8.0
const PAN_Y_MIN: float = -8.0
const PAN_Y_MAX: float = -1.0
const CAM_DIMETRIC_ROT_DEG: Vector3 = Vector3(-19.24, -20.43, 0.0)
const CAM_DISTANCE: float = 20.0
const CAM_DEFAULT_SIZE: float = 9.0
const DRAG_THRESHOLD_PX: float = 12.0

var _viewport_container: SubViewportContainer
var _viewport: SubViewport
var _camera: Camera3D
var _outline_quad: MeshInstance3D
var _board_view: BoardView3D
var _board: BoardState

var _cam_target: Vector3 = Vector3(4.5, -4.5, 0.0)
var _pixel_enabled: bool = true
var _debug_mode: bool = false
var _input_enabled: bool = false
var _can_edit: bool = false
var _preview_part_id: String = ""
var _preview_rot: int = 0
var _preview_is_place: bool = false
var _plane_z_offset: float = 0.0

var _is_left_down: bool = false
var _pipe_drag_start: Vector2i = Vector2i(-1, -1)
var _is_pan_button_down: bool = false
var _left_press_pos: Vector2 = Vector2.ZERO
var _last_drag_pos: Vector2 = Vector2.ZERO
var _did_drag_pan: bool = false


func setup(
	p_container: SubViewportContainer,
	p_viewport: SubViewport,
	p_camera: Camera3D,
	p_outline_quad: MeshInstance3D,
	p_board_view: BoardView3D,
	p_board: BoardState
) -> void:
	_viewport_container = p_container
	_viewport = p_viewport
	_camera = p_camera
	_outline_quad = p_outline_quad
	_board_view = p_board_view
	_board = p_board


func set_interaction_state(input_enabled: bool, can_edit: bool, part_id: String = "", rot: int = 0, is_place: bool = false) -> void:
	_input_enabled = input_enabled
	_can_edit = can_edit
	_preview_part_id = part_id
	_preview_rot = rot
	_preview_is_place = is_place
	if not _input_enabled:
		_board_view.set_hover_cell(Vector2i(-1, -1), false)


func reset_camera() -> void:
	_cam_target = Vector3(4.5, -4.5, 0.0)
	_camera.rotation_degrees = CAM_DIMETRIC_ROT_DEG
	_camera.size = CAM_DEFAULT_SIZE
	_apply_transform()
	update_pixel_shrink()


func set_debug_mode(enabled: bool) -> void:
	_debug_mode = enabled
	clamp_camera()


func clamp_camera() -> void:
	var min_zoom := DEBUG_ZOOM_MIN if _debug_mode else ZOOM_MIN
	_camera.size = clampf(_camera.size, min_zoom, ZOOM_MAX)
	_cam_target.x = clampf(_cam_target.x, PAN_X_MIN, PAN_X_MAX)
	_cam_target.y = clampf(_cam_target.y, PAN_Y_MIN, PAN_Y_MAX)
	_cam_target.z = 0.0
	_apply_transform()
	update_pixel_shrink()


func zoom_by_delta(delta_size: float) -> void:
	_camera.size += delta_size
	clamp_camera()


func zoom_by_factor(factor: float) -> void:
	_camera.size /= maxf(0.1, factor)
	clamp_camera()


func pan_by_screen_delta(delta: Vector2) -> void:
	var vp_height := maxf(1.0, _viewport_container.get_global_rect().size.y)
	var world_per_px := _camera.size / vp_height
	var right := _camera.global_basis.x
	var up := _camera.global_basis.y
	var pan_world := -right * (delta.x * world_per_px) + up * (delta.y * world_per_px)
	var fwd := -_camera.global_basis.z
	if absf(fwd.z) > 0.001:
		pan_world -= fwd * (pan_world.z / fwd.z)
	_cam_target += pan_world
	clamp_camera()


func set_pixel_filter_enabled(enabled: bool) -> void:
	_pixel_enabled = enabled
	_viewport_container.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if enabled else CanvasItem.TEXTURE_FILTER_LINEAR
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_outline_quad.visible = enabled
	update_pixel_shrink()


func update_pixel_shrink() -> void:
	if not _pixel_enabled:
		_viewport_container.stretch_shrink = 1
	elif _camera.size <= 6.5:
		_viewport_container.stretch_shrink = 3
	elif _camera.size <= 9.5:
		_viewport_container.stretch_shrink = 2
	else:
		_viewport_container.stretch_shrink = 1


func set_plane_z_offset(z_off: float) -> void:
	_plane_z_offset = z_off


func screen_to_grid(screen_pos: Vector2) -> Vector2i:
	var container_rect := _viewport_container.get_global_rect()
	var container_size := container_rect.size.max(Vector2.ONE)
	var rel := (screen_pos - container_rect.position) / container_size
	var vp_pos := rel * Vector2(_viewport.size)
	var origin := _camera.project_ray_origin(vp_pos)
	var normal := _camera.project_ray_normal(vp_pos)
	var plane_z := (_board_view.position.z if _board_view != null else 0.0) + _plane_z_offset
	var grid_plane := Plane(Vector3.BACK, plane_z)
	var hit: Variant = grid_plane.intersects_ray(origin, normal)
	if hit is Vector3:
		var hit_vec: Vector3 = hit
		return Vector2i(roundi(hit_vec.x), roundi(-hit_vec.y))
	return Vector2i(-1, -1)


func world_to_screen(world_pos: Vector3) -> Vector2:
	var vp_pos := _camera.unproject_position(world_pos)
	var container_rect := _viewport_container.get_global_rect()
	var vp_size := Vector2(_viewport.size).max(Vector2.ONE)
	return container_rect.position + (vp_pos / vp_size) * container_rect.size


func _apply_transform() -> void:
	_camera.rotation_degrees = CAM_DIMETRIC_ROT_DEG
	_camera.position = _cam_target + _camera.transform.basis.z * CAM_DISTANCE


func _unhandled_input(event: InputEvent) -> void:
	if not _input_enabled:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB:
		layer_toggle_requested.emit()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMagnifyGesture:
		zoom_by_factor(event.factor)
		return
	if event is InputEventMouseButton:
		_handle_mouse_button(event)
		return
	if event is InputEventMouseMotion:
		_handle_mouse_motion(event)


func _handle_mouse_button(event: InputEventMouseButton) -> void:
	if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
		zoom_by_delta(-ZOOM_STEP)
	elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
		zoom_by_delta(ZOOM_STEP)
	elif event.button_index == MOUSE_BUTTON_RIGHT or event.button_index == MOUSE_BUTTON_MIDDLE:
		_is_pan_button_down = event.pressed
		_last_drag_pos = event.position
	elif event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_is_left_down = true
			_did_drag_pan = false
			_left_press_pos = event.position
			_last_drag_pos = event.position
			_pipe_drag_start = screen_to_grid(event.position)
		else:
			if _is_left_down and _can_edit:
				var cell := screen_to_grid(event.position)
				if _did_drag_pan and _preview_is_place and _preview_part_id == "pipe" and _board.is_in_bounds(_pipe_drag_start) and _board.is_in_bounds(cell):
					grid_drag_ended.emit(_pipe_drag_start, cell)
				elif not _did_drag_pan and _board.is_in_bounds(cell):
					grid_tapped.emit(cell)
			_is_left_down = false
			_did_drag_pan = false
			_pipe_drag_start = Vector2i(-1, -1)


func _handle_mouse_motion(event: InputEventMouseMotion) -> void:
	if _is_pan_button_down:
		pan_by_screen_delta(event.position - _last_drag_pos)
		_last_drag_pos = event.position
		return
	if _is_left_down:
		if not _did_drag_pan and event.position.distance_to(_left_press_pos) > DRAG_THRESHOLD_PX:
			_did_drag_pan = true
		if _did_drag_pan:
			if _can_edit and _preview_is_place and _preview_part_id == "pipe" and _board.is_in_bounds(_pipe_drag_start):
				grid_hovered.emit(screen_to_grid(event.position))
			else:
				pan_by_screen_delta(event.position - _last_drag_pos)
		_last_drag_pos = event.position
		return
	if _can_edit:
		var cell := screen_to_grid(event.position)
		grid_hovered.emit(cell)
		if _preview_is_place and not PartRegistry.is_pipe_part(_preview_part_id):
			var valid := _board.can_place_machine(_preview_part_id, cell, _preview_rot)
			_board_view.set_hover_preview(cell, _preview_part_id, _preview_rot, valid, _board.is_in_bounds(cell))
		else:
			_board_view.set_hover_cell(cell, _board.is_in_bounds(cell))
	else:
		_board_view.set_hover_cell(Vector2i(-1, -1), false)
