class_name Shake
extends RefCounted
## Shakes a sprite sideways for a moment.

## Share of the full distance for each step, before it comes to rest.
const STEPS: Array[float] = [1.0, -1.0, 0.5]


static func play(sprite: Sprite2D, settings: PlayerSettings, rest := Vector2.ZERO) -> Tween:
	var tween: Tween = sprite.create_tween()
	var step_seconds: float = settings.shake_seconds / (STEPS.size() + 1)
	for step: float in STEPS:
		tween.tween_property(sprite, ^"position", rest + Vector2(settings.shake_pixels * step, 0.0), step_seconds)
	tween.tween_property(sprite, ^"position", rest, step_seconds)
	return tween
