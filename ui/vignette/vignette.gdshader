shader_type canvas_item;

uniform vec4 vignette_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float inner_radius : hint_range(0.0, 2.0) = 0.65;
uniform float outer_radius : hint_range(0.0, 3.0) = 1.35;
uniform float max_alpha : hint_range(0.0, 1.0) = 0.6;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float pulse_speed : hint_range(0.0, 10.0) = 3.0;
uniform float pulse_intensity : hint_range(0.0, 0.4) = 0.12;

void fragment() {
    vec2 centered_uv = (UV - vec2(0.5)) * 2.0;
    float dist = length(centered_uv);
    
    // Dramatic breathing pulse that scales with low-sanity intensity
    float pulse = sin(TIME * pulse_speed) * pulse_intensity * intensity;
    
    // The clear inner zone also expands and contracts with each breath
    float current_inner = max(0.2, inner_radius - pulse * 0.5);
    float current_outer = max(current_inner + 0.1, outer_radius + pulse);
    
    // Smooth gradient from inner to outer radius
    float vignette = smoothstep(current_inner, current_outer, dist);
    
    // Opacity also breathes subtly (deepens when shadow contracts)
    float pulse_alpha = 1.0 + sin(TIME * pulse_speed) * (pulse_intensity * 1.2);
    
    // Capped by max_alpha so even at 0 sanity it never blacks out the screen
    float alpha = clamp(vignette * intensity * max_alpha * pulse_alpha * vignette_color.a, 0.0, 1.0);
    COLOR = vec4(vignette_color.rgb, alpha);
}
