shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// Snow, dust, sparks, leaves and vapour. Soft shapes that thin out before they reach the lens.
uniform float glow = 0.0;
uniform float hard = 0.35;
uniform float leaf = 0.0;
uniform float clear = 2.4;
varying float seen;
varying float spin;

void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	seen = smoothstep(clear * 0.45, clear, distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD));
	seen *= smoothstep(0.0, 0.10, INSTANCE_CUSTOM.y) * (1.0 - smoothstep(0.80, 1.0, INSTANCE_CUSTOM.y));
	spin = float(INSTANCE_ID) * 1.7 + TIME * leaf * (1.1 + 0.3 * float(INSTANCE_ID % 5));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	if (leaf > 0.0) {
		p = mat2(vec2(cos(spin), -sin(spin)), vec2(sin(spin), cos(spin))) * p;
		// Two arcs meeting in a point, turning edge-on as it falls.
		p.y *= 2.1 + 1.6 * sin(spin * 1.3);
		p.y += p.x * p.x * sign(p.y) * 0.9;
	}
	ALBEDO = COLOR.rgb * (1.0 + glow);
	ALPHA = COLOR.a * seen * (1.0 - smoothstep(hard, 1.0, length(p)));
}
