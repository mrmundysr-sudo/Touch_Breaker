extends TestCase
## Save / restore: settings, progression, corrupt files, atomic writes.

const P := "user://test_save.json"

func _clean() -> void:
	for p in [P, P + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

func test_roundtrip_settings_and_progress() -> void:
	_clean()
	var s := SaveStore.new(P)
	s.data["settings"]["mode"] = TPEMapper.Mode.RELATIVE
	s.data["settings"]["sensitivity"] = 1.4
	s.data["settings"]["haptics"] = true
	s.record_result(0, 5000, 3)
	ok(s.save_file(), "saved")
	var s2 := SaveStore.new(P)
	ok(s2.load_file(), "loaded")
	eq(s2.data["settings"]["mode"], TPEMapper.Mode.RELATIVE, "mode")
	near(s2.data["settings"]["sensitivity"], 1.4, 0.001, "sensitivity")
	eq(s2.data["settings"]["haptics"], true, "haptics")
	eq(int(s2.data["progress"]["unlocked"]), 2, "next level unlocked")
	eq(int(s2.data["progress"]["stars"][0]), 3, "stars")
	eq(int(s2.data["progress"]["best"][0]), 5000, "best")
	_clean()

func test_best_score_and_stars_never_decrease() -> void:
	var s := SaveStore.new(P)
	s.record_result(3, 9000, 3)
	var nb := s.record_result(3, 4000, 1)
	ok(not nb, "lower score is not a new best")
	eq(int(s.data["progress"]["best"][3]), 9000, "best kept")
	eq(int(s.data["progress"]["stars"][3]), 3, "stars kept")
	eq(int(s.data["progress"]["unlocked"]), 5, "unlock progression")

func test_corrupt_file_falls_back_to_defaults() -> void:
	_clean()
	var f := FileAccess.open(P, FileAccess.WRITE)
	f.store_string("{not json")
	f.close()
	var s := SaveStore.new(P)
	ok(not s.load_file(), "reports failure")
	eq(int(s.data["progress"]["unlocked"]), 1, "defaults")
	_clean()

func test_out_of_range_values_are_sanitised() -> void:
	_clean()
	var f := FileAccess.open(P, FileAccess.WRITE)
	f.store_string(JSON.stringify({"settings": {"mode": 99, "sensitivity": 50, "music_vol": -3}, "progress": {"unlocked": 9999}}))
	f.close()
	var s := SaveStore.new(P)
	s.load_file()
	eq(s.data["settings"]["mode"], 2, "mode clamped")
	ok(float(s.data["settings"]["sensitivity"]) <= 2.5, "sens clamped")
	eq(float(s.data["settings"]["music_vol"]), 0.0, "volume clamped")
	eq(int(s.data["progress"]["unlocked"]), 100, "unlock clamped")
	eq((s.data["progress"]["stars"] as Array).size(), 100, "arrays padded")
	_clean()

func test_run_snapshot_persists() -> void:
	_clean()
	var sim := BreakerSim.new()
	sim.start_level(LevelGen.get_level(7), FieldSpec.portrait(), 1)
	sim.launch()
	for i in 90:
		sim.step(1.0 / 60.0, sim.paddle_x)
	var s := SaveStore.new(P)
	s.data["run"] = sim.to_dict()
	s.save_file()
	var s2 := SaveStore.new(P)
	s2.load_file()
	var sim2 := BreakerSim.new()
	sim2.start_level(LevelGen.get_level(7), FieldSpec.portrait(), 9)
	ok(sim2.from_dict(s2.data["run"]), "run restored from disk")
	eq(sim2.score, sim.score, "score restored")
	_clean()
