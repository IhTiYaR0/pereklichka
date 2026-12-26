shader_type canvas_item;
// Плёнка поверх картинки: тёмные края и лёгкое зерно. Стиль «Вечные сумерки».

uniform sampler2D scr : hint_screen_texture, filter_nearest;
uniform float gain = 1.15;
uniform float edge = 0.5;
uniform float grain = 0.03;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
	vec3 col = texture(scr, SCREEN_UV).rgb * gain;
	vec2 cell = floor(FRAGCOORD.xy / 1.6) + floor(fract(TIME) * 24.0) * 17.0;
	// В полной темноте зерно почти гаснет, иначе чёрное станет серым
	float lum = dot(col, vec3(0.3, 0.59, 0.11));
	col += (hash(cell) + hash(cell + 31.7) - 1.0) * grain * mix(0.35, 1.0, smoothstep(0.0, 0.1, lum));
	col *= mix(1.0, smoothstep(0.95, 0.25, length((UV - 0.5) * vec2(1.1, 1.0))), edge);
	COLOR = vec4(max(col, vec3(0.0)), 1.0);
}
