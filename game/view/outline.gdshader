shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;
uniform vec3 ink : source_color = vec3(0.10, 0.07, 0.12);
uniform float width = 0.0035;
uniform float behind = 0.016;

// Drawn slightly farther away than it is, so the shell stays hidden inside the crease of a bent elbow or knee.
void vertex() {
	VERTEX += NORMAL * width;
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec4 clip = PROJECTION_MATRIX * view;
	vec4 farther = PROJECTION_MATRIX * (view - vec4(0.0, 0.0, behind, 0.0));
	clip.z = farther.z / farther.w * clip.w;
	POSITION = clip;
}

void fragment() {
	ALBEDO = mix(ink, COLOR.rgb * 0.25, 0.4);
}
