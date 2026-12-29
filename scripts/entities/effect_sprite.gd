class_name EffectSprite
extends Sprite2D
## Plays an effect around its position. Removes itself afterwards, unless the
## effect loops.

var animation: SheetAnimation

var _time: float = 0.0


func _init(p_animation: SheetAnimation) -> void:
	animation = p_animation
	texture = animation.sheet
	hframes = animation.frame_count


func _process(delta: float) -> void:
	_time += delta
	if not animation.loops and _time >= animation.get_seconds():
		queue_free()
		return
	frame = animation.get_frame(_time)
