shader_type canvas_item;
// Paper fibre, a soft edge burn and, on the title only, ink-wash ridges with drifting mist.
uniform float ridges = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 p = UV * vec2(2.22, 1.0);
	float fibre = noise(p * vec2(9.0, 160.0)) * 0.5 + noise(p * vec2(140.0, 14.0)) * 0.5;
	float blot = noise(p * 2.3) * 0.6 + noise(p * 6.0 + 3.0) * 0.4;
	vec3 col = mix(vec3(0.905, 0.840, 0.715), vec3(0.968, 0.925, 0.835), blot * 0.7 + fibre * 0.3);
	if (ridges > 0.0) {
		vec3 wash = vec3(0.30, 0.27, 0.36);
		for (int i = 0; i < 4; i++) {
			float f = float(i);
			float top = 0.56 + f * 0.105 - 0.17 * noise(vec2(p.x * (1.5 + f * 0.9) + f * 7.3, f)) - 0.045 * noise(vec2(p.x * (6.0 + f * 3.0) + f * 3.1, 2.0));
			float depth = (UV.y - top) / 0.34;
			float body = smoothstep(0.0, 0.008, UV.y - top) * (1.0 - smoothstep(0.0, 0.9, depth));
			float mist = 0.72 + 0.28 * noise(vec2(p.x * 2.6 + f * 2.0, UV.y * 5.0));
			col = mix(col, mix(col, wash, 0.18 + 0.13 * f), body * mist * ridges);
		}
	}
	vec2 e = abs(UV - 0.5) * 2.0;
	float edge = smoothstep(0.72, 1.08, max(pow(e.x, 3.0), pow(e.y, 3.0)) + blot * 0.16);
	col = mix(col, vec3(0.60, 0.46, 0.33), edge * 0.45);
	COLOR = vec4(col, 1.0);
}
