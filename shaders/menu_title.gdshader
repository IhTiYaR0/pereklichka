shader_type canvas_item;
// Название: старая краска, сбитая и стёртая, как на стене станции.
uniform float power = 1.0;
varying vec2 at;
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void vertex() { at = VERTEX; }
void fragment() {
	float big = noise(at * 0.022 + 4.0), mid = noise(at * 0.13), fine = noise(at * 0.62);
	float worn = smoothstep(0.70, 0.60, big * 0.38 + mid * 0.36 + fine * 0.34);
	float drip = smoothstep(0.60, 0.85, noise(vec2(at.x * 0.24, at.y * 0.02))) * smoothstep(0.0, 90.0, at.y);
	vec4 c = COLOR;
	c.rgb *= mix(0.72, 1.08, mid) * (1.0 - drip * 0.35);
	c.a *= mix(0.10, 1.0, worn) * power;
	COLOR = c;
}
