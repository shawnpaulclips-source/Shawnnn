shader_type spatial;
// Glowing sludge for craters, drums and leaking bodies. Put it on a flat plane.
#include "gore_common.gdshaderinc"

uniform vec3 deep : source_color = vec3(0.07, 0.13, 0.02);
uniform vec3 hot : source_color = vec3(0.62, 1.0, 0.14);
uniform float glow = 0.7;
uniform float flow = 0.02;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = wp.xz * 0.45;
	float a = texture(gore_noise, uv + vec2(TIME * flow, 0.0)).r;
	vec4 b = texture(gore_noise, uv * 1.7 - vec2(0.0, TIME * flow * 1.4) + a * 0.25);
	// Each cell is a bubble that swells, pops and starts again.
	float phase = fract(TIME * 0.22 + b.a * 3.0);
	float bubble = 1.0 - smoothstep(0.0, 0.28 * phase, texture(gore_noise, uv * 1.3).g);
	float heat = smoothstep(0.35, 0.8, a * 0.5 + b.r * 0.5);
	ALBEDO = mix(deep * 0.4, deep, heat);
	EMISSION = hot * glow * (heat * heat * 0.55 + bubble * 0.35 * phase);
	ROUGHNESS = 0.06;
	NORMAL = bump(NORMAL, VERTEX, b.r * 0.5 + bubble * 0.5, 0.05);
}
