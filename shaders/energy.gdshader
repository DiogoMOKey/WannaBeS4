shader_type spatial;
// Additive energy surface for shields, wings, slashes and shockwaves.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.2, 0.9, 1.0, 1.0);
uniform float power = 1.6;
uniform float fade = 1.0;
uniform float hex = 0.0;
uniform float soft = 0.0;
void fragment() {
	float v = abs(dot(NORMAL, VIEW));
	float f = pow(1.0 - v, 1.8);
	vec2 p = UV * vec2(20.0, 11.0);
	p.x += step(1.0, mod(p.y, 2.0)) * 0.5;
	vec2 g = abs(fract(p) - 0.5);
	float cell = smoothstep(0.42, 0.48, max(g.x, g.y));
	float a = mix(1.0, 0.07 + f * 0.9 + cell * 0.16, hex);
	a = mix(a, smoothstep(0.0, 0.9, v) * 0.55, soft);
	ALBEDO = mix(tint.rgb, vec3(1.0), 0.15) * power;
	ALPHA = clamp(a * fade * tint.a * COLOR.a, 0.0, 1.0);
}
