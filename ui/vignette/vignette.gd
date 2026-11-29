class_name VignetteFilter
extends ColorRect

## Graphic filter: breathing vignette overlay driven by target_intensity (0.0 - 1.0).
## Ported from modern-survival-mechanic and decoupled from Player.

@export_range(0.0, 1.0) var target_intensity: float = 0.0
@export var fade_speed: float = 3.0
@export_range(0.0, 1.0) var max_darkness: float = 0.6
@export_range(0.0, 2.0) var clear_inner_radius: float = 0.65
@export_range(0.0, 3.0) var shadow_outer_radius: float = 1.35
@export_range(0.0, 10.0) var pulse_speed: float = 3.0
@export_range(0.0, 0.4) var pulse_intensity: float = 0.12
@export var vignette_color: Color = Color(0.0, 0.0, 0.0, 1.0)

var current_intensity: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_shader_params()
	current_intensity = clampf(target_intensity, 0.0, 1.0)
	_update_shader_intensity()


func _process(delta: float) -> void:
	var clamped_target := clampf(target_intensity, 0.0, 1.0)
	if not is_equal_approx(current_intensity, clamped_target):
		current_intensity = lerpf(current_intensity, clamped_target, clampf(delta * fade_speed, 0.0, 1.0))
		if absf(current_intensity - clamped_target) < 0.001:
			current_intensity = clamped_target
		_update_shader_intensity()


func set_intensity(value: float, immediate: bool = false) -> void:
	target_intensity = clampf(value, 0.0, 1.0)
	if immediate:
		current_intensity = target_intensity
		_update_shader_intensity()


func _apply_shader_params() -> void:
	if material is ShaderMaterial:
		material.set_shader_parameter("vignette_color", vignette_color)
		material.set_shader_parameter("max_alpha", max_darkness)
		material.set_shader_parameter("inner_radius", clear_inner_radius)
		material.set_shader_parameter("outer_radius", shadow_outer_radius)
		material.set_shader_parameter("pulse_speed", pulse_speed)
		material.set_shader_parameter("pulse_intensity", pulse_intensity)


func _update_shader_intensity() -> void:
	if current_intensity <= 0.001:
		visible = false
	else:
		visible = true
		if material is ShaderMaterial:
			material.set_shader_parameter("intensity", current_intensity)
