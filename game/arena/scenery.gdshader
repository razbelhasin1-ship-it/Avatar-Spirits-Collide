shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
// Painted scenery over vertex colour. Vertex alpha below 1 marks parts that sway in the wind.
// Anything standing between the camera and the fighters dissolves instead of blocking the view.
uniform vec3 focus = vec3(0.0, 1.0, 0.0);
uniform vec3 shade_tint : source_color = vec3(0.62, 0.58, 0.72);
uniform float wash = 0.16;
varying vec3 world;

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	float loose = 1.0 - COLOR.a;
	VERTEX.x += loose * 0.34 * sin(TIME * 1.7 + VERTEX.x * 0.7 + VERTEX.z * 0.9);
	VERTEX.z += loose * 0.20 * cos(TIME * 1.3 + VERTEX.x * 0.5);
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 line = focus - CAMERA_POSITION_WORLD;
	float len = length(line);
	vec3 rel = world - CAMERA_POSITION_WORLD;
	float along = dot(rel, line / len);
	float off = length(rel - line / len * along);
	float hide = (1.0 - smoothstep(0.62 * len, 0.86 * len, along)) * (1.0 - smoothstep(1.3, 2.4, off));
	float grid = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
	if (hide > grid) discard;
	float n = noise(world.xz * 0.9 + world.y * 0.7) * 0.6 + noise(world.xz * 3.7 - world.y * 2.9) * 0.4;
	// Colours are authored as sRGB, and the lighting works in linear light.
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * (1.0 - wash * 0.5 + wash * n);
	ROUGHNESS = 1.0;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}

void light() {
	float band = smoothstep(0.40, 0.62, dot(NORMAL, LIGHT) * 0.5 + 0.5);
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += mix(shade_tint * 0.50, vec3(1.0), band * mix(0.30, 1.0, ATTENUATION)) * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += band * ATTENUATION * LIGHT_COLOR / PI;
	}
}
