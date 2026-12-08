extends Node2D
## Visual check: renders the board for a given level/sector to a PNG.
## godot --path . --rendering-driver opengl3 res://tools/shot_gallery.tscn -- <level> <portrait|landscape> <out.png> [frames]
var bg: BgView
var board: BoardView
var sim: BreakerSim
var bot: Bot
var frames := 90
var out := "/tmp/shot.png"

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var level := int(args[0]) if args.size() > 0 else 0
	var land := args.size() > 1 and args[1] == "landscape"
	out = args[2] if args.size() > 2 else out
	frames = int(args[3]) if args.size() > 3 else 90
	var vp := Vector2(1080, 2400) if not land else Vector2(2400, 1080)
	get_window().size = Vector2i(vp)
	get_window().content_scale_size = Vector2i(0, 0)
	bg = BgView.new()
	add_child(bg)
	bg.set_sector(level / 10)
	bg.layout(vp)
	board = BoardView.new()
	add_child(board)
	var f := FieldSpec.landscape_field() if land else FieldSpec.portrait(1180.0)
	sim = BreakerSim.new()
	sim.start_level(LevelGen.get_level(level), f, 5)
	board.setup(sim, level / 10)
	var s := minf(vp.x / f.w, (vp.y * 0.78) / f.h) if not land else (vp.y * 0.8) / f.h
	board.set_layout(Vector2((vp.x - f.w * s) * 0.5, 150.0 if not land else 30.0), s)
	bot = Bot.new(sim, 3)
	sim.launch()
	_run.call_deferred()

func _run() -> void:
	for i in frames:
		var dt := 1.0 / 60.0
		sim.step(dt, bot.decide(dt))
		for e in sim.drain_events():
			_ev(e)
		board.tick(dt)
		board.mark_bricks()
		await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out)
	print("saved ", out)
	get_tree().quit()

func _ev(e: Dictionary) -> void:
	match e["t"]:
		&"brick_break":
			var cols: Array = board.theme["bricks"]
			board.fx.brick_break(e["pos"], cols[e["color"]], e["kind"], Vector2(60, 28))
			board.fx.popup(e["pos"], "+%d" % e["score"], Color.WHITE, 20.0)
		&"explosion":
			board.fx.explosion(e["pos"], e["radius"])
