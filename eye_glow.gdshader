shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;

// Additive aura shell drawn around the Eye's core. The alpha peaks where the
// sphere is seen edge-on, so it reads as a halo hugging the cube rather than a
// flat disc - and because it is geometry it glows in every renderer, with or
// without post-process bloom.

uniform vec4 glow_color : source_color = vec4(1.0, 0.32, 0.06, 1.0);
uniform float strength : hint_range(0.0, 2.0) = 0.5;
uniform float rim : hint_range(0.5, 6.0) = 2.2;

void fragment() {
	float edge = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	ALBEDO = glow_color.rgb;
	ALPHA = pow(clamp(edge, 0.0, 1.0), rim) * strength;
}
