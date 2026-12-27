shader_type spatial;
// Земля станции: грязь во дворе, лес по краям, скала на склонах.
// Вблизи у грязи настоящий объём: луч взгляда идёт по карте высот, камни заслоняют друг друга.
// Вода стоит на одном уровне: где земля ниже него, там лужа. Поэтому берег рваный, а камни торчат наружу.
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D mud : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_r : filter_linear_mipmap, repeat_enable;      // шероховатость, высота, впадины
uniform sampler2D leaf : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D leaf_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mask : filter_linear, repeat_disable;   // r вытоптано, g лужи и дома
uniform float size = 200.0;
uniform vec4 hole = vec4(0.0);
uniform vec4 yard_box = vec4(0.0, -3.0, 47.0, 54.0);      // середина и половины сторон: дальше луж нет
uniform float level = -0.15;                               // уровень воды, м
uniform int steps = 10;                                    // точность объёма, 0 выключен
uniform sampler2D mirror : filter_linear, repeat_disable; // двор, снятый из-под воды, см. puddles.gd
uniform float mirror_on = 0.0;
uniform vec4 treads[8];                                    // шаги по воде: x, z, сколько секунд назад, сила
varying vec3 at;
varying vec3 up;

const float TILE = 3.4;
const float DEEP = 0.055;                                  // высота рельефа картинки, м
const mat2 TURN = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));

float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
// Наклон из карты рельефа, сразу в осях мира
vec2 slope(sampler2D t, vec2 uv) { vec2 n = texture(t, uv).rg * 2.0 - 1.0; return vec2(n.x, -n.y); }
float tall(vec2 p, float swap, float lod) {
	return mix(textureLod(mud_r, p / TILE, lod).g, textureLod(mud_r, TURN * p / 5.3 + 0.3, lod).g, swap);
}

// Рябь от ветра: порывы бегут пятнами
vec2 wind(vec2 p) {
	float gust = smoothstep(0.35, 0.8, noise(p * 0.35 - TIME * vec2(0.5, 0.3)));
	vec2 w = vec2(0.0);
	vec2 d = vec2(0.86, 0.5); float k = 11.0, a = 0.020;
	for (int i = 0; i < 4; i++) {
		w += d * cos(dot(p, d) * k - TIME * sqrt(k * 9.8) * 0.45 + noise(p * 1.7 + float(i) * 9.0) * 5.0) * a;
		d = mat2(vec2(0.62, 0.78), vec2(-0.78, 0.62)) * d; k *= 1.63; a *= 0.86;
	}
	return w * (0.12 + gust);
}

// Круги от капель дождя
vec2 rain(vec2 p) {
	vec2 w = vec2(0.0);
	for (int i = 0; i < 3; i++) {
		vec2 g = p * (3.1 + float(i) * 1.55) + float(i) * 7.3, id = floor(g);
		float t0 = TIME * (1.25 + 0.3 * float(i)) + hash(id + float(i) * 11.0) * 9.0, age = fract(t0);
		vec2 c0 = vec2(hash(id + floor(t0)), hash(id + floor(t0) + 17.0)) * 0.5 + 0.25;
		vec2 d = fract(g) - c0; float r = length(d), edge = r - age * 0.40;
		w += d / max(r, 0.01) * sin(edge * 62.0) * smoothstep(0.11, 0.0, abs(edge)) * (1.0 - age) * (1.0 - age);
	}
	return w;
}

vec2 steps_wave(vec2 p) {
	vec2 w = vec2(0.0);
	for (int i = 0; i < 8; i++) {
		if (treads[i].w <= 0.0) { continue; }
		vec2 d = p - treads[i].xy; float r = length(d), t = treads[i].z, edge = r - t * 0.75;
		w += d / max(r, 0.02) * sin(edge * 34.0) * smoothstep(0.30, 0.0, abs(edge + 0.08)) * exp(-t * 1.7) * treads[i].w;
	}
	return w;
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	if (hole.z > 0.0 && abs(at.x - hole.x) < hole.z && abs(at.z - hole.y) < hole.w) { discard; }
	vec2 p = at.xz;
	vec3 look = at - CAMERA_POSITION_WORLD;
	float dist = length(look);
	float big = noise(p * 0.11) * 0.6 + noise(p * 0.47) * 0.4, mid = noise(p * 1.7);
	vec2 m = texture(mask, p / size + 0.5).rg;
	float swap = smoothstep(0.38, 0.62, noise(p * 0.5 + 40.0));
	vec3 lc = mix(texture(leaf, p / 2.2).rgb, texture(leaf, TURN * p / 3.1).rgb, swap);
	lc = mix(lc, texture(moss, p / 1.7).rgb, smoothstep(0.52, 0.7, big + mid * 0.15));
	float yard = smoothstep(0.32, 0.6, m.r + (mid - 0.5) * 0.4 + (dot(lc, vec3(0.33)) - 0.2) * -0.4);
	float steep = smoothstep(0.86, 0.72, up.y + (mid - 0.5) * 0.12);

	// Объём: идём вдоль взгляда вниз, пока не упрёмся в рельеф
	float lod = log2(max(dist * 0.9, 1.0));
	vec2 q = p;
	float h = tall(p, swap, lod);
	float relief = DEEP * yard * (1.0 - steep);
	float solid = relief * (1.0 - smoothstep(5.0, 9.0, dist));
	if (steps > 0 && solid > 0.002) {
		vec2 dir = look.xz / max(-look.y, dist * 0.22) * solid;
		float one = 1.0 / float(steps), down = 0.0, last = h;
		for (int i = 0; i < steps; i++) {
			if (1.0 - down <= h) { break; }
			down += one; last = h;
			h = tall(p + dir * down, swap, lod);
		}
		if (down > 0.0) {
			float over = h - (1.0 - down), under = 1.0 - down + one - last;
			down -= one * (1.0 - clamp(under / max(over + under, 0.0001), 0.0, 1.0));
		}
		q = p + dir * down;
		h = tall(q, swap, lod);
	}

	// Вода
	float out_yard = max(max(abs(p.x - yard_box.x) - yard_box.z, abs(p.y - yard_box.y) - yard_box.w), 0.0);
	float ground = at.y + (h - 0.55) * relief + (mid - 0.5) * 0.035 + out_yard * 0.08;
	float depth = level - ground;
	float pool = smoothstep(0.0, 0.007, depth) * (1.0 - steep);
	float damp = smoothstep(-0.085, 0.0, depth + (noise(p * 6.0) - 0.5) * 0.03);
	float close = 1.0 - smoothstep(10.0, 22.0, dist);
	vec2 wave = vec2(0.0);
	if (pool > 0.0) {
		wave = wind(p) * mix(0.35, 1.0, smoothstep(0.0, 0.05, depth)) * (1.0 - smoothstep(14.0, 45.0, dist) * 0.7);
		wave += rain(p) * 0.13 * close + steps_wave(p) * 0.16;
		q += wave * clamp(depth, 0.0, 0.12) * 0.7;           // дно дрожит под рябью
	}

	vec3 mc = mix(texture(mud, q / TILE).rgb, texture(mud, TURN * q / 5.3 + 0.3).rgb, swap);
	vec2 ms = mix(slope(mud_n, q / TILE), slope(mud_n, TURN * q / 5.3 + 0.3) * TURN, swap);
	vec3 mr = mix(texture(mud_r, q / TILE).rgb, texture(mud_r, TURN * q / 5.3 + 0.3).rgb, swap);
	vec2 side = abs(up.x) > abs(up.z) ? at.zy : at.xy;
	vec3 c = mix(mix(lc, mc, yard), texture(rock, side / 5.0).rgb, steep);
	vec2 n = mix(mix(slope(leaf_n, p / 2.2), ms, yard), slope(rock_n, side / 5.0), steep);
	c *= mix(0.62, 1.12, big);
	c = mix(c, min(c, vec3(0.050, 0.045, 0.038) + c * 0.27), yard);      // камни в грязи, а не мытые
	// Дождь: всё мокрое, грязь блестит, впадины темнее
	float rough = mix(0.9, mix(0.42, 0.80, smoothstep(0.35, 0.95, mr.r)), yard * (1.0 - steep));
	c *= mix(1.0, 0.50, damp);
	rough = mix(rough, 0.24 + 0.2 * mr.r, damp);

	// Толща воды: дно тонет в мути
	float d = max(depth, 0.0);
	vec3 water = c * exp(-d * vec3(16.0, 20.0, 27.0)) + vec3(0.017, 0.0145, 0.010) * (1.0 - exp(-d * 18.0));
	ALBEDO = mix(c, water, pool);
	ROUGHNESS = mix(rough, 0.045, pool);
	SPECULAR = mix(mix(0.35, 0.5, damp), 0.5, pool);
	AO = mix(mix(1.0, mr.b, yard * (1.0 - steep)), 1.0, pool);
	AO_LIGHT_AFFECT = 0.45;
	vec3 rise = normalize(up + vec3(n.x, 0.0, n.y) * 0.95);
	vec3 calm = normalize(vec3(-wave.x, 1.0, -wave.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(mix(rise, calm, pool), 0.0)).xyz);
	if (mirror_on > 0.01 && max(pool, damp) > 0.02) {
		vec2 right = normalize(INV_VIEW_MATRIX[0].xz), ahead = vec2(right.y, -right.x);
		vec2 bent = mix(n * 0.10 * yard, wave, pool);
		vec2 uv = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + vec2(dot(bent, right) * 0.30, dot(bent, ahead) * 0.80);
		// Огни на воде вытягиваются в дорожку
		vec3 sum = vec3(0.0);
		float reach = mix(0.10, 0.045, pool);
		float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy + fract(TIME * 7.0) * 61.0, vec2(0.06711056, 0.00583715)))) - 0.5;      // без ступенек
		for (int i = -3; i <= 3; i++) {
			sum += texture(mirror, clamp(uv + vec2(0.0, (float(i) + grain) * reach / 3.0), 0.002, 0.998)).rgb * (i == 0 ? 0.70 : 0.32 - 0.07 * abs(float(i)));
		}
		float slant = 1.0 - clamp(-look.y / dist, 0.0, 1.0);
		float shine = mix(0.05 + 0.30 * pow(slant, 4.0), 0.22 + 0.78 * pow(slant, 3.0), pool) * max(pool, damp * (1.0 - steep));
		EMISSION = sum * shine * mirror_on;
		RADIANCE = vec4(0.0, 0.0, 0.0, pool * mirror_on);              // небо уже есть в снимке, второй раз не нужно
	}
}
