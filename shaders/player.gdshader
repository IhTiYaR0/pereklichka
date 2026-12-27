shader_type spatial;
// Игрок. Куртка в текстуре серая, цвет ей даёт jacket там, где маска белая.
render_mode cull_disabled, diffuse_burley;

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D mask : filter_linear_mipmap;
uniform vec3 jacket : source_color = vec3(1.0);

void fragment() {
	vec3 c = texture(tex, UV).rgb;
	float cloth = texture(mask, UV).r;
	// Всё, кроме куртки, темнее: штаны и ботинки в грязи, а не бежевые под фонарём
	vec3 dark = pow(c, vec3(1.45)) * vec3(0.62, 0.60, 0.56);
	float face = smoothstep(0.30, 0.45, c.r) * smoothstep(1.12, 1.30, c.r / max(c.b, 0.02));
	ALBEDO = mix(mix(dark, c * 0.72, face * step(UV.y, 2.0)), c * jacket * 1.35, cloth);
	ROUGHNESS = 0.9;
	SPECULAR = 0.25;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
		ALBEDO *= 0.35;
	}
}
