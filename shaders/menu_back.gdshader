shader_type canvas_item;
// Фон меню: снимок двора станции, который живёт. Глубина двигает ближнее сильнее дальнего,
// в лужах рябь, фонари подмигивают, идёт дождь и течёт туман.
uniform sampler2D photo : source_color, filter_linear, repeat_disable;
uniform sampler2D depth : filter_linear, repeat_disable;    // r близость, g вода
uniform vec2 screen = vec2(1280.0, 720.0);
uniform vec2 mouse = vec2(0.0);       // -1..1
uniform float flash = 0.0;
uniform float dim = 1.0;              // темнее, когда открыт экран настроек
const vec2 LAMP = vec2(0.798, 0.126);

float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { return noise(p) * 0.5 + noise(p * 2.1 + 3.0) * 0.27 + noise(p * 4.3 + 7.0) * 0.15 + noise(p * 8.9 + 1.0) * 0.08; }

float rain(vec2 p, float n, float speed, float lean) {
	p.x += p.y * lean;
	float col = floor(p.x * n), k = hash(vec2(col, n));
	float y = fract(p.y * mix(0.9, 1.5, k) - TIME * speed * mix(0.85, 1.15, k) + k * 9.0);
	float x = abs(fract(p.x * n) - 0.2 - 0.6 * hash(vec2(col, floor(TIME * speed + k * 9.0))));
	return smoothstep(0.045, 0.0, x) * smoothstep(0.80, 0.92, y) * smoothstep(1.0, 0.97, y);
}

void fragment() {
	// Снимок закрывает экран любой формы, края с запасом на движение
	float a = screen.x / screen.y, b = 16.0 / 9.0;
	vec2 uv = (UV - 0.5) * (a > b ? vec2(1.0, b / a) : vec2(a / b, 1.0));
	float breath = 0.945 + 0.008 * sin(TIME * 0.11);
	uv = uv * breath + 0.5;
	vec2 shift = mouse * vec2(0.011, 0.006) + vec2(sin(TIME * 0.17), cos(TIME * 0.13)) * 0.0022;
	vec2 q = uv;
	for (int i = 0; i < 3; i++) { q = uv + shift * (texture(depth, q).r - 0.18); }
	vec2 d = texture(depth, q).rg;
	float water = smoothstep(0.45, 0.8, d.g);
	q += vec2(sin(q.y * 420.0 + TIME * 2.3 + noise(q * 60.0) * 5.0) * 0.0016, cos(q.x * 120.0 + TIME * 1.7) * 0.0010) * water * (0.4 + noise(q * 9.0 - TIME * 0.4));
	vec3 c = texture(photo, q).rgb * 1.35;
	// Дальний фонарь держится, ближний старый и подмигивает
	float buzz = 1.0 - 0.75 * step(0.965, noise(vec2(TIME * 9.0, 2.0))) * step(0.55, noise(vec2(TIME * 0.35, 8.0))) - 0.05 * noise(vec2(TIME * 14.0, 5.0));
	vec2 l = (q - LAMP) * vec2(b, 1.0);
	float near = exp(-dot(l, l) * 9.0);
	float warm = clamp((c.r - c.b) * 5.0, 0.0, 1.0);
	c *= mix(1.0, buzz, near * warm);
	// Туман течёт над землёй, у фонаря он тёплый
	float fog = smoothstep(0.32, 0.75, fbm(vec2(q.x * 2.6 - TIME * 0.022, q.y * 6.0) + fbm(q * 3.0 + TIME * 0.02)));
	float low = smoothstep(0.35, 0.72, q.y) * smoothstep(1.02, 0.72, q.y);
	vec3 mist = mix(vec3(0.020, 0.028, 0.036), vec3(0.13, 0.080, 0.036) * buzz, exp(-dot(l, l) * 3.2));
	c = mix(c, mist, fog * low * (1.0 - d.r * 0.8) * 0.60);
	// Дождь: дальний мелкий, ближний крупный. Загорается в свете фонаря
	vec2 p = (UV - 0.5) * vec2(a, 1.0) + mouse * 0.012;
	float drops = rain(p, 95.0, 1.5, 0.10) * 0.35 + rain(p + 3.7, 52.0, 1.9, 0.12) * 0.5 + rain(p + 8.1, 21.0, 2.5, 0.14) * 0.55;
	vec3 lit = vec3(0.045, 0.058, 0.075) + vec3(0.62, 0.38, 0.17) * exp(-dot(l, l) * 7.0) * buzz + vec3(0.5, 0.6, 0.8) * flash;
	c += drops * lit;
	// Молния
	c += vec3(0.10, 0.13, 0.19) * flash * (smoothstep(0.62, 0.0, q.y) * (0.5 + fbm(q * 5.0)) * step(d.r, 0.08) + 0.12);
	// Слева темнее: там текст
	c *= mix(1.0, 0.16, smoothstep(0.50, 0.24, UV.x) * smoothstep(0.92, 0.70, UV.y)) * mix(1.0, 0.6, smoothstep(0.5, 0.0, UV.x));
	c *= smoothstep(1.05, 0.35, length((UV - vec2(0.55, 0.5)) * vec2(1.0, 0.95)));
	c += (hash(floor(FRAGCOORD.xy / 1.5) + floor(fract(TIME) * 24.0) * 13.0) - 0.5) * 0.016;
	COLOR = vec4(max(c, vec3(0.0)) * dim, 1.0);
}
