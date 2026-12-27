shader_type spatial;
// Старые вещи без своей картинки: крашеное железо, ткань, бумага, резина, голый металл.
// Всё считается от места на вещи: сколы, царапины, складки, пыль сверху, грязь.
uniform vec3 color : source_color = vec3(0.5);
uniform float rough = 0.6;
uniform float metal = 0.0;
uniform int kind = 0;      // 0 краска, 1 ткань, 2 бумага, 3 резина и пластик, 4 стекло, 5 голый металл, 6 дерматин, 7 клеёнка, 8 дерево, 9 камень
uniform float age = 1.0;
uniform float local = 1.0; // 0: рисунок по миру
uniform float rain = 0.0;
uniform sampler2D roofs : filter_linear, repeat_disable;     // белое под крышей
varying float open;        // 1: стоит под дождём
varying float lift;
varying vec3 pos;
varying vec3 way;

float hash(vec3 p) { p = fract(p * 0.3183 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float noise(vec3 x) {
	vec3 i = floor(x), f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float fbm(vec3 p) { return noise(p) * 0.5 + noise(p * 2.1 + 3.0) * 0.27 + noise(p * 4.3 + 7.0) * 0.15 + noise(p * 8.7 + 1.0) * 0.08; }
// Плоскость, на которой лежит точка: чтобы строчки и царапины шли вдоль неё
vec2 flat_uv(vec3 p, vec3 n) { vec3 a = abs(n); return a.y > a.x && a.y > a.z ? p.xz : (a.x > a.z ? p.zy : p.xy); }

void vertex() {
	vec3 spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, side = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	open = max(abs(spot.x), abs(spot.z)) < 100.0 ? rain * (1.0 - textureLod(roofs, (spot.xz + side.xz * 0.3) / 200.0 + 0.5, 0.0).r) : 0.0;
	lift = side.y;
	pos = local > 0.5 ? VERTEX : (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	way = local > 0.5 ? NORMAL : normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 p = pos;
	vec2 uv = flat_uv(p, way);
	float big = fbm(p * 3.1), mid = fbm(p * 13.0 + 5.0), fine = noise(p * 160.0);
	float far = clamp(length(VERTEX) * 0.22 - 0.3, 0.0, 1.0);          // вдали мелочь только рябит
	vec3 c = color; float r = rough, m = metal, h = 0.0;
	float up = clamp(way.y, 0.0, 1.0);
	if (kind == 0) {
		float scratch = smoothstep(0.80, 0.90, noise(vec3(uv.x * 9.0 + uv.y * 3.0, uv.y * 240.0 - uv.x * 60.0, 1.0))) * smoothstep(0.45, 0.62, mid);
		scratch = max(scratch, smoothstep(0.82, 0.92, noise(vec3(uv.x * 210.0 + uv.y * 40.0, uv.y * 7.0, 4.0))) * smoothstep(0.5, 0.65, big));
		float where = fbm(p * 21.0) * 0.62 + big * 0.40 - (1.0 - min(age, 1.0)) * 0.16;
		float chip = smoothstep(0.62, 0.65, where), rim = smoothstep(0.585, 0.62, where) - chip;
		c *= mix(0.68, 1.18, big) * mix(0.9, 1.1, mid);
		c = mix(c, c * 1.7 + 0.03, scratch * 0.55);
		vec3 rust = mix(vec3(0.075, 0.030, 0.014), vec3(0.24, 0.095, 0.032), mid);
		c = mix(c, rust * 0.6, max(rim, 0.0) * 0.7);
		c = mix(c, rust, chip);
		float drip = smoothstep(0.55, 0.75, noise(vec3(uv.x * 26.0, uv.y * 1.4, 2.0))) * smoothstep(0.42, 0.62, big) * (1.0 - up);
		c = mix(c, rust * 0.8, drip * 0.45 * age);
		r = mix(rough + 0.14 * (mid - 0.5), 0.93, chip); m = mix(metal, 0.05, chip);
		h = noise(p * 420.0) * 0.00006 - chip * 0.0007 + rim * 0.0003 + fine * chip * 0.0006 - scratch * 0.00015;
	} else if (kind == 1) {
		vec2 q = uv * 620.0;
		float weave = (sin(q.x) * 0.5 + 0.5) * (sin(q.y) * 0.5 + 0.5);
		float fold = fbm(vec3(uv * vec2(7.0, 3.2), 3.0)), crease = abs(fbm(vec3(uv * vec2(9.0, 5.0) + 7.0, 8.0)) - 0.5);
		c *= mix(0.55, 1.2, fold) * mix(0.82, 1.08, mix(weave, 0.5, far));
		c = mix(c, vec3(0.11, 0.075, 0.035) * 0.9, smoothstep(0.52, 0.72, big) * 0.65 * age);
		c *= mix(0.6, 1.0, smoothstep(0.0, 0.05, crease));
		h = weave * 0.00022 * (1.0 - far) + fold * 0.016 + smoothstep(0.05, 0.0, crease) * -0.0025;
		r = 0.96;
	} else if (kind == 2) {
		float row = fract(uv.y * 74.0), word = noise(vec3(uv.x * 150.0, floor(uv.y * 74.0) * 7.0, 1.0)), glyph = noise(vec3(uv.x * 900.0, uv.y * 700.0, 2.0));
		float ink = step(0.32, row) * step(row, 0.72) * step(0.36, word) * smoothstep(0.35, 0.6, glyph) * step(0.24, noise(vec3(floor(uv.y * 74.0) * 3.0, 5.0, 1.0)));
		c *= mix(0.75, 1.05, mid);
		c = mix(c, vec3(0.32, 0.22, 0.10), smoothstep(0.55, 0.72, big) * 0.7);
		float ring = smoothstep(0.012, 0.0, abs(length(fract(uv * 2.3) - 0.5) - 0.12)) * 0.4;
		c = mix(c, vec3(0.20, 0.12, 0.05), ring);
		c = mix(c, vec3(0.05), ink * 0.75 * (1.0 - far));
		c *= mix(0.72, 1.0, smoothstep(0.0, 0.03, abs(fbm(vec3(uv * 11.0, 4.0)) - 0.5)));
		h = fbm(vec3(uv * 26.0, 2.0)) * 0.0022; r = 0.94;
	} else if (kind == 3) {
		c *= mix(0.7, 1.35, mid);
		c = mix(c, vec3(0.14, 0.12, 0.10), smoothstep(0.5, 0.85, big) * 0.16 * age);
		h = noise(p * 330.0) * 0.00018; r = rough + 0.18 * (mid - 0.5);
	} else if (kind == 4) {
		c = mix(c, vec3(0.16, 0.14, 0.11), smoothstep(0.48, 0.78, mid * 0.6 + big * 0.4) * 0.55 * age);
		r = mix(rough, 0.7, smoothstep(0.45, 0.75, big) * 0.7);
	} else if (kind == 5) {
		float brush = noise(vec3(uv.x * 14.0, uv.y * 900.0, 1.0));
		c *= mix(0.62, 1.1, big) * mix(0.9, 1.08, brush);
		float rust = smoothstep(0.57, 0.68, mid * 0.55 + big * 0.45) * age;
		c = mix(c, vec3(0.16, 0.070, 0.028) * mix(0.7, 1.5, fine), rust * 0.85);
		r = mix(rough + 0.2 * (brush - 0.4), 0.9, rust); m = mix(metal, 0.1, rust);
		h = brush * 0.00004 + rust * fine * 0.0005;
	} else if (kind == 6) {
		float grain = noise(p * 240.0), crack = smoothstep(0.03, 0.0, abs(fbm(p * 34.0) - 0.5)) * smoothstep(0.45, 0.6, big);
		c *= mix(0.72, 1.25, mid) * mix(1.0, 0.35, crack);
		h = grain * 0.00025 - crack * 0.0008; r = rough + 0.15 * (big - 0.4);
	} else if (kind == 7) {
		float fold = fbm(vec3(uv * vec2(13.0, 4.0), 3.0));
		c *= mix(0.55, 1.2, fold) * mix(0.75, 1.1, big);
		c = mix(c, vec3(0.055, 0.042, 0.028), clamp(smoothstep(0.50, 0.70, mid * 0.5 + big * 0.5) * 0.8 + smoothstep(-0.45, -0.85, p.y) * 0.6, 0.0, 0.9) * age);
		r = mix(0.34, 0.8, smoothstep(0.35, 0.7, mid)); h = fold * 0.010 + mid * 0.0012;
	} else if (kind == 8) {
		vec3 q = p * vec3(11.0, 70.0, 70.0);
		if (abs(way.y) < 0.5 && abs(way.x) < 0.5) { q = p * vec3(11.0, 80.0, 24.0); }
		float g = noise(q * 1.5 + noise(p * 14.0) * 2.0), split = smoothstep(0.80, 0.90, noise(q * vec3(0.5, 1.7, 1.7) + 9.0));
		c *= (0.60 + 0.55 * g) * mix(0.7, 1.15, big) * (1.0 - split * 0.7);
		c = mix(c, vec3(0.10, 0.085, 0.065), smoothstep(0.5, 0.75, mid) * 0.45 * age);
		h = g * 0.0006 - split * 0.0012; r = 0.85;
	} else {
		c *= 0.55 + 0.75 * noise(p * 170.0) * (0.6 + 0.6 * big); h = noise(p * 170.0) * 0.0009 + mid * 0.001; r = 0.95;
	}
	// Пыль сверху и грязь в тени
	float dust = up * smoothstep(0.35, 0.7, mid * 0.5 + big * 0.5) * 0.5 * age;
	if (kind != 4) { c = mix(c, vec3(0.13, 0.115, 0.095), dust); r = mix(r, 0.96, dust); }
	if (open > 0.01) {          // мокрое: темнее, блестит, сверху плёнка воды и капли
		float w = open * smoothstep(-0.8, -0.1, lift);
		bool cloth = kind == 1 || kind == 2;
		c *= mix(1.0, cloth ? 0.6 : 0.8, w);
		r = mix(r, cloth ? 0.7 : r * 0.38 + 0.07, w);
		float bead = smoothstep(0.66, 0.78, noise(p * 95.0)) * (1.0 - far) * w * (cloth ? 0.0 : 1.0);
		float film = smoothstep(0.7, 0.95, lift) * smoothstep(0.40, 0.6, big) * w * (cloth ? 0.0 : 1.0);
		h = mix(h, 0.0, film * 0.8) + bead * 0.0009;
		r = mix(r, 0.08, max(film, bead * 0.8));
	}
	vec3 n = normalize(NORMAL);
	vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, n), r2 = cross(n, dx);
	float det = dot(dx, r1);
	vec3 g = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	NORMAL = normalize(mix(normalize(abs(det) * n - g), n, far * 0.7));
	ALBEDO = max(c, vec3(0.0));
	ROUGHNESS = clamp(r, 0.05, 1.0);
	METALLIC = m;
	SPECULAR = 0.45;
}
