shader_type spatial;
// Dead eyes that throw a flashlight straight back at whoever holds it.

uniform bool has_albedo = false;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform vec3 white : source_color = vec3(0.72, 0.68, 0.55);
uniform vec3 shine : source_color = vec3(0.75, 1.0, 0.45);
uniform float shine_strength = 3.0;
uniform vec3 own_glow : source_color = vec3(0.0); // for monsters whose eyes light themselves

void fragment() {
	ALBEDO = has_albedo ? texture(albedo_tex, UV).rgb : white;
	ROUGHNESS = 0.06;
	SPECULAR = 0.8;
	EMISSION = own_glow;
}

void light() {
	DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	vec3 h = normalize(LIGHT + VIEW);
	SPECULAR_LIGHT += pow(clamp(dot(NORMAL, h), 0.0, 1.0), 180.0) * ATTENUATION * LIGHT_COLOR;
	// Animal eyeshine: bright only when the lamp sits close to the line of sight.
	float back = pow(clamp(dot(LIGHT, VIEW), 0.0, 1.0), 50.0);
	float pupil = smoothstep(0.35, 0.9, dot(NORMAL, VIEW));
	SPECULAR_LIGHT += shine * shine_strength * back * pupil * min(ATTENUATION * 4.0, 1.0);
}
