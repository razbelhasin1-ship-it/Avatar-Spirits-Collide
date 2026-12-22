shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;
// Two-tone cel shading over authored vertex colour, with a soft sky rim.
uniform vec3 shade_tint : source_color = vec3(0.60, 0.52, 0.68);
uniform vec3 rim_tint : source_color = vec3(0.75, 0.85, 1.0);
uniform float rim_power = 3.2;
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform float swap : hint_range(0.0, 1.0) = 0.0;

// Mirror matches: fabric is stored with half alpha, so skin, hair and eyes keep their colour.
vec3 second_palette(vec3 c) {
	const vec3 k = vec3(0.57735);
	const float a = 2.35;
	vec3 turned = c * cos(a) + cross(k, c) * sin(a) + k * dot(k, c) * (1.0 - cos(a));
	float light = dot(c, vec3(0.299, 0.587, 0.114));
	return clamp(mix(turned, turned * vec3(0.62, 0.70, 0.86), smoothstep(0.35, 0.8, light)), 0.0, 1.0);
}

// Cloth over the legs carries a quarter alpha. It wins against anything up to a hand's breadth in front of it,
// so a bent knee does not pierce the hem.
void vertex() {
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec4 clip = PROJECTION_MATRIX * view;
	vec4 nearer = PROJECTION_MATRIX * (view + vec4(0.0, 0.0, 0.075 * step(COLOR.a, 0.4), 0.0));
	clip.z = nearer.z / nearer.w * clip.w;
	POSITION = clip;
}

void fragment() {
	vec3 base = mix(COLOR.rgb, second_palette(COLOR.rgb), swap * step(COLOR.a, 0.75));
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
