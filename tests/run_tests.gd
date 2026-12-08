extends SceneTree
## Headless test runner:
##   godot --headless --path . -s tests/run_tests.gd [-- filter]
## Discovers tests/test_*.gd, runs every method named test_*.

func _initialize() -> void:
	var filter := ""
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		filter = args[0]
	var dir := DirAccess.open("res://tests")
	var files: Array[String] = []
	for f in dir.get_files():
		if f.begins_with("test_") and f.ends_with(".gd") and f != "test_case.gd":
			if filter == "" or f.contains(filter):
				files.append(f)
	files.sort()
	var total := 0
	var failed := 0
	var assertions := 0
	var t_all := Time.get_ticks_msec()
	for f in files:
		var script: GDScript = load("res://tests/" + f)
		if script == null or not script.can_instantiate():
			print("[LOAD-FAIL] ", f)
			failed += 1
			continue
		var inst = script.new()
		var methods: Array[String] = []
		for m in script.get_script_method_list():
			if String(m.name).begins_with("test_"):
				methods.append(m.name)
		methods.sort()
		for mname in methods:
			total += 1
			inst.current = "%s::%s" % [f, mname]
			var before: int = inst.failures.size()
			var t0 := Time.get_ticks_msec()
			inst.call(mname)
			var dt := Time.get_ticks_msec() - t0
			if inst.failures.size() > before:
				failed += 1
				print("[FAIL] ", inst.current)
				for i in range(before, inst.failures.size()):
					print("       ", inst.failures[i])
			else:
				print("[ ok ] %s  (%d ms)" % [inst.current, dt])
		assertions += inst.assertions
	print("")
	print("=== %d tests, %d failed, %d assertions, %.1f s ===" % [total, failed, assertions, (Time.get_ticks_msec() - t_all) / 1000.0])
	quit(1 if failed > 0 else 0)
