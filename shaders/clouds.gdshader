shader_type sky;
// Низкие грозовые тучи. У горизонта сливаются с туманом. flash: молния подсвечивает изнутри.
uniform vec3 base : source_color = vec3(0.08, 0.1, 0.13);
uniform float flash = 0.0;
uniform float open = 1.0;
uniform vec3 bolt = vec3(0.0, 0.4, -1.0);
uniform float drift = 0.0;

float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float s = 0.0, a = 0.5;
	for (int i = 0; i < 5; i++) { s += noise(p) * a; p = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6)) * p; a *= 0.5; }
	return s;
}

void sky() {
	float y = max(EYEDIR.y, 0.0);
	vec2 p = EYEDIR.xz / (y + 0.16) * 1.1;
	float a = fbm(p + drift), b = fbm(p * 1.7 - drift * 0.6 + a * 1.6);
	float cloud = smoothstep(0.25, 0.75, b);
	vec3 c = mix(base * 0.35, base * 1.55, cloud);
	c = mix(base, c, smoothstep(0.02, 0.30, y));
	float near = pow(max(dot(EYEDIR, normalize(bolt)), 0.0), 5.0);
	c += vec3(0.55, 0.65, 0.9) * flash * (0.08 + 0.55 * near) * (0.35 + cloud) ;
	COLOR = c;
}
