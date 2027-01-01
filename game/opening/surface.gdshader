shader_type spatial;
// One look for every building, vehicle and rock in the opening: a tiling
// texture laid flat on each side, tinted by vertex colour.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float scale = 0.5;
uniform float rough = 0.85;
uniform float metal = 0.0;
uniform float gain = 1.0;
// Soot and damp gathering where walls meet the floor.
uniform float floor_dirt = 0.0;
// Ash lying on anything that faces up.
uniform float ash = 0.0;

varying vec3 at;
varying vec3 side;

void vertex() {
	at = VERTEX;
	side = NORMAL;
}

void fragment() {
	vec3 w = abs(side);
	vec2 uv;
	vec3 t;
	vec3 b;
	if (w.y >= w.x && w.y >= w.z) {
		uv = at.xz;
		t = vec3(1.0, 0.0, 0.0);
		b = vec3(0.0, 0.0, 1.0);
	} else if (w.x > w.z) {
		uv = vec2(at.z, -at.y);
		t = vec3(0.0, 0.0, 1.0);
		b = vec3(0.0, -1.0, 0.0);
	} else {
		uv = vec2(at.x, -at.y);
		t = vec3(1.0, 0.0, 0.0);
		b = vec3(0.0, -1.0, 0.0);
	}
	uv *= scale;
	float big = texture(noise_tex, uv * 0.13).r;
	vec3 col = texture(albedo_tex, uv).rgb * COLOR.rgb * tint * gain * mix(0.72, 1.18, big);
	if (floor_dirt > 0.0 && w.y < 0.6) {
		col *= mix(1.0 - floor_dirt, 1.0, smoothstep(0.0, 0.7, at.y + (big - 0.5) * 0.6));
	}
	float lay = ash * smoothstep(0.45, 0.85, side.y + (big - 0.5) * 0.7);
	ALBEDO = mix(col, vec3(0.23, 0.215, 0.195), lay);
	vec3 n = texture(normal_tex, uv).xyz * 2.0 - 1.0;
	mat3 turn = mat3(normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(t, 0.0)).xyz),
		normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(b, 0.0)).xyz), NORMAL);
	NORMAL = normalize(turn * vec3(n.x, -n.y, n.z));
	ROUGHNESS = mix(clamp(rough + (big - 0.5) * 0.3, 0.1, 1.0), 1.0, lay);
	METALLIC = metal * (1.0 - lay);
	SPECULAR = 0.35;
}
