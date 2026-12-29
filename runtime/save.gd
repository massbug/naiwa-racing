extends RefCounted
## The desktop user directory follows the project title. Read the earlier
## edition only until the first save. Never move, patch or erase its files.
const FILE := "user://rally.cfg"
const PREVIOUS_TITLE := "奶团飞车"

static func earlier_file() -> String:
	var folder := OS.get_user_data_dir().simplify_path()
	if folder.get_file()!="奶蛙飞车" or OS.has_feature("mobile"):
		return ""
	return folder.get_base_dir().path_join(PREVIOUS_TITLE).path_join("rally.cfg")

static func read_into(config: ConfigFile) -> void:
	var path := FILE
	if not FileAccess.file_exists(path):
		path = earlier_file()
		if path.is_empty() or not FileAccess.file_exists(path):
			# Only new profiles opt in. Even a mute saved on the loading
			# screen must carry this flag until the player finishes or skips.
			config.set_value("game","tutorial_done",false)
			return
	if config.load(path)!=OK:
		push_warning("无法读取比赛存档")
