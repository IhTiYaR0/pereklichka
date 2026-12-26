shader_type spatial;
// Игрок. Куртка в текстуре серая, цвет ей даёт jacket там, где маска белая.
render_mode cull_disabled, diffuse_burley;

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D mask : filter_linear_mipmap;
uniform vec3 jacket : source_color = vec3(1.0);

void fragment() {
	vec3 c = texture(tex, UV).rgb;
	ALBEDO = mix(c, c * jacket * 1.6, texture(mask, UV).r);
	ROUGHNESS = 0.9;
	SPECULAR = 0.25;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
		ALBEDO *= 0.35;
	}
}
