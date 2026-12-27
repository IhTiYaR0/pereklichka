shader_type canvas_item;
// Плёнка поверх картинки: тёмные края и лёгкое зерно. Стиль «Вечные сумерки».

uniform sampler2D scr : hint_screen_texture, filter_nearest;
uniform float gain = 1.15;
uniform float edge = 0.5;
uniform float grain = 0.03;
uniform float other = 0.0;        // та сторона: мир серый и выцветший
uniform float dread = 0.0;        // страх: края темнеют и краснеют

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
	float rim = smoothstep(0.18, 0.75, length((UV - 0.5) * vec2(1.15, 1.0)));
	col = mix(col, col * vec3(0.3, 0.05, 0.05), rim * dread);
	float g = dot(col, vec3(0.3, 0.59, 0.11));
	float ash = smoothstep(0.2, 0.85, length(UV - 0.5) + 0.03 * sin(TIME * 1.3 + UV.y * 9.0));
	vec3 dead = vec3(0.92, 0.98, 1.0) * (pow(max(g, 0.0), 0.75) * 0.95 + 0.012);
	col = mix(col, mix(dead, vec3(0.03, 0.035, 0.04), ash), other);
	COLOR = vec4(max(col, vec3(0.0)), 1.0);
}
