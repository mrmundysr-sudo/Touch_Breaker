class_name SaveStore
extends RefCounted
## Versioned JSON persistence (settings, progression, in-progress run). Atomic writes; corrupt or
## missing files fall back to defaults. Independent of the scene tree so it is unit-testable.

const VERSION := 1

var path: String
var data: Dictionary = {}

func _init(p_path: String = "user://touch_breaker.json") -> void:
	path = p_path
	data = defaults()

static func _zeros() -> Array:
	var a: Array = []
	a.resize(LevelGen.LEVEL_COUNT)
	a.fill(0)
	return a

static func defaults() -> Dictionary:
	return {
		"version": VERSION,
		"settings": {
			"mode": TPEMapper.Mode.HYBRID, "sensitivity": 1.0, "smoothing": 0.0, "handed": 0,
			"haptics": false, "music_vol": 0.7, "sfx_vol": 0.9, "music_on": true, "sfx_on": true,
			"quality": 2, "diag": false, "shake": true, "trails": true, "spin": 1, "yield_music": true,
		},
		"progress": {"unlocked": 1, "stars": _zeros(), "best": _zeros(), "high_score": 0, "total_score": 0, "last_level": 0, "plays": 0},
		"run": {},
	}

func load_file() -> bool:
	data = defaults()
	if not FileAccess.file_exists(path):
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return false
	_merge(data, parsed)
	_sanitize()
	return true

func _merge(dst: Dictionary, src: Dictionary) -> void:
	for k in src:
		if dst.has(k) and dst[k] is Dictionary and src[k] is Dictionary and k != "run":
			_merge(dst[k], src[k])
		else:
			dst[k] = src[k]

func _sanitize() -> void:
	var s: Dictionary = data["settings"]
	s["mode"] = clampi(int(s["mode"]), 0, 2)
	s["sensitivity"] = clampf(float(s["sensitivity"]), 0.4, 2.5)
	s["smoothing"] = clampf(float(s["smoothing"]), 0.0, 150.0)
	s["music_vol"] = clampf(float(s["music_vol"]), 0.0, 1.0)
	s["sfx_vol"] = clampf(float(s["sfx_vol"]), 0.0, 1.0)
	s["quality"] = clampi(int(s["quality"]), 0, 2)
	var p: Dictionary = data["progress"]
	p["unlocked"] = clampi(int(p["unlocked"]), 1, LevelGen.LEVEL_COUNT)
	var st: Array = p["stars"]
	var be: Array = p["best"]
	while st.size() < LevelGen.LEVEL_COUNT:
		st.append(0)
	while be.size() < LevelGen.LEVEL_COUNT:
		be.append(0)
	p["stars"] = st.slice(0, LevelGen.LEVEL_COUNT)
	p["best"] = be.slice(0, LevelGen.LEVEL_COUNT)
	if not (data["run"] is Dictionary):
		data["run"] = {}

func save_file() -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	f.close()
	var da := DirAccess.open(path.get_base_dir())
	if da == null:
		return false
	if FileAccess.file_exists(path):
		da.remove(path.get_file())
	return da.rename(tmp.get_file(), path.get_file()) == OK

# ---- progression helpers -----------------------------------------------------------------------------
func record_result(level: int, score: int, stars: int) -> bool:
	_sanitize()
	var p: Dictionary = data["progress"]
	var new_best: bool = score > int(p["best"][level])
	if new_best:
		p["best"][level] = score
	p["stars"][level] = maxi(int(p["stars"][level]), stars)
	p["unlocked"] = maxi(int(p["unlocked"]), mini(level + 2, LevelGen.LEVEL_COUNT))
	p["total_score"] = int(p["total_score"]) + score
	p["high_score"] = maxi(int(p["high_score"]), score)
	p["last_level"] = level
	return new_best

func total_stars() -> int:
	var n := 0
	for v in data["progress"]["stars"]:
		n += int(v)
	return n
