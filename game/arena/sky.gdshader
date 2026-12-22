shader_type sky;
// No TIME here: a still sky never has to be re-rendered into its radiance map.
uniform vec3 top : source_color;
uniform vec3 low : source_color;
uniform vec3 ground : source_color;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_color : source_color = vec3(1.0);
uniform float sun_edge = 0.9972;
uniform float halo = 24.0;
uniform float clouds : hint_range(0.0, 1.0) = 0.0;
uniform vec3 cloud_color : source_color = vec3(1.0);
uniform float stars = 0.0;
uniform float veil = 0.0;
uniform vec3 veil_color : source_color = vec3(0.4, 0.9, 0.8);

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void sky() {
	float h = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 col = mix(low, top, pow(h, 0.55));
	col = mix(ground, col, smoothstep(-0.07, 0.015, EYEDIR.y));
	float d = max(dot(EYEDIR, normalize(sun_dir)), 0.0);
	col += sun_color * 0.34 * pow(d, halo);
	if (stars > 0.0) {
		vec3 cell = floor(EYEDIR * 95.0);
		col += vec3(0.8, 0.85, 1.0) * step(0.9972, hash(cell.xy + cell.z * 17.0)) * smoothstep(0.08, 0.4, EYEDIR.y) * stars;
	}
	if (veil > 0.0) {
		vec2 q = EYEDIR.xz / (h + 0.25);
		float band = noise(vec2(q.x * 2.2 + noise(q * 1.4) * 1.6, 3.0)) * noise(vec2(q.x * 16.0, q.y * 0.8));
		col += veil_color * smoothstep(0.24, 0.75, band) * smoothstep(0.10, 0.35, h) * (1.0 - smoothstep(0.45, 0.9, h)) * veil;
	}
	if (clouds > 0.0 && EYEDIR.y > 0.0) {
		vec2 q = EYEDIR.xz / (h + 0.16);
		float n = noise(q * vec2(1.1, 2.6)) * 0.62 + noise(q * vec2(2.9, 6.1) + 7.0) * 0.38;
		float puff = smoothstep(0.92 - clouds * 0.55, 1.02 - clouds * 0.35, n + 0.12);
		col = mix(col, mix(cloud_color * 0.80, cloud_color + sun_color * 0.10 * pow(d, 4.0), smoothstep(0.45, 0.85, n)), puff * smoothstep(0.0, 0.10, h));
	}
	col = mix(col, sun_color, smoothstep(sun_edge, sun_edge + 0.0006, dot(EYEDIR, normalize(sun_dir))));
	COLOR = col;
}
