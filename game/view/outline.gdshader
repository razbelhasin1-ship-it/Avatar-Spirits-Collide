shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;
uniform vec3 ink : source_color = vec3(0.10, 0.07, 0.12);
uniform float width = 0.0035;

void vertex() {
	VERTEX += NORMAL * width;
}

void fragment() {
	ALBEDO = mix(ink, COLOR.rgb * 0.25, 0.4);
}
