extends Node
## Autoload wrapper around SaveStore (user://touch_breaker.json).

var store := SaveStore.new()
var settings: Dictionary
var progress: Dictionary

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	store.load_file()
	_refresh()

func _refresh() -> void:
	settings = store.data["settings"]
	progress = store.data["progress"]

func flush() -> void:
	store.save_file()

func set_run(snapshot: Dictionary) -> void:
	store.data["run"] = snapshot
	store.save_file()

func clear_run() -> void:
	if not (store.data["run"] as Dictionary).is_empty():
		store.data["run"] = {}
		store.save_file()

func get_run() -> Dictionary:
	return store.data["run"]

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		store.save_file()
