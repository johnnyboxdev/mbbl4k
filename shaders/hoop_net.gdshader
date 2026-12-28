shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;

uniform float swish_strength : hint_range(0.0, 1.0) = 0.0;
uniform float swish_time = 0.0;
uniform vec4 cord_color : source_color = vec4(0.95, 0.94, 0.90, 1.0);

void vertex() {
	// UV.y = 0.0 at top rim attachment, 1.0 at bottom of net.
	float flex = UV.y * UV.y;
	float wave = sin(swish_time * 18.0 - UV.y * 5.2) * swish_strength;
	float flare = sin(UV.y * 3.14159) * swish_strength * 0.075;

	vec3 radial = normalize(vec3(VERTEX.x, 0.0, VERTEX.z) + vec3(0.0001, 0.0, 0.0001));
	VERTEX += radial * (flare + wave * 0.045 * flex);
	VERTEX.y += abs(wave) * 0.055 * flex;
}

void fragment() {
	// Procedural diamond mesh cord pattern on the open net cone.
	float u_rep = UV.x * 14.0;
	float v_rep = UV.y * 7.0;
	float d1 = abs(fract(u_rep + v_rep) - 0.5);
	float d2 = abs(fract(u_rep - v_rep) - 0.5);
	float cord = min(d1, d2);

	// Top rim loop reinforcement + diamond cords.
	float is_cord = step(cord, 0.115) + step(UV.y, 0.06);
	if (is_cord < 0.5) {
		discard;
	}

	ALBEDO = cord_color.rgb;
	ROUGHNESS = 0.82;
	METALLIC = 0.0;
}
