shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;
// Two-tone cel shading over authored vertex colour, with a soft sky rim.
uniform vec3 shade_tint : source_color = vec3(0.60, 0.52, 0.68);
uniform vec3 rim_tint : source_color = vec3(0.75, 0.85, 1.0);
uniform float rim_power = 3.2;
uniform float flash : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	ALBEDO = mix(COLOR.rgb, vec3(1.0), flash);
	ROUGHNESS = 1.0;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	EMISSION = rim_tint * COLOR.rgb * rim * 0.35;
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
