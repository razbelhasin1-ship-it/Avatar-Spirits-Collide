shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Lamps, embers, windows and molten channels.
uniform float strength = 1.25;
uniform float flicker = 0.0;
uniform vec3 focus = vec3(0.0, 1.0, 0.0);
varying vec3 world;

void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	// Same dissolve as the painted scenery.
	vec3 line = focus - CAMERA_POSITION_WORLD;
	float len = length(line);
	vec3 rel = world - CAMERA_POSITION_WORLD;
	float along = dot(rel, line / len);
	float hide = (1.0 - smoothstep(0.62 * len, 0.86 * len, along)) * (1.0 - smoothstep(1.3, 2.4, length(rel - line / len * along)));
	if (along < 0.45 * len || hide > fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))))) discard;
	float f = 1.0 - flicker * (0.5 + 0.5 * sin(TIME * 9.0 + NODE_POSITION_WORLD.x * 5.0) * sin(TIME * 5.3 + NODE_POSITION_WORLD.z * 3.0));
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * strength * f;
}
