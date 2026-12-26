shader_type spatial;
// Тихий: просто чёрная дыра в форме человека. Туман его не прячет,
// а ROUGHNESS = 0 говорит волнам обходить его стороной (см. waves.gdshader).
render_mode specular_disabled, fog_disabled;

void fragment() {
	ALBEDO = vec3(0.0);
	ROUGHNESS = 0.0;
}
