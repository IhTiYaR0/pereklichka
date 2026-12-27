extends RefCounted
## Качество картинки: 0 низкое, 1 среднее, 2 высокое. Меняется в настройках на ходу.

const NAMES := ["Графика: низкая (слабый компьютер)", "Графика: средняя", "Графика: высокая"]


static func apply(main: Node) -> void:
	var q: int = main.quality
	var view: Viewport = main.get_viewport()
	if not view:
		return
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if q == 0 else Viewport.SCALING_3D_MODE_BILINEAR
	view.scaling_3d_scale = [0.67, 1.0, 1.0][q]
	view.use_taa = q > 0
	view.positional_shadow_atlas_size = [2048, 4096, 8192][q]
	view.positional_shadow_atlas_quad_0 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_4
	view.positional_shadow_atlas_quad_1 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_4
	view.positional_shadow_atlas_quad_2 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_16
	view.positional_shadow_atlas_quad_3 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_16
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 4096][q], true)
	var soft: int = [RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][q]
	RenderingServer.positional_soft_shadow_filter_set_quality(soft)
	RenderingServer.directional_soft_shadow_filter_set_quality(soft)
	RenderingServer.environment_set_volumetric_fog_volume_size([48, 64, 80][q], [40, 64, 64][q])
	var w: Node3D = main.world
	if not w or not w._env:
		return
	var e: Environment = w._env
	if main.mode != "story":
		return
	e.ssr_enabled = q > 0
	e.ssil_enabled = q > 0
	e.ssil_radius = 4.0
	e.ssil_intensity = 1.6
	e.ssao_enabled = true
	e.ssao_radius = 1.1
	e.ssao_intensity = 3.2
	e.ssao_power = 1.7
	w.lamp_shadows = [2, 5, 9][q]
	w.puddles.detail = [0.0, 0.4, 0.7][q]                    # отражение двора в лужах
	w.puddles.land.set_shader_parameter("steps", [0, 10, 18][q])
	w._sun.directional_shadow_mode = [DirectionalLight3D.SHADOW_ORTHOGONAL, DirectionalLight3D.SHADOW_ORTHOGONAL, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS][q]
	w._sun.directional_shadow_max_distance = [24.0, 36.0, 70.0][q]      # небо за тучами: дальние тени не видны, а стоят дороже всего
	for s in w._floods:
		s.shadow_enabled = q > 0
