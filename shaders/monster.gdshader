shader_type spatial;
// Монстр. Днём обычная кожа и плащ, ночью звуковая волна зажигает его красным.
// ROUGHNESS = 0 это метка для waves.gdshader: общую волну на нём не рисовать.
render_mode cull_disabled, specular_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform int wave_count = 0;
uniform vec4 waves[32];
uniform vec4 wave_colors[32];
uniform float strength = 0.0;
uniform float glow = 0.0;          // для испуга: видно и без волны
uniform float fog_density = 0.1;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 c = texture(tex, UV).rgb;
	ALBEDO = c;
	ROUGHNESS = 0.0;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	float lit = 0.0;
	for (int i = 0; i < wave_count; i++) {
		float behind = waves[i].w - distance(waves[i].xyz, world);
		if (behind > 0.0) {
			lit += wave_colors[i].a * (smoothstep(0.7, 0.0, behind) * 0.7 + exp(-behind * 0.22));
		}
	}
	// Лицо светлее плаща, поэтому в волне видны именно крик и руки
	float bright = dot(c, vec3(0.3, 0.45, 0.25));
	float shape = 0.35 + 0.65 * abs(NORMAL.z);
	vec3 red = vec3(1.0, 0.07, 0.04) * (0.05 + bright * 2.6) + vec3(0.5, 0.4, 0.35) * bright * bright * 1.6;
	// Ночной туман чёрный и съел бы свечение, поэтому добавляем обратно
	float back = exp(min(length(VERTEX) * fog_density, 3.5));
	EMISSION = red * shape * min(lit, 1.6) * strength * back + c * vec3(1.1, 0.75, 0.62) * (0.35 + 0.65 * abs(NORMAL.z)) * glow;
}
