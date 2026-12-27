shader_type spatial;
// Полноэкранный слой: по глубине узнаём точку мира и подсвечиваем её,
// когда через неё проходит звуковая волна.
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, blend_add, fog_disabled, shadows_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D normal_tex : hint_normal_roughness_texture, filter_nearest, repeat_disable;
uniform int wave_count = 0;
uniform vec4 waves[32];        // xyz центр, w радиус фронта
uniform vec4 wave_colors[32];  // rgb цвет, a сила
uniform float strength = 1.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	view.xyz /= view.w;
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz;
	// Нормали с рельефом: волна показывает кору, кирпич и доски
	vec4 nr = texture(normal_tex, SCREEN_UV);
	vec3 raw = nr.xyz * 2.0 - 1.0;
	vec3 flat_n = cross(dFdx(world), dFdy(world));
	// У хвои и травы рельефа в этой карте нет, берём плоскость карточки
	vec3 n = length(raw) > 0.5 ? normalize(mat3(INV_VIEW_MATRIX) * raw) : flat_n / max(length(flat_n), 1e-9);
	vec3 sum = vec3(0.0);
	if (depth > 0.00001) {
		for (int i = 0; i < wave_count; i++) {
			vec3 to_center = waves[i].xyz - world;
			float d = length(to_center);
			float behind = waves[i].w - d;
			if (behind < 0.0) {
				continue;
			}
			float front = smoothstep(0.7, 0.0, behind);
			float tail = exp(-behind * 0.35);
			float facing = 0.16 + 0.84 * abs(dot(n, to_center / max(d, 0.01)));
			sum += wave_colors[i].rgb * wave_colors[i].a * (front * 0.9 + tail * facing * 0.55);
		}
	}
	// Метка монстра (см. monster.gdshader): он светится сам, красным
	if (nr.a < 0.02) {
		sum = vec3(0.0);
	}
	// Свои руки и то, что в них, волна не выбеливает
	sum *= mix(0.14, 1.0, smoothstep(0.55, 1.0, length(view.xyz)));
	ALBEDO = min(sum * strength, vec3(1.5));
}
