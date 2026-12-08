extends Node
## Root: owns the animated background, the (attract-demo | live) game screen and the menu screens.

enum View { TITLE, LEVELS, SETTINGS, GAME }

var bg: BgView
var game: GameScreen
var title: TitleScreen
var levels: LevelSelect
var settings: SettingsScreen
var shade: ColorRect
var view: int = View.TITLE
var vp := Vector2.ZERO

func _ready() -> void:
	get_tree().set_auto_accept_quit(false)
	get_tree().root.min_size = Vector2i(320, 320)
	bg = BgView.new()
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	game = GameScreen.new()
	game.bg_ref = bg
	add_child(game)
	shade = ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.03, 0.55)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.z_index = 5
	add_child(shade)
	title = TitleScreen.new()
	levels = LevelSelect.new()
	settings = SettingsScreen.new()
	for s in [title, levels, settings]:
		s.z_index = 10
		add_child(s)
		s.go.connect(_on_go)
	settings.changed.connect(_apply_settings)
	game.go.connect(_on_game_go)
	get_tree().root.size_changed.connect(_relayout)
	Save.store.data["progress"]["launches"] = int(Save.progress.get("launches", 0)) + 1
	_apply_settings()
	_show(View.TITLE)

func _apply_settings() -> void:
	bg.set_quality(int(Save.settings["quality"]))
	AudioHub.apply_settings()
	if game.sim != null:
		game.apply_settings()

func _relayout() -> void:
	vp = get_viewport().get_visible_rect().size
	bg.layout(vp)
	shade.size = vp
	for s in [title, levels, settings]:
		s.set_viewport(vp)

func _show(v: int) -> void:
	view = v
	_relayout()
	title.visible = v == View.TITLE
	levels.visible = v == View.LEVELS
	settings.visible = v == View.SETTINGS
	title.active = title.visible
	levels.active = levels.visible
	settings.active = settings.visible
	game.visible = v == View.TITLE or v == View.GAME
	match v:
		View.TITLE:
			Save.flush()
			title.rebuild()
			_start_demo()
			shade.visible = true
			AudioHub.play_music(10)
			AudioHub.duck(false)
		View.LEVELS:
			levels.rebuild()
			shade.visible = true
		View.SETTINGS:
			settings.rebuild()
			shade.visible = true
		View.GAME:
			shade.visible = false

func _start_demo() -> void:
	var n := randi_range(0, LevelGen.LEVEL_COUNT - 1)
	game.start_level(n, false, true)
	bg.set_sector(n / 10)
	title.accent = Themes.get_theme(n / 10)["a1"]

func _on_go(action: String, arg: int) -> void:
	match action:
		"play":
			_play(arg, false)
		"play_run":
			_play(arg, true)
		"levels":
			_show(View.LEVELS)
		"settings":
			_show(View.SETTINGS)
		"title":
			_show(View.TITLE)

func _play(idx: int, resume: bool) -> void:
	_show(View.GAME)
	game.start_level(idx, resume)
	bg.set_sector(LevelGen.get_level(idx).sector)

func _on_game_go(action: String, arg: int) -> void:
	match action:
		"title":
			_show(View.TITLE)
		"started", "demo_level":
			if action == "started":
				bg.set_sector(arg / 10)
			else:
				title.accent = Themes.get_theme(arg / 10)["a1"]

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		Save.flush()
		get_tree().quit()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		match view:
			View.LEVELS, View.SETTINGS:
				_show(View.TITLE)
			View.TITLE:
				Save.flush()
				get_tree().quit()
	elif what == NOTIFICATION_APPLICATION_PAUSED:
		Save.flush()
