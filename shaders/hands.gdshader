shader_type spatial;
// Руки: кожа, ткань перчатки, рукав, светлая полоса. Место точки в покое
// лежит в UV, поэтому рисунок не ползёт, когда сгибаются пальцы.
render_mode cull_disabled;

uniform vec3 jacket : source_color = vec3(0.4, 0.2, 0.1);
uniform float wet = 0.12;
varying vec3 rest;
varying vec4 mark;

float hash(vec3 p) { p = fract(p * 0.3183 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float noise(vec3 x) {
	vec3 i = floor(x), f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float fbm(vec3 p) { return noise(p) * 0.5 + noise(p * 2.1 + 3.0) * 0.28 + noise(p * 4.3 + 7.0) * 0.15 + noise(p * 8.9) * 0.07; }

void vertex() {
	rest = vec3(UV.x, 1.0 - UV.y, UV2.x);
	mark = COLOR;
}

void fragment() {
	vec3 p = rest;
	float sleeve = smoothstep(0.4, 0.6, mark.g);
	float strip = sleeve * (1.0 - smoothstep(0.0138, 0.0143, abs(p.z - 0.150)));
	// Накладка на костяшках: ровный прямоугольник со швом по краю
	vec2 box = vec2(abs(p.x - 0.001) - 0.037, abs(p.z + 0.080 + 0.9 * p.x * p.x) - 0.0150) + 0.006;
	float edge = length(max(box, vec2(0.0))) - 0.006;
	float top = smoothstep(0.004, 0.006, p.y) * (1.0 - sleeve);
	float belt = (1.0 - smoothstep(0.0072, 0.0076, abs(p.z - 0.020))) * (1.0 - sleeve);
	float leather = max((1.0 - smoothstep(-0.0004, 0.0002, edge)) * top, belt);
	float dash = step(0.35, fract((p.x + p.z) * 330.0));
	float thread = (1.0 - smoothstep(0.0003, 0.0007, abs(edge + 0.0032))) * top * dash;
	thread = max(thread, (1.0 - smoothstep(0.0003, 0.0007, abs(p.y + 0.003))) * step(-0.078, p.z) * step(p.z, 0.004) * step(0.35, fract(p.z * 330.0)));
	float cav = 1.0 - mark.a;
	float dirt = fbm(p * 34.0), pores = noise(p * 1500.0);
	float around = atan(p.y, p.x);
	float far = clamp(length(VERTEX) * 0.7 - 0.2, 0.0, 1.0);

	// Перчатка: ровная мягкая кожа, лёгкое зерно. Накладка и ремешок темнее.
	float soft = noise(p * 38.0) * 0.6 + noise(p * 90.0) * 0.4;
	vec3 hide = vec3(0.088, 0.078, 0.070) * (0.88 + 0.22 * soft);
	float h = pores * 0.000035;
	float rough = 0.46 + 0.10 * soft;
	vec3 cloth = vec3(0.022, 0.021, 0.021) * (0.92 + 0.12 * soft);          // накладка
	// Вязаная манжета
	float cuff = smoothstep(0.0275, 0.0285, p.z) * (1.0 - sleeve);
	float rib = sin(around * 40.0) * 0.5 + 0.5;
	vec3 wool = vec3(0.050, 0.052, 0.055) * (0.55 + 0.6 * rib);
	// Рукав: плотная ткань квадратиками
	float s1 = around * 0.047 * 2600.0, s2 = p.z * 2600.0;
	float weave = (sin(s1) * 0.5 + 0.5) * (sin(s2) * 0.5 + 0.5);
	vec3 coat = jacket * (0.72 + 0.16 * weave) * (0.80 + 0.35 * dirt);
	coat = mix(coat, coat * 0.45, smoothstep(0.075, 0.050, p.z) * 0.8);
	float coat_h = weave * 0.00006;

	vec3 col = mix(hide, cloth, leather);
	rough = mix(rough, 0.48, leather);
	col = mix(col, vec3(0.42, 0.24, 0.07), thread);
	col = mix(col, wool, cuff);
	rough = mix(rough, 0.95, cuff);
	h *= 1.0 - cuff;
	col = mix(col, coat, sleeve);
	h = mix(h, coat_h, sleeve);
	rough = mix(rough, 0.72, sleeve);
	float hex = smoothstep(0.75, 0.95, max(abs(sin(s1 * 0.35 + s2 * 0.2)), abs(sin(s1 * 0.35 - s2 * 0.2))));
	col = mix(col, vec3(0.42, 0.43, 0.41) * (0.6 + 0.5 * dirt) * (1.0 - hex * 0.25), strip);
	rough = mix(rough, 0.32, strip);
	col *= mix(1.0, 0.30, clamp(cav, 0.0, 1.0));

	// Рельеф по высоте
	vec3 n = normalize(NORMAL);
	vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
	float hx = dFdx(h), hy = dFdy(h);
	vec3 r1 = cross(dy, n), r2 = cross(n, dx);
	float det = dot(dx, r1);
	vec3 g = sign(det) * (hx * r1 + hy * r2);
	NORMAL = normalize(mix(normalize(abs(det) * n - g), n, far));
	float damp = wet * smoothstep(0.35, 0.65, fbm(p * 26.0 + 11.0));
	ALBEDO = col * (1.0 - damp * 0.35);
	ROUGHNESS = clamp(rough - damp * 0.45, 0.12, 1.0);
	SPECULAR = 0.4;
	AO = 1.0 - cav * 0.7;
}
