class_name ClickSound
extends SoundPlayer
## Clicks whenever any button is pressed. There is one for the whole program, so
## that changing between menu and game doesn't cut it off.

const NODE_NAME := "ClickSound"


## Call from every scene that can be started first.
static func add_to(tree: SceneTree) -> void:
	if not tree.root.has_node(NODE_NAME) and not tree.has_meta(NODE_NAME):
		tree.set_meta(NODE_NAME, true)
		# The root is still adding the scene that calls this.
		tree.root.add_child.call_deferred(ClickSound.new())


func _init() -> void:
	super(SoundCatalog.find(&"ui_click"))
	name = NODE_NAME
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	get_tree().node_added.connect(_connect_button)
	for button: Node in get_tree().root.find_children("*", "BaseButton", true, false):
		_connect_button(button)


func _connect_button(node: Node) -> void:
	if node is BaseButton and not (node as BaseButton).pressed.is_connected(trigger):
		(node as BaseButton).pressed.connect(trigger)
