shader_type spatial;
// Хвоя, папоротник и трава: карточки с прозрачностью, которые качает ветер.
render_mode cull_disabled, alpha_to_coverage, diffuse_burley, specular_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float wind = 0.03;
uniform float up_normal = 0.6;     // насколько свет ложится как на общую массу

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float sway = sin(TIME * 1.1 + w.x * 0.35 + w.z * 0.5) + 0.5 * sin(TIME * 2.7 + w.x * 1.3 + w.y);
	VERTEX.xz += vec2(sway, sway * 0.6) * wind * UV.y;
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), up_normal));
}

void fragment() {
	vec4 c = texture(tex, UV);
	ALBEDO = c.rgb * COLOR.rgb * mix(0.55, 1.0, UV.y);
	// Вдали карточка не должна таять
	vec2 px = UV * vec2(textureSize(tex, 0));
	float mip = max(0.0, 0.5 * log2(max(dot(dFdx(px), dFdx(px)), dot(dFdy(px), dFdy(px)))));
	ALPHA = c.a * (1.0 + mip * 0.16);
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ALPHA_ANTIALIASING_EDGE = 0.25;
	ALPHA_TEXTURE_COORDINATE = px;
	ROUGHNESS = 0.95;
	BACKLIGHT = c.rgb * 0.25;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
