shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;
// Two-tone cel shading over authored vertex colour, with a soft sky rim.
uniform vec3 shade_tint : source_color = vec3(0.60, 0.52, 0.68);
uniform vec3 rim_tint : source_color = vec3(0.75, 0.85, 1.0);
uniform float rim_power = 3.2;
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform float swap : hint_range(0.0, 1.0) = 0.0;
uniform vec3 second = vec3(0.4, 0.8, 0.85);

// Mirror matches: fabric is stored with half alpha, so skin, hair and eyes keep their colour.
// `second` turns the hue, then scales saturation and brightness. Whites stay light.
vec3 second_palette(vec3 linear) {
	vec3 c = pow(linear, vec3(1.0 / 2.2));
	float high = max(c.r, max(c.g, c.b));
	float low = min(c.r, min(c.g, c.b));
	float d = high - low;
	float hue = 0.0;
	if (d > 0.0001) {
		hue = high == c.r ? (c.g - c.b) / d : high == c.g ? 2.0 + (c.b - c.r) / d : 4.0 + (c.r - c.g) / d;
	}
	float sat = high > 0.0 ? d / high : 0.0;
	hue = fract(hue / 6.0 + second.x + 1.0);
	float value = high * mix(1.0, second.z, smoothstep(0.12, 0.5, sat));
	vec3 pure = clamp(abs(fract(vec3(hue) + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
	return pow(value * mix(vec3(1.0), pure, sat * second.y), vec3(2.2));
}

// Cloth over the legs carries a quarter alpha. It wins against anything up to a hand's breadth in front of it,
// so a bent knee does not pierce the hem.
void vertex() {
	if (swap > 0.5 && COLOR.a < 0.75) {
		COLOR.rgb = second_palette(COLOR.rgb);
	}
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec4 clip = PROJECTION_MATRIX * view;
	vec4 nearer = PROJECTION_MATRIX * (view + vec4(0.0, 0.0, 0.075 * step(COLOR.a, 0.4), 0.0));
	clip.z = nearer.z / nearer.w * clip.w;
	POSITION = clip;
}

void fragment() {
	vec3 base = COLOR.rgb;
	ALBEDO = mix(base, vec3(1.0), flash);
	ROUGHNESS = 1.0;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	EMISSION = rim_tint * base * rim * 0.35;
}

void light() {
	float wrapped = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	float band = smoothstep(0.47, 0.55, wrapped);
	if (LIGHT_IS_DIRECTIONAL) {
		// Attenuation is only shadow here, so shaded areas keep their tint.
		DIFFUSE_LIGHT += mix(shade_tint * 0.55, vec3(1.0), band * mix(0.35, 1.0, ATTENUATION)) * LIGHT_COLOR / PI;
	} else {
		// Lamps must fall off with distance, or every lantern lights the whole court.
		DIFFUSE_LIGHT += band * ATTENUATION * LIGHT_COLOR / PI;
	}
}
