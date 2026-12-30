class_name Shake
extends RefCounted
## Shakes something for a moment, usually a sprite sideways.

## Share of the full distance for each step, before it comes to rest.
const STEPS: Array[float] = [1.0, -1.0, 0.5]


static func play(sprite: Sprite2D, settings: PlayerSettings, rest := Vector2.ZERO) -> Tween:
	return play_on(sprite, ^"position", rest, Vector2(settings.shake_pixels, 0.0), settings.shake_seconds)


## `property` moves up to `distance` away from `rest`, and ends there.
static func play_on(node: Node, property: NodePath, rest: Vector2, distance: Vector2, seconds: float) -> Tween:
	var tween: Tween = node.create_tween()
	var step_seconds: float = seconds / (STEPS.size() + 1)
	for step: float in STEPS:
		tween.tween_property(node, property, rest + distance * step, step_seconds)
	tween.tween_property(node, property, rest, step_seconds)
	return tween
