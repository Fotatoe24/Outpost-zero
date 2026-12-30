class_name StoryText
extends Resource
## One log, note, line on the radio or entry of the survivor. They are part of
## data/story.tres.

## Written to save files, so never change it once released.
@export var id: StringName
## One of StorySettings.authors, whose heading it is under in the journal.
@export var author: String
## Only main logs have one.
@export var title: String
@export_multiline var text: String
## What makes it appear, for entries and radio lines. See Story.happen().
@export var event: StringName
## Where notes are found.
@export var ruin_kind: RuinDefinition.Kind
