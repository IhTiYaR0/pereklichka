shader_type spatial;
// Поверхности станции. Рисунок ложится по миру, без развёртки. Поверх него грязь у земли,
// потёки сверху, пятна на много метров и мох: поэтому одинаковых стен не бывает.
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_r : filter_linear_mipmap, repeat_enable;
uniform float size = 4.0;             // метров на повтор
uniform vec3 tint : source_color = vec3(1.0);
uniform float band = 0.0;             // покраска стен до этой высоты, 0 нет
uniform vec3 band_color : source_color = vec3(0.16, 0.26, 0.22);
uniform float grime = 1.0;
uniform float moss = 0.0;
uniform float local = 0.0;            // 1: рисунок едет вместе с вещью
uniform float rain = 0.0;
uniform sampler2D roofs : filter_linear, repeat_disable;     // белое под крышей
varying vec3 spot;                    // место в мире
varying vec3 side;
varying vec3 at;
varying vec3 face;

float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float cloud(vec2 p) { return noise(p) * 0.55 + noise(p * 2.7 + 7.0) * 0.3 + noise(p * 6.9 + 3.0) * 0.15; }

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	side = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	at = local > 0.5 ? VERTEX : (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = local > 0.5 ? NORMAL : normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 a = abs(face);
	vec2 uv; vec3 u_dir; vec3 v_dir;
	if (a.y > a.x && a.y > a.z) { uv = at.xz; u_dir = vec3(1, 0, 0); v_dir = vec3(0, 0, 1); }
	else if (a.x > a.z) { uv = vec2(at.z * sign(face.x), -at.y); u_dir = vec3(0, 0, sign(face.x)); v_dir = vec3(0, -1, 0); }
	else { uv = vec2(-at.x * sign(face.z), -at.y); u_dir = vec3(-sign(face.z), 0, 0); v_dir = vec3(0, -1, 0); }
	bool wall = a.y < 0.6;
	vec3 c = texture(tex, uv / size).rgb;
	vec3 r = texture(tex_r, uv / size).rgb;
	vec3 n = texture(tex_n, uv / size).rgb * 2.0 - 1.0;
	float big = cloud(uv * 0.23 + 11.0), mid = cloud(uv * 0.9 + 40.0);
	c *= mix(0.72, 1.16, big) * tint;
	if (band > 0.0 && wall) {                      // масляная краска, которая облезает
		float edge = at.y + (mid - 0.5) * 0.05;
		float paint = smoothstep(0.01, 0.0, edge - band) * smoothstep(0.30, 0.38, cloud(uv * 1.9) * 0.6 + mid * 0.4);
		float line = smoothstep(0.02, 0.01, abs(edge - band - 0.03)) * 0.6;
		c = mix(c, band_color * mix(0.7, 1.25, dot(c, vec3(0.45))), paint * 0.9);
		c = mix(c, vec3(0.05, 0.045, 0.04), line);
		r.r = mix(r.r, 0.42, paint * 0.8);
	}
	if (wall) {
		float low = smoothstep(0.9, 0.0, at.y - mid * 0.7) * 0.75;           // брызги и грязь снизу
		float lane = noise(vec2(uv.x * 7.0, uv.y * 0.35)) * noise(vec2(uv.x * 2.1 + 9.0, 1.0));
		float leak = smoothstep(0.30, 0.62, lane) * smoothstep(0.35, 0.75, big) * 0.6;
		float dirt = clamp((low + leak) * grime, 0.0, 0.88);
		c = mix(c, vec3(0.052, 0.044, 0.033) * mix(0.6, 1.5, mid), dirt);
		r.r = mix(r.r, 0.8, dirt * 0.6);
	} else {
		float dust = smoothstep(0.42, 0.75, mid * 0.6 + big * 0.4) * 0.55 * grime;
		c = mix(c, vec3(0.075, 0.064, 0.05), dust);
		r.r = mix(r.r, 0.95, dust);
	}
	float green = moss * smoothstep(0.45, 0.7, mid * 0.5 + big * 0.5 + (wall ? smoothstep(1.4, 0.0, at.y) * 0.25 : 0.15));
	c = mix(c, vec3(0.07, 0.09, 0.035) * mix(0.6, 1.4, noise(uv * 23.0)), green * 0.85);
	// Дождь: снаружи всё темнее и блестит, по стенам бегут струйки
	float wet = 0.0;
	if (rain > 0.0 && max(abs(spot.x), abs(spot.z)) < 100.0) {
		wet = rain * (1.0 - texture(roofs, (spot.xz + side.xz * 0.45) / 200.0 + 0.5).r);
		wet = max(wet, rain * step(3.5, spot.y) * step(0.7, side.y) * step(side.y, 0.995));      // скаты крыш
		wet *= smoothstep(-0.75, -0.2, side.y);                                                   // снизу сухо
	}
	if (wet > 0.01) {
		float soak = wet * mix(0.55, 1.0, smoothstep(0.3, 0.6, big));
		c *= mix(vec3(1.0), vec3(0.80, 0.81, 0.83), soak);
		r.r = mix(r.r, r.r * 0.42 + 0.06, soak);
		if (abs(side.y) < 0.6) {
			vec2 w = vec2(abs(side.x) > abs(side.z) ? spot.z : spot.x, spot.y);
			float close = 1.0 - smoothstep(7.0, 16.0, length(VERTEX));
			for (int i = 0; i < 2; i++) {
				float k = 5.5 + 6.3 * float(i);
				float x = w.x * k + (noise(vec2(w.x * 3.0, w.y * 2.1 + float(i) * 5.0)) - 0.5) * 0.9, lane = floor(x), pick = hash(vec2(lane, float(i) * 7.0 + 1.0));
				float bend = fract(x) - 0.5;
				float run = fract(w.y * 0.33 + TIME * mix(0.12, 0.34, pick) + pick * 9.0);           // порция воды ползёт вниз
				float body = smoothstep(0.17, 0.05, abs(bend)) * smoothstep(0.42, 0.75, pick) * wet;
				float drop = body * smoothstep(0.0, 0.03, run) * smoothstep(0.55, 0.05, run);
				c *= 1.0 - body * 0.22;
				r.r = mix(r.r, 0.10, max(body * 0.45, drop));
				n.x += clamp(bend / 0.17, -1.0, 1.0) * drop * 0.9 * close;
				n = mix(n, vec3(n.x, 0.0, 1.0), drop * 0.7);
			}
		} else {
			float film = smoothstep(0.42, 0.62, mid * 0.6 + big * 0.4) * wet;      // вода стоит в низинках
			r.r = mix(r.r, 0.07, film); c *= 1.0 - film * 0.3; n = mix(n, vec3(0.0, 0.0, 1.0), film * 0.85);
		}
	}
	ALBEDO = c;
	ROUGHNESS = clamp(r.r, 0.05, 1.0);
	METALLIC = r.g * (1.0 - green);
	SPECULAR = 0.4;
	AO = r.b;
	AO_LIGHT_AFFECT = 0.6;
	vec3 bump = normalize(face + (u_dir * n.x - v_dir * n.y) * 1.3);
	if (local > 0.5) { bump = normalize(MODEL_NORMAL_MATRIX * bump); }
	NORMAL = normalize((VIEW_MATRIX * vec4(bump, 0.0)).xyz);
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
}
