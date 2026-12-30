class_name WorkerPerson
extends Resource
## Someone who can come to work here. They are part of data/workers.tres.

## Written to save files, so never change it once released.
@export var id: StringName
@export var name: String
## Which of the two sheets of each job shows them: 0 or 1.
@export_range(0, 1) var look: int = 0
## Said once, on arriving.
@export var arrival_line: String
