shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// Eyes and body markings. power 0 = painted colour, 1 = continuous white light.
uniform float power : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	ALBEDO = mix(COLOR.rgb * 0.92, vec3(1.0), power);
	EMISSION = vec3(0.85, 0.95, 1.0) * power * 2.2;
}
