shader_type spatial;
// Вещи в руках: ровная краска, дерево, стекло. Рисунок привязан к самой вещи.
uniform vec3 color : source_color = vec3(0.5);
uniform float rough = 0.5;
uniform float metal = 0.0;
uniform int kind = 0;      // 0 гладкое, 1 дерево, 2 шершавое
uniform float worn = 0.15;
varying vec3 pos;
varying vec3 way;

float hash(vec3 p) { p = fract(p * 0.3183 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float noise(vec3 x) {
	vec3 i = floor(x), f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() { pos = VERTEX; way = NORMAL; }

void fragment() {
	float big = noise(pos * 22.0) * 0.6 + noise(pos * 61.0) * 0.4;
	vec3 c = color;
	float r = rough;
	if (kind == 1) {
		vec3 q = pos * vec3(9.0, 60.0, 60.0);
		if (abs(way.y) < 0.5 && abs(way.x) < 0.5) { q = pos * vec3(9.0, 70.0, 20.0); }
		float g = noise(q * 1.6 + noise(pos * 14.0) * 2.0);
		c *= 0.72 + 0.42 * g;
		r += (g - 0.5) * 0.15;
	} else if (kind == 2) {
		c *= 0.70 + 0.5 * noise(pos * 190.0) * (0.6 + 0.6 * big);
	} else {
		float m = smoothstep(0.55, 0.8, big);
		c *= 1.0 - worn * m;
		r = clamp(r + worn * 0.5 * (big - 0.5), 0.05, 1.0);
	}
	ALBEDO = c;
	ROUGHNESS = r;
	METALLIC = metal;
	SPECULAR = 0.5;
}
