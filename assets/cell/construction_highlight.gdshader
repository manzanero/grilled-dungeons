shader_type spatial;
render_mode unshaded, depth_draw_never;

void fragment() {
	ALBEDO = vec3(1.0, 0.72, 0.12);
	ALPHA = 0.38;
}
