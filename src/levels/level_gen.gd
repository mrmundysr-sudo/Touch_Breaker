class_name LevelGen
extends RefCounted
## Procedural level generator: 100 levels = 10 sectors x 10 levels, every 10th is a boss.
## Levels are deterministic functions of their index (compact: no stored layouts), shaped by
## a pattern library + per-sector material mixes, then validated and repaired so that every
## destroyable brick is physically reachable.

const LEVEL_COUNT := 100
const COLS := 12

const SECTOR_NAMES: Array[String] = [
	"Aurora Docks", "Crimson Forge", "Glass Garden", "Deep Signal", "Chrome Dunes",
	"Frost Cathedral", "Void Circuit", "Storm Array", "Ember Orchard", "Zenith Core"]

const LEVEL_NAMES: Array = [
	["First Light", "Dock Lines", "Tidal Gate", "Beacon Row", "Signal Fall", "Ribbon Wake", "Harbor Prism", "Night Crane", "Polar Lift", "Sentinel Prime"],
	["Cinder Run", "Anvil Row", "Slag Bridge", "Ember Vault", "Hammerfall", "Molten Arc", "Blast Choir", "Iron Bloom", "Furnace Heart", "Forge Warden"],
	["Petal Glass", "Greenhouse", "Dew Lattice", "Fern Prism", "Thorn Pane", "Moss Facet", "Pollen Chime", "Terrarium", "Glasswing", "Prism Mantis"],
	["Sonar Drift", "Kelp Array", "Pressure", "Glowline", "Trench Pulse", "Lantern Bay", "Black Current", "Siren Net", "Abyss Gate", "Abyss Lantern"],
	["Mirage Row", "Dune Plates", "Brass Wind", "Chrome Tide", "Oasis Lock", "Sun Anvil", "Mercury Sand", "Gilded Maze", "Heat Haze", "Chrome Scarab"],
	["Rime Steps", "Icicle Choir", "Glacier Nave", "Snow Prism", "Frost Lace", "Crystal Aisle", "Hoarfrost", "Winter Rose", "Aurora Vault", "Frost Regent"],
	["Bit Rot", "Null Lattice", "Trace Route", "Dark Bus", "Parity Wall", "Ghost Gate", "Echo Matrix", "Overflow", "Kernel Panic", "Void Weaver"],
	["Static Field", "Arc Welder", "Tesla Rows", "Thunder Bay", "Ion Storm", "Spark Maze", "Voltage Choir", "Cell Charge", "Skyfall", "Storm Engine"],
	["Ash Blossom", "Spark Grove", "Cinder Orchard", "Fuse Branch", "Seed Burst", "Kindle Row", "Burning Bush", "Wildfire", "Phoenix Nest", "Ember Hydra"],
	["Prime Mover", "Axis Lock", "Photon Ladder", "Gravity Well", "Pulse Engine", "Mirror Core", "Spectrum", "Final Approach", "Singularity", "Zenith Core"],
]

# normal, tough, steel, armor, glass, crystal, explosive, gift, unbreak  (weights at full sector progress)
const SECTOR_MIX: Array = [
	[1.00, 0.30, 0.00, 0.00, 0.00, 0.00, 0.00, 0.04, 0.00],
	[0.80, 0.45, 0.30, 0.00, 0.00, 0.00, 0.16, 0.04, 0.00],
	[0.55, 0.20, 0.00, 0.00, 0.55, 0.40, 0.00, 0.05, 0.00],
	[0.70, 0.45, 0.20, 0.00, 0.10, 0.35, 0.00, 0.04, 0.05],
	[0.55, 0.30, 0.45, 0.30, 0.00, 0.00, 0.05, 0.06, 0.08],
	[0.50, 0.20, 0.00, 0.25, 0.30, 0.55, 0.00, 0.05, 0.05],
	[0.55, 0.30, 0.30, 0.15, 0.00, 0.15, 0.18, 0.05, 0.14],
	[0.50, 0.30, 0.30, 0.20, 0.10, 0.20, 0.12, 0.05, 0.08],
	[0.50, 0.30, 0.35, 0.10, 0.00, 0.10, 0.34, 0.06, 0.05],
	[0.40, 0.30, 0.30, 0.25, 0.18, 0.25, 0.18, 0.06, 0.10],
]
const MIX_CHARS := ["1", "2", "3", "4", "g", "c", "x", "p", "#"]

const SPRITES: Array = [
	["..##....##..", ".####..####.", "############", "############", ".##########.", "..########..", "...######...", "....####....", ".....##....."],
	["..#......#..", "...#....#...", "..########..", ".###.##.###.", "############", "#.########.#", "#.#......#.#", "...##..##..."],
	["#....##....#", "##..####..##", "############", "############", ".##########.", ".##########."],
	[".....##.....", ".....##.....", "############", ".##########.", "..########..", "...######...", "..###..###..", ".##......##."],
	[".....##.....", "....####....", "...######...", "..########..", ".####..####.", "####....####", "###......###"],
	["...######...", "..########..", ".##.####.##.", "############", "############", "..##.##.##..", "...#.##.#...", "..#......#.."],
]

static var _cache: Dictionary = {}

static func get_level(i: int) -> LevelDef:
	i = clampi(i, 0, LEVEL_COUNT - 1)
	if _cache.has(i):
		return _cache[i]
	var d := generate(i)
	_cache[i] = d
	return d

# ------------------------------------------------------------------------------------------------------------
static func generate(i: int) -> LevelDef:
	var def := LevelDef.new()
	def.index = i
	def.sector = i / 10
	def.number = i % 10 + 1
	def.title = LEVEL_NAMES[def.sector][i % 10]
	def.ball_speed = 400.0 + 2.6 * float(i)
	def.seed_value = 7919 * (i + 1) + 13
	var rng := RandomNumberGenerator.new()
	rng.seed = def.seed_value
	var boss_level := def.number == 10
	var progress := float(def.number - 1) / 9.0           # within-sector 0..1
	var diff := float(i) / float(LEVEL_COUNT - 1)
	if boss_level:
		_make_boss_level(def, rng)
	else:
		_make_regular(def, rng, progress, diff)
	repair(def)
	return def

static func _make_boss_level(def: LevelDef, rng: RandomNumberGenerator) -> void:
	var s := def.sector
	const MOVES := [0, 4, 2, 1, 3, 0, 2, 3, 1, 2]
	const ATTACKS := [0, 1, 2, 3, 0, 2, 4, 1, 4, 2]
	def.boss = {
		"name": def.title, "variant": s, "move": MOVES[s], "attack": ATTACKS[s],
		"hp": 8 + 2 * s + (4 if s == 9 else 0), "radius": 0.082, "cy": 0.18, "amp": 0.26 + 0.01 * s,
		"speed": 0.75 + 0.07 * s, "rate": 2.3 - 0.1 * s,
	}
	def.drop_rate = 0.16
	var kinds: Array[String] = []
	var colors: Array[String] = []
	for r in 9:
		kinds.append(".".repeat(COLS))
		colors.append("0".repeat(COLS))
	# guard rows: a symmetric arc of tougher bricks below the boss
	var mix: Array = SECTOR_MIX[s]
	for r in 3:
		var row := ""
		var crow := ""
		for c in COLS:
			var half := absf(float(c) - 5.5)
			var present := (half > 1.5 + r) or (r == 2 and half > 0.5)
			if present and rng.randf() < 0.85:
				var ch := "2" if (r == 0 and s >= 1) else "1"
				if s >= 4 and r == 0 and (c % 4 == 0):
					ch = "3"
				if s >= 6 and r == 2 and (c == 0 or c == COLS - 1):
					ch = "#"
				if (s % 3 == 0) and r == 1 and (c % 3 == 1):
					ch = "x"
				if mix[7] > 0.0 and c == 3 and r == 1:
					ch = "p"
				row += ch
			else:
				row += "."
			crow += str((c + r * 2 + s) % 8)
		kinds.append(row)
		colors.append(crow)
	def.kinds = kinds
	def.colors = colors

static func _make_regular(def: LevelDef, rng: RandomNumberGenerator, progress: float, diff: float) -> void:
	var rows := clampi(6 + int(round(diff * 3.0)) + rng.randi_range(0, 3), 6, 12)
	if def.sector >= 6 and (def.number == 3 or def.number == 7):
		rows = mini(rows, 10)       # leave room for a sweeper
	var mask := _pattern(rng.randi_range(0, 19), rows, rng, def.sector)
	rows = mask.size()
	# material weights scaled by within-sector progress
	var mix: Array = SECTOR_MIX[def.sector]
	var scale := 0.35 + 0.95 * progress + 0.25 * diff
	var w: Array[float] = []
	for k in 9:
		w.append(float(mix[k]) * (1.0 if k == 0 else scale))
	if def.sector == 0 and def.number == 1:
		for k in range(1, 9):
			w[k] = 0.0
	var color_mode := rng.randi_range(0, 4)
	var color_off := rng.randi_range(0, 7)
	var kinds: Array[String] = []
	var colors: Array[String] = []
	var total_w := 0.0
	for x in w:
		total_w += x
	var unbreak := 0
	var cells := 0
	for r in rows:
		var row := ""
		var crow := ""
		for c in COLS:
			if mask[r][c] == 0:
				row += "."
				crow += "0"
				continue
			cells += 1
			var roll := rng.randf() * total_w
			var pick := 0
			for k in 9:
				roll -= w[k]
				if roll <= 0.0:
					pick = k
					break
			if pick == 8 and unbreak > cells / 6:
				pick = 0
			if pick == 8:
				unbreak += 1
			row += MIX_CHARS[pick]
			var ci := 0
			match color_mode:
				0: ci = r + color_off
				1: ci = c / 2 + color_off
				2: ci = int(round(Vector2(c - 5.5, (r - rows * 0.5) * 2.0).length())) + color_off
				3: ci = r + c / 2 + color_off
				_: ci = (r * 3 + c * 5 + color_off) % 8
			crow += str(posmod(ci, 8))
		kinds.append(row)
		colors.append(crow)
	# guarantee a few gift bricks
	var gifts := 0
	for r in rows:
		gifts += kinds[r].count("p")
	var tries := 0
	while gifts < 2 and tries < 60:
		tries += 1
		var rr := rng.randi_range(0, rows - 1)
		var cc := rng.randi_range(0, COLS - 1)
		if kinds[rr][cc] == "1" or kinds[rr][cc] == "2":
			kinds[rr] = kinds[rr].substr(0, cc) + "p" + kinds[rr].substr(cc + 1)
			gifts += 1
	def.kinds = kinds
	def.colors = colors
	def.drop_rate = 0.07 + 0.02 * diff
	# moving obstacles
	var sec := def.sector
	var n := def.number
	var obstacles: Array = []
	if sec >= 1 and (n == 4 or n == 8 or (sec >= 4 and n == 2)):
		obstacles.append({"kind": "slide", "cx": 0.5, "cy": float(rows) + 2.6, "ax": 0.28, "speed": 0.9 + 0.05 * sec, "phase": rng.randf() * 6.0, "len": 0.075, "th": 7.0})
	if sec >= 3 and (n == 5 or n == 9):
		obstacles.append({"kind": "orbit", "cx": 0.28 if (n % 2 == 1) else 0.72, "cy": float(rows) + 3.2, "ax": 0.09, "speed": 1.2 + 0.05 * sec, "phase": rng.randf() * 6.0, "len": 0.0, "th": 15.0})
		if sec >= 6:
			obstacles.append({"kind": "orbit", "cx": 0.72, "cy": float(rows) + 3.2, "ax": 0.09, "speed": -1.3, "phase": rng.randf() * 6.0, "len": 0.0, "th": 15.0})
	if sec >= 6 and (n == 3 or n == 7):
		obstacles.append({"kind": "sweep", "cx": 0.5, "cy": float(rows) + 4.6, "ax": 0.0, "speed": 0.8 + 0.04 * sec, "phase": rng.randf() * 6.0, "len": 0.1, "th": 6.0})
	def.obstacles = obstacles

# ---- patterns -------------------------------------------------------------------------------------------------------------
static func _blank(rows: int) -> Array:
	var m: Array = []
	for r in rows:
		var row := PackedByteArray()
		row.resize(COLS)
		m.append(row)
	return m

static func _sym(m: Array) -> void:
	for row in m:
		for c in COLS / 2:
			row[COLS - 1 - c] = row[c]

static func _pattern(kind: int, rows: int, rng: RandomNumberGenerator, sector: int) -> Array:
	var m := _blank(rows)
	var cx := (COLS - 1) * 0.5
	var cyr := (rows - 1) * 0.5
	match kind:
		0:    # slabs with gaps
			for r in rows:
				for c in COLS:
					m[r][c] = 0 if (r % 3 == 2) else 1
		1:    # checker
			for r in rows:
				for c in COLS:
					m[r][c] = 1 if (r + c) % 2 == 0 else 0
		2:    # diamond
			for r in rows:
				for c in COLS:
					m[r][c] = 1 if absf(c - cx) / cx + absf(r - cyr) / maxf(cyr, 0.5) <= 1.05 else 0
		3:    # pyramid
			for r in rows:
				for c in COLS:
					m[r][c] = 1 if absf(c - cx) <= (r + 0.5) * cx / rows + 0.5 else 0
		4:    # inverted pyramid
			for r in rows:
				for c in COLS:
					m[r][c] = 1 if absf(c - cx) <= (rows - r - 0.5) * cx / rows + 0.5 else 0
		5:    # hourglass
			for r in rows:
				for c in COLS:
					var lim := absf(r - cyr) / maxf(cyr, 0.5) * cx
					m[r][c] = 1 if absf(c - cx) <= lim + 0.6 else 0
		6:    # vertical stripes
			for r in rows:
				for c in COLS:
					m[r][c] = 1 if c % 3 != 2 else (1 if r % 4 == 0 else 0)
		7:    # zigzag
			for r in rows:
				for c in COLS:
					var z := absi((r * 2) % 8 - 4)
					m[r][c] = 1 if absi((c % 8) - z) <= 1 else 0
		8:    # concentric rectangles
			for r in rows:
				for c in COLS:
					var d := mini(mini(c, COLS - 1 - c), mini(r, rows - 1 - r))
					m[r][c] = 1 if d % 2 == 0 else 0
		9:    # chevrons
			for r in rows:
				for c in COLS:
					var d := int(absf(c - cx))
					m[r][c] = 1 if (r + d) % 3 == 0 or (r + d) % 3 == 1 else 0
		10:   # fortress
			for r in rows:
				for c in COLS:
					m[r][c] = 1 if (r >= rows - 3 or c < 2 or c > COLS - 3 or (r % 2 == 0 and c % 2 == 0)) else 0
		11:   # donut
			for r in rows:
				for c in COLS:
					var d := Vector2((c - cx) * 0.55, (r - cyr)).length()
					m[r][c] = 1 if d > 1.2 and d < maxf(cyr + 0.8, 3.0) else 0
		12:   # waves
			for r in rows:
				for c in COLS:
					var y := cyr + sin(c * 0.75) * cyr * 0.7
					m[r][c] = 1 if absf(r - y) < 1.6 else 0
		13:   # X
			for r in rows:
				for c in COLS:
					var diag := absf(c - (r / maxf(rows - 1.0, 1.0)) * (COLS - 1))
					var diag2 := absf(c - (1.0 - r / maxf(rows - 1.0, 1.0)) * (COLS - 1))
					m[r][c] = 1 if minf(diag, diag2) < 1.6 else 0
		14:   # symmetric scatter
			for r in rows:
				for c in COLS / 2:
					m[r][c] = 1 if rng.randf() < 0.68 else 0
			_sym(m)
		15:   # stairs
			for r in rows:
				for c in COLS:
					m[r][c] = 1 if c >= r * 12 / maxi(rows, 1) - 1 and c <= r * 12 / maxi(rows, 1) + 4 else 0
		16, 17, 18:   # sprites
			var sp: Array = SPRITES[rng.randi_range(0, SPRITES.size() - 1)]
			var off := 0 if sp.size() >= rows else 0
			m = _blank(maxi(sp.size() + 1, mini(rows, sp.size() + 2)))
			for r in sp.size():
				for c in COLS:
					m[r + off][c] = 1 if sp[r][c] == "#" else 0
		_:    # comb + gaps
			for r in rows:
				for c in COLS:
					m[r][c] = 1 if (c % 2 == 0 or r < 3) else 0
	# thin the pattern slightly for variety, keeping symmetry
	if kind != 14 and rng.randf() < 0.35:
		for r in m.size():
			for c in COLS / 2:
				if rng.randf() < 0.08:
					m[r][c] = 0
					m[r][COLS - 1 - c] = 0
	# trim empty leading rows is NOT done: levels start at the top for predictable layout.
	return m

# ---- validation / repair -------------------------------------------------------------------------------------------------------
## Returns a list of problems (empty = valid).
static func validate(def: LevelDef) -> Array[String]:
	var problems: Array[String] = []
	if def.kinds.size() < 1 or def.kinds.size() > 14:
		problems.append("bad row count %d" % def.kinds.size())
	if def.colors.size() != def.kinds.size():
		problems.append("colour grid size mismatch")
	for r in def.kinds.size():
		if def.kinds[r].length() != COLS:
			problems.append("row %d width %d" % [r, def.kinds[r].length()])
	if problems.size() > 0:
		return problems
	if def.is_boss():
		if def.boss.get("hp", 0) <= 0:
			problems.append("boss hp")
	elif def.count_destroyable() < 8:
		problems.append("too few destroyable bricks (%d)" % def.count_destroyable())
	var un := _unreachable(def)
	if un > 0:
		problems.append("%d unreachable destroyable bricks" % un)
	var total := 0
	var hard := 0
	for row in def.kinds:
		for ch in row:
			if ch != ".":
				total += 1
				if ch == "#":
					hard += 1
	if total > 0 and float(hard) / total > 0.34:
		problems.append("too many unbreakable bricks")
	for o in def.obstacles:
		var y: float = float(o.get("cy", 0.0))
		if y < def.rows() + 1.5:
			problems.append("obstacle overlaps brick area")
	return problems

## Counts destroyable bricks that can never be touched by a ball given the unbreakable layout.
static func _unreachable(def: LevelDef) -> int:
	var rows := def.rows()
	var grid: Array = []
	for r in rows:
		var row := PackedByteArray()
		row.resize(COLS)
		for c in COLS:
			var ch := def.kinds[r][c]
			row[c] = 0 if ch == "." else (2 if ch == "#" else 1)   # 0 empty 1 destroyable 2 solid
		grid.append(row)
	# open region: empty cells connected (4-way) to the bottom of the grid or the top margin row (-1)
	var changed := true
	var guard := 0
	while changed and guard < 400:
		changed = false
		guard += 1
		var open := _open_cells(grid, rows)
		for r in rows:
			for c in COLS:
				if grid[r][c] == 1 and _exposed(open, r, c, rows):
					grid[r][c] = 0
					changed = true
	var left := 0
	for r in rows:
		for c in COLS:
			if grid[r][c] == 1:
				left += 1
	return left

static func _open_cells(grid: Array, rows: int) -> Array:
	var open: Array = []
	for r in rows:
		var row := PackedByteArray()
		row.resize(COLS)
		open.append(row)
	var stack: Array[Vector2i] = []
	for c in COLS:
		if grid[rows - 1][c] == 0:
			open[rows - 1][c] = 1
			stack.append(Vector2i(c, rows - 1))
	while not stack.is_empty():
		var p: Vector2i = stack.pop_back()
		for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = p + dv
			if n.x < 0 or n.x >= COLS or n.y < 0 or n.y >= rows:
				continue
			if open[n.y][n.x] == 0 and grid[n.y][n.x] == 0:
				open[n.y][n.x] = 1
				stack.append(n)
	return open

static func _exposed(open: Array, r: int, c: int, rows: int) -> bool:
	if r == rows - 1:
		return true      # bottom row bricks face the open play area
	for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var nr: int = r + dv.y
		var nc: int = c + dv.x
		if nr >= 0 and nr < rows and nc >= 0 and nc < COLS and open[nr][nc] == 1:
			return true
	return false

## Repairs generated levels: converts unbreakable blockers to normal bricks until everything is reachable.
static func repair(def: LevelDef) -> void:
	# drop trailing empty rows
	while def.kinds.size() > 1 and def.kinds[def.kinds.size() - 1] == ".".repeat(COLS):
		def.kinds.pop_back()
		def.colors.pop_back()
	# Unbreakable bricks directly beneath a destroyable one make "cave" bricks that can only be hit from
	# the sides (needle-in-a-haystack frustration). Turn those into tough bricks.
	for r in range(1, def.rows()):
		for c in COLS:
			if def.kinds[r][c] == "#" and def.kinds[r - 1][c] != "." and def.kinds[r - 1][c] != "#":
				def.kinds[r] = def.kinds[r].substr(0, c) + "2" + def.kinds[r].substr(c + 1)
	var guard := 0
	while _unreachable(def) > 0 and guard < 200:
		guard += 1
		var done := false
		for r in range(def.rows() - 1, -1, -1):
			for c in COLS:
				if def.kinds[r][c] == "#":
					def.kinds[r] = def.kinds[r].substr(0, c) + "1" + def.kinds[r].substr(c + 1)
					done = true
					break
			if done:
				break
		if not done:
			# no unbreakables left yet still unreachable => carve a column corridor
			for r in def.rows():
				def.kinds[r] = def.kinds[r].substr(0, 5) + "." + def.kinds[r].substr(6)
			break
	# keep the sparse row 0 style: ensure at least a handful of bricks
	if not def.is_boss() and def.count_destroyable() < 10:
		for c in COLS:
			def.kinds[0] = def.kinds[0].substr(0, c) + "1" + def.kinds[0].substr(c + 1)
