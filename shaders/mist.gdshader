shader_type spatial;
// Клочья тумана между деревьями. Идём лучом от глаз и копим густоту.
// Цвет тот же, что у общего тумана, поэтому даль никогда не темнеет.
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, blend_mix, fog_disabled, shadows_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler3D noise_tex : filter_linear, repeat_enable;
uniform vec3 fog_color : source_color = vec3(0.5);
uniform float amount = 0.3;
const int STEPS = 10;
const float REACH = 17.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, max(depth, 0.00001), 1.0);
	view.xyz /= view.w;
	vec3 end = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz;
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	float len = min(length(end - eye), REACH);
	vec3 dir = normalize(end - eye);
	// Случайный сдвиг начала прячет слои
	float t = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float sum = 0.0;
	for (int i = 0; i < STEPS; i++) {
		vec3 p = eye + dir * len * (float(i) + t) / float(STEPS);
		vec3 q = p * vec3(0.045, 0.11, 0.045) + TIME * vec3(0.007, 0.0, 0.005);
		float n = texture(noise_tex, q).r * 0.7 + texture(noise_tex, q * 2.9 + 0.3).r * 0.3;
		sum += smoothstep(0.45, 0.8, n) * exp(-max(p.y, 0.0) * 0.3);
	}
	ALBEDO = fog_color;
	ALPHA = 1.0 - exp(-sum / float(STEPS) * len * amount);
}
