shader_type fog;
// Туман станции. Внизу стелется густой рваный слой, выше редкая дымка. Клочья текут с ветром и закручиваются.
uniform sampler3D noise_tex : filter_linear, repeat_enable;
uniform sampler2D roofs : filter_linear, repeat_disable;     // белое под крышей: там только лёгкая дымка
uniform float density = 0.05;
uniform float low = 1.0;                                     // сколько стелется по земле
uniform vec3 tint : source_color = vec3(0.62, 0.70, 0.78);

void fog() {
	vec3 p = WORLD_POSITION;
	vec3 wind = TIME * vec3(0.011, 0.0, 0.007);
	vec3 swirl = vec3(texture(noise_tex, p * 0.021 + wind * 0.6).r - 0.5, 0.0, texture(noise_tex, p.zyx * 0.021 - wind * 0.5).r - 0.5);
	vec3 q = p * vec3(0.028, 0.060, 0.028) + wind + swirl * 0.35;
	float big = texture(noise_tex, q).r, small = texture(noise_tex, q * 3.1 + 0.4).r;
	float rag = big * 0.66 + small * 0.34;
	float under = max(abs(p.x), abs(p.z)) < 100.0 ? texture(roofs, p.xz / 200.0 + 0.5).r * step(p.y, 16.0) : 0.0;
	float y = max(p.y + 0.15, 0.0);
	float carpet = smoothstep(0.34, 0.66, rag + 0.10 * exp(-y * 1.4)) * exp(-y * 0.95) * 2.6 * low * (1.0 - under);
	float veil = smoothstep(0.40, 0.75, rag) * exp(-y * 0.20);
	DENSITY = density * (veil + carpet);
	ALBEDO = tint;
}
