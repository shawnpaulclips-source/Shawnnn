shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// The ruined sky on a dome around the head. Cheaper than a Sky resource: no reflection map to rebuild.
#include "gore_common.gdshaderinc"

uniform vec3 horizon : source_color = vec3(0.82, 0.40, 0.13);
uniform vec3 zenith : source_color = vec3(0.20, 0.10, 0.13);
uniform vec3 cloud : source_color = vec3(0.13, 0.07, 0.07);
uniform vec3 glow : source_color = vec3(1.0, 0.55, 0.18);
uniform vec3 sun_dir = vec3(0.4, 0.12, -0.9);
uniform float aurora : hint_range(0.0, 1.0) = 0.0;
uniform float flash = 0.0; // lightning

varying vec3 dir;

void vertex() {
	dir = VERTEX;
	// Direction only, so it sits at infinity for both eyes.
	POSITION = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX) * VERTEX, 1.0);
	POSITION.z = -POSITION.w * 0.99999;
}

void fragment() {
	vec3 d = normalize(dir);
	float up = max(d.y, 0.0);
	vec3 col = mix(horizon, zenith, pow(up, 0.45));
	vec2 uv = d.xz / (up + 0.22);
	float a = texture(gore_noise, uv * 0.16 + vec2(TIME * 0.0016, 0.0)).r;
	float b = texture(gore_noise, uv * 0.41 - vec2(0.0, TIME * 0.0025) + a * 0.22).r;
	float c = smoothstep(0.36, 0.72, a * 0.62 + b * 0.38);
	float sun = clamp(dot(d, normalize(sun_dir)), 0.0, 1.0);
	float halo = pow(sun, 7.0);
	vec3 lit = mix(cloud, glow * 0.85, halo * 0.75 + (1.0 - smoothstep(0.0, 0.35, c)) * 0.2);
	col = mix(col, lit, c * smoothstep(0.0, 0.12, up));
	col += glow * (halo * 0.28 + pow(sun, 260.0) * 0.9 * (1.0 - c * 0.7));
	if (aurora > 0.0) {
		// Fixed detail level: atan jumps behind the player, which would draw a seam.
		float veil = textureLod(gore_noise, vec2(atan(d.x, d.z) * 0.63661977, up * 0.25 + TIME * 0.004), 1.0).r;
		veil = smoothstep(0.45, 0.95, veil);
		col += vec3(0.20, 0.95, 0.30) * aurora * veil * smoothstep(0.05, 0.25, up) * (1.0 - smoothstep(0.25, 0.75, up)) * 0.30;
	}
	col += vec3(0.75, 0.85, 1.0) * flash * (0.25 + b * b * 1.3);
	ALBEDO = mix(horizon * 0.7, col, smoothstep(-0.06, 0.02, d.y));
}
