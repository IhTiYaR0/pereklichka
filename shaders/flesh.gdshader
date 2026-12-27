shader_type spatial;
// Мокрая бледная кожа новых чудовищ. Рисунок считается из формы: место в покое лежит в UV (x,y) и UV2 (z,y).
// COLOR: r впадины, g рёбра и костяшки, b рот и грязь на лапах.
render_mode cull_disabled;

uniform float glow = 0.0;                      // для испуга вплотную: видно и в темноте
uniform vec3 skin : source_color = vec3(0.44, 0.40, 0.355);
uniform vec3 deep : source_color = vec3(0.17, 0.05, 0.045);
varying vec4 mark;

float hash(vec3 p) { p = fract(p * 0.3183 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float noise(vec3 p) {
	vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() { mark = COLOR; }

void fragment() {
	vec3 p = vec3(UV.x, 1.0 - UV.y, UV2.x) + 3.0;
	float big = noise(p * 11.0), mid = noise(p * 38.0), fine = noise(p * 170.0);
	float vein = smoothstep(0.075, 0.0, abs(noise(p * 21.0 + mid * 0.7) - 0.5)) * smoothstep(0.35, 0.7, big);
	vec3 c = skin * mix(0.62, 1.12, big) * mix(0.86, 1.08, fine);
	c = mix(c, vec3(0.24, 0.22, 0.30), vein * 0.55);
	c = mix(c, vec3(0.42, 0.20, 0.16), smoothstep(0.62, 0.9, mid) * 0.45);
	c *= mix(1.0, 0.30, mark.r);
	c = mix(c, vec3(0.74, 0.68, 0.58), mark.g * 0.30);
	float gore = smoothstep(0.25, 0.75, mark.b + (mid - 0.5) * 0.35);
	c = mix(c, deep * mix(0.5, 1.3, mid), gore * (1.0 - mark.g * 0.55));
	ALBEDO = c;
	ROUGHNESS = mix(mix(0.62, 0.36, big), 0.16, gore);
	SPECULAR = 0.5;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	// Складки и поры: наклоняем нормаль по рисунку кожи
	float h = (mid * 0.6 + fine * 0.25 + big * 0.5 - vein * 0.35) * 0.0075;
	vec3 px = dFdx(VERTEX), py = dFdy(VERTEX), r1 = cross(py, NORMAL), r2 = cross(NORMAL, px);
	float det = dot(px, r1);
	vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	NORMAL = normalize(abs(det) * NORMAL - grad * smoothstep(9.0, 2.0, length(VERTEX)));
	EMISSION = c * vec3(1.05, 0.85, 0.75) * (0.25 + 0.75 * abs(NORMAL.z)) * glow;
}
