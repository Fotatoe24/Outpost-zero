class_name CreditsPanel
extends Control
## Who made the game, and the licenses of the engine and the fonts.

const FONTS: Dictionary[String, String] = {
	"Pixelify Sans": "res://assets/ui_kit/fonts/LICENSE_Pixelify.txt",
	"Barlow Semi Condensed": "res://assets/ui_kit/fonts/LICENSE_Barlow.txt",
}
const MADE_BY := "Outpost Zero %s\n\nMade by Louis Phillip Falaminiano with Godot Engine.\nCode, art, sound and writing were made with the help of Claude.\n\n© 2026 Louis Phillip Falaminiano. All rights reserved."

@onready var _text: RichTextLabel = %Text


func _ready() -> void:
	(%Title as TitleBar).closed.connect(hide)
	hide()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("cancel_build"):
		hide()
		get_viewport().set_input_as_handled()


## The texts are only put together the first time.
func open() -> void:
	if _text.get_parsed_text().is_empty():
		_fill()
	_text.scroll_to_line(0)
	show()


func _fill() -> void:
	_text.add_text(MADE_BY % ProjectSettings.get_setting("application/config/version"))
	_add_title("Godot Engine")
	_text.add_text("This game uses Godot Engine, available under the following license:\n\n%s" % Engine.get_license_text().strip_edges())
	for font_name: String in FONTS:
		_add_title("Font: %s" % font_name)
		_text.add_text(FileAccess.get_file_as_string(FONTS[font_name]).strip_edges())
	_add_title("Used by Godot Engine")
	for component: Dictionary in Engine.get_copyright_info():
		for part: Dictionary in component["parts"]:
			_text.add_text("%s: © %s. License: %s\n" % [component["name"], ", © ".join(part["copyright"]), part["license"]])
	var licenses: Dictionary = Engine.get_license_info()
	for license_name: String in licenses:
		_add_title("License: %s" % license_name)
		_text.add_text((licenses[license_name] as String).strip_edges())


func _add_title(title: String) -> void:
	_text.add_text("\n\n\n")
	_text.push_color(UiColors.GOLD)
	_text.add_text(title)
	_text.pop()
	_text.add_text("\n\n")
