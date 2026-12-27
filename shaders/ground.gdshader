shader_type spatial;
// Лесная земля: листва, местами мох, по маске лагеря утоптанные тропинки.
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D leaf : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D leaf_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mask : filter_linear, repeat_disable;     // r тропинка
uniform float size = 200.0;
uniform vec4 hole = vec4(0.0);      // шахта: середина x, z и половины сторон
varying vec3 world;

float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(p) + 32768) * uvec2(1597334673u, 3812015801u);
	return float((q.x ^ q.y) * 1597334673u) / 4294967295.0;
}
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (hole.z > 0.0 && abs(world.x - hole.x) < hole.z && abs(world.z - hole.y) < hole.w) {
		discard;
	}
	vec2 a = world.xz / 2.2;
	vec2 b = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * world.xz / 3.1;
	float big = noise(world.xz * 0.23) * 0.65 + noise(world.xz * 0.9) * 0.35;
	float swap = smoothstep(0.35, 0.65, noise(world.xz * 0.5 + 40.0));
	vec3 leaves = mix(texture(leaf, a).rgb, texture(leaf, b).rgb, swap);
	vec3 leaves_n = mix(texture(leaf_n, a).rgb, texture(leaf_n, b).rgb, swap);
	vec3 green = texture(moss, a * 1.3).rgb;
	float m = smoothstep(0.52, 0.68, big + (dot(green, vec3(0.33)) - 0.25) * 0.5);
	float wet = smoothstep(0.6, 0.35, noise(world.xz * 0.31 + 90.0));
	// Край тропинки рваный: листья заползают
	float path = texture(mask, world.xz / size + 0.5).r;
	path = smoothstep(0.32, 0.6, path + (noise(world.xz * 1.7) - 0.5) * 0.45 + (dot(leaves, vec3(0.33)) - 0.2) * -0.5);
	m *= 1.0 - path;
	vec3 ground = mix(mix(leaves, green, m), texture(dirt, b).rgb, path);
	ALBEDO = ground * mix(0.72, 1.0, wet) * (0.8 + 0.35 * noise(world.xz * 0.11));
	NORMAL_MAP = mix(mix(leaves_n, texture(moss_n, a * 1.3).rgb, m), texture(dirt_n, b).rgb, path);
	NORMAL_MAP_DEPTH = 1.1;
	ROUGHNESS = mix(0.62, 0.95, max(wet, m));
	SPECULAR = 0.35;
}
