shader_type spatial;
render_mode specular_disabled;
// Lifted ground: strata in two tones with a lit upper face, tinted by the court it came from.
uniform vec3 tint : source_color = vec3(0.58, 0.55, 0.60);
varying vec3 local;
varying float height;

void vertex() {
	local = VERTEX;
	height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	// Nothing shows through the ground, even on a stage without a floor.
	if (height < -0.01) discard;
	float band = step(0.52, fract(local.y * 1.9 + local.x * 0.45 + sin(local.z * 3.0) * 0.12));
	vec3 up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	vec3 c = tint * mix(0.74, 1.0, band);
	c = mix(c, tint * 1.5 + 0.04, smoothstep(0.45, 0.75, up.y));
	ALBEDO = c;
	ROUGHNESS = 1.0;
}
