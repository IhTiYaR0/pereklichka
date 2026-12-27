shader_type spatial;
// Капля на лету: тонкий прозрачный штрих. Сама почти не видна, загорается, когда свет бьёт сквозь неё к глазам.
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled, shadows_disabled;

uniform vec3 glow = vec3(0.0);         // отсвет неба и молнии
uniform float strength = 1.0;
uniform float thick = 0.0042;          // толщина капли, м
uniform float quad = 0.02;             // ширина карточки, м
uniform int many = 0;                  // 0: одна капля, иначе столько штрихов на карточке: пелена вдали
uniform float near_from = 0.35;
uniform float near_to = 1.6;
varying float dim;
varying flat float seed;

float hash(float p) { p = fract(p * 0.1031); p *= p + 33.33; p *= p + p; return fract(p); }

void vertex() {
	seed = hash(float(INSTANCE_ID) * 1.37 + 3.0);
	float dist = length((MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz);
	dim = smoothstep(near_from, near_to, dist);
	if (many == 0) {
		// Тоньше точки экрана не бывает: вместо этого бледнеет, иначе штрих рвётся на пунктир
		float w = max(thick, dist * 0.0012);
		VERTEX.x *= w / quad;
		VERTEX.y *= mix(0.55, 1.35, seed);
		dim *= thick / w;
	}
}

void fragment() {
	float a;
	if (many == 0) {
		float side = 1.0 - abs(UV.x * 2.0 - 1.0);
		a = side * smoothstep(0.0, 0.35, UV.y) * smoothstep(1.0, 0.75, UV.y);
	} else {
		float n = float(many), col = floor(UV.x * n), k = hash(col + seed * 517.0);
		float x = abs(fract(UV.x * n) - 0.3 - 0.4 * hash(col * 3.7 + seed * 91.0)) / max(fwidth(UV.x * n), 0.09);
		float y = fract(UV.y * mix(2.0, 3.6, k) + k * 7.0);
		a = clamp(1.2 - x, 0.0, 1.0) * smoothstep(0.0, 0.2, y) * smoothstep(0.5, 0.3, y) * step(0.35, hash(col * 1.9 + seed * 33.0));
		a *= smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.75, UV.y) * smoothstep(0.0, 0.15, UV.x) * smoothstep(1.0, 0.85, UV.x);
	}
	ALBEDO = vec3(0.80, 0.87, 0.95);
	EMISSION = glow;
	ALPHA = a * dim * strength * COLOR.a;
	ROUGHNESS = 1.0;
}

void light() {
	// Капля как линза: ярче всего, когда источник за ней
	float through = pow(clamp(dot(LIGHT, -VIEW) * 0.5 + 0.5, 0.0, 1.0), 5.0);
	DIFFUSE_LIGHT += min(LIGHT_COLOR * ATTENUATION, vec3(1.6)) * (0.10 + 0.9 * through) * (LIGHT_IS_DIRECTIONAL ? 0.25 : 1.0);
}
