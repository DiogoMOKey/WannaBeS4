shader_type spatial;
render_mode cull_front, unshaded, shadows_disabled;
uniform sampler2D tex : source_color, hint_default_white;
uniform vec3 tint : source_color = vec3(1.0);
uniform float width = 0.0016;
void vertex() {
	float d = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	VERTEX += NORMAL * width * clamp(d * 0.45, 0.7, 4.0);
}
void fragment() {
	vec4 t = texture(tex, UV);
	ALBEDO = t.rgb * tint * vec3(0.16, 0.13, 0.17);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
