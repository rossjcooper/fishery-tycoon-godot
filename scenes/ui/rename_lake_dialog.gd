class_name RenameLakeDialog
extends Control
## The "Rename the lake" pop-up. A menu, so it pauses the game while it's open
## (see Game.menu_opened).

signal lake_renamed(new_name: String)
signal rename_refused(why: String)

@onready var name_edit: LineEdit = %NameEdit
@onready var save_button: Button = %SaveButton
@onready var cancel_button: Button = %CancelButton


func _ready() -> void:
	hide()
	save_button.pressed.connect(_save)
	cancel_button.pressed.connect(close)
	name_edit.text_submitted.connect(_save.unbind(1))   # Enter, or Done on a phone


func open() -> void:
	name_edit.text = Game.simulation.lake_name()
	show()
	name_edit.grab_focus()
	name_edit.select_all()
	Game.menu_opened(self)


func close() -> void:
	hide()
	Game.menu_closed(self)


## Escape closes it. _input comes before the text box, which would otherwise take the key.
func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _save() -> void:
	var result := Game.simulation.rename_lake(name_edit.text)
	if not result.ok:
		rename_refused.emit(result.why)
		return
	close()
	lake_renamed.emit(result.name)
