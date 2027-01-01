// Shared by every gore shader. GoreLook.shader() fills both textures in.
uniform sampler2D gore_noise : filter_linear_mipmap, repeat_enable; // R clouds, G cells, B grain, A veins
uniform sampler2D gore_cracks : filter_linear_mipmap, repeat_enable, hint_default_white; // R is 0 on a crack

const vec3 BLOOD_FRESH = vec3(0.23, 0.004, 0.007);
const vec3 BLOOD_DRY = vec3(0.055, 0.014, 0.007);
const vec3 BLOOD_OLD = vec3(0.016, 0.013, 0.010);

float hash1(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

// Bump from a height value with no UVs or tangents. Everything is in view space.
vec3 bump(vec3 n, vec3 pos, float h, float strength) {
	vec3 dx = dFdx(pos);
	vec3 dy = dFdy(pos);
	vec3 r1 = cross(dy, n);
	vec3 r2 = cross(n, dx);
	float det = dot(dx, r1);
	vec3 g = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	return normalize(abs(det) * n - strength * g + n * 1e-9);
}
