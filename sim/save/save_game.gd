class_name SaveGame
extends RefCounted
## Reads and writes saved games: JSON text, from any version of the game.
##
## "user://" is Godot's per-player folder. On a Mac it's
## ~/Library/Application Support/Godot/app_userdata/Fishery Tycoon/ and on the web it's
## kept in the browser. Project > Open User Data Folder shows it.

const PATH := "user://save.json"


static func to_text(state: GameState) -> String:
	# The last argument keeps every digit of each number.
	return JSON.stringify(SaveCodec.encode(state), "", false, true)


## Returns {"ok": true, "state": GameState, "pause_while_menus_open": bool or null} or
## {"ok": false, "why": String}. The web game kept its "Pause while menus are open"
## setting in the save; here it's a setting, so it's handed back separately
## (null when the save doesn't say).
static func from_text(text: String) -> Dictionary:
	# A JSON object reports a parse error quietly; JSON.parse_string() prints one to the console.
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return {"ok": false, "why": "This isn't a Fishery Tycoon save"}
	var save: Dictionary = json.data
	var result := SaveMigrations.upgrade(save)
	if not result.ok:
		return result
	# GDScript has no exceptions: if decode() hits damage the checks above missed, it stops
	# with an error in the console and returns null.
	var state: GameState = SaveCodec.decode(save)
	if state == null:
		return {"ok": false, "why": "This save is damaged"}
	return {"ok": true, "state": state, "pause_while_menus_open": save.get("pauseMenus")}


static func exists(path: String = PATH) -> bool:
	return FileAccess.file_exists(path)


static func write(state: GameState, path: String = PATH) -> Error:
	return write_text(to_text(state), path)


## Writes a temporary file and swaps it in, so a crash part-way can't ruin the old save.
static func write_text(text: String, path: String = PATH) -> Error:
	var temporary_path := path + ".new"
	var file := FileAccess.open(temporary_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var was_stored := file.store_string(text)
	file.close()
	if not was_stored:
		return ERR_FILE_CANT_WRITE
	return DirAccess.rename_absolute(temporary_path, path)


## Same results as from_text(). A save that can't be read is copied to
## "<name>.unreadable.json" first, so the next save doesn't wipe it out.
static func read(path: String = PATH) -> Dictionary:
	if not exists(path):
		return {"ok": false, "why": "There's no saved game"}
	var result := from_text(FileAccess.get_file_as_string(path))
	if not result.ok:
		DirAccess.copy_absolute(path, path.get_basename() + ".unreadable.json")
	return result
