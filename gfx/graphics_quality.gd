class_name GraphicsQuality
extends RefCounted
## What each Settings.Quality level costs the renderer. LOW must hold frame rate on an Intel UHD 620.
## `apply` sets the knobs that only trade looks for speed: render scale, sun shadows and their softness,
## SSAO and SSIL. Glow and volumetric fog change a game's look, so a game reads them from `level` and
## decides, as it does for its own grass and tree distances.

const LEVELS := {
	Settings.Quality.LOW: {
		render_scale = 0.7, shadow_m = 0.0, soft_shadows = false, ssao = false, ssil = false,
		glow = false, volumetric_fog = false,
	},
	Settings.Quality.MEDIUM: {
		render_scale = 0.85, shadow_m = 90.0, soft_shadows = false, ssao = true, ssil = false,
		glow = false, volumetric_fog = false,
	},
	Settings.Quality.HIGH: {
		render_scale = 1.0, shadow_m = 140.0, soft_shadows = true, ssao = true, ssil = true,
		glow = true, volumetric_fog = true,
	},
}


static func level(quality: Settings.Quality) -> Dictionary:
	return LEVELS[quality]


## Sets `quality`'s render scale on `viewport`, shadows on `sun`, and SSAO and SSIL on `environment`.
static func apply(quality: Settings.Quality, viewport: Viewport, environment: Environment, sun: DirectionalLight3D) -> void:
	var l := level(quality)
	viewport.scaling_3d_scale = l.render_scale
	sun.shadow_enabled = l.shadow_m > 0.0
	if sun.shadow_enabled:
		sun.directional_shadow_max_distance = l.shadow_m
	RenderingServer.directional_soft_shadow_filter_set_quality(
		RenderingServer.SHADOW_QUALITY_SOFT_LOW if l.soft_shadows else RenderingServer.SHADOW_QUALITY_HARD)
	environment.ssao_enabled = l.ssao
	environment.ssil_enabled = l.ssil
