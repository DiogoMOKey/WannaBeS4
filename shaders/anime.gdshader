shader_type spatial;
// Character shading: textured, soft two-tone light with a warm terminator, hair sheen and a fine rim.
render_mode cull_disabled;
uniform sampler2D tex : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 base : source_color = vec3(1.0);
uniform float recolor = 0.0;   // 0 keeps the texture hue, 1 repaints it with tint
uniform float gain = 1.0;      // lifts dark textures before repainting
uniform float cut = 0.4;
uniform float face = 0.0;      // faces stay evenly lit
uniform float sheen = 0.0;
uniform float flash = 0.0;
uniform float metal = 0.0;
varying float v_face;
void fragment() {
	vec4 t = texture(tex, UV);
	t.rgb *= base;
	float l = clamp(dot(t.rgb, vec3(0.3, 0.55, 0.15)) * gain, 0.0, 1.15);
	vec3 c = mix(t.rgb * mix(vec3(1.0), tint, 1.0 - recolor), tint * l, recolor);
	c = mix(c, vec3(0.62, 0.66, 0.72) * (0.55 + 0.5 * l), metal);
	if (!FRONT_FACING) NORMAL = -NORMAL;
	ALBEDO = c;
	AO = 0.62;
	AO_LIGHT_AFFECT = 0.0;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = cut;
	ROUGHNESS = mix(0.75, 0.25, metal);
	METALLIC = metal * 0.7;
	SPECULAR = 0.2;
	float f = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	EMISSION = c * pow(f, 4.0) * 0.22 + vec3(1.0, 0.8, 0.75) * flash * 0.7;
	v_face = face;
}
void light() {
	float n = dot(NORMAL, LIGHT);
	float a = ATTENUATION;
	float lit = smoothstep(-0.05, 0.28, mix(n, 0.55 + 0.3 * n, v_face)) * mix(a, 0.35 + 0.65 * a, v_face);
	vec3 terminator = vec3(1.0, 0.80, 0.74);
	vec3 col = mix(vec3(0.20, 0.20, 0.28), mix(terminator, vec3(1.0), smoothstep(0.3, 1.0, lit)), lit);
	if (LIGHT_IS_DIRECTIONAL) DIFFUSE_LIGHT += col * LIGHT_COLOR / PI * mix(0.56, 0.46, v_face);
	else DIFFUSE_LIGHT += lit * LIGHT_COLOR / PI * mix(0.8, 0.45, v_face);
	vec3 h = normalize(LIGHT + VIEW);
	SPECULAR_LIGHT += (sheen * smoothstep(0.86, 0.97, dot(NORMAL, h)) * 0.35 + metal * pow(max(dot(NORMAL, h), 0.0), 40.0)) * a * LIGHT_COLOR / PI * ALBEDO * 2.0;
}
