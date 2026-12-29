class_name AnimationCatalog
extends RefCounted
## Every animation in data/animations.

## Loaded on first use. Preloading them could run before SheetAnimation has
## compiled, which leaves the resources without their script.
const PATHS: Array[String] = [
	"res://data/animations/walk.tres",
	"res://data/animations/idle.tres",
	"res://data/animations/chop.tres",
	"res://data/animations/mine.tres",
	"res://data/animations/pick.tres",
	"res://data/animations/hammer.tres",
	"res://data/animations/eat.tres",
	"res://data/animations/drink.tres",
	"res://data/animations/collapse.tres",
	"res://data/animations/fx_wood.tres",
	"res://data/animations/fx_stone.tres",
	"res://data/animations/fx_leaf.tres",
	"res://data/animations/fx_spark.tres",
	"res://data/animations/fx_dust.tres",
	"res://data/animations/fx_sleep.tres",
]

static var _animations: Dictionary[StringName, SheetAnimation] = {}


static func get_all() -> Array[SheetAnimation]:
	if _animations.is_empty():
		for path: String in PATHS:
			var animation: SheetAnimation = load(path)
			_animations[animation.id] = animation
	return _animations.values()


static func find(id: StringName) -> SheetAnimation:
	get_all()
	return _animations.get(id)
