class_name Themes
extends RefCounted
## Ten environmental sectors: palette, background style and brick colours.

const NAMES := ["Aurora Docks", "Crimson Forge", "Glass Garden", "Deep Signal", "Chrome Dunes", "Frost Cathedral", "Void Circuit", "Storm Array", "Ember Orchard", "Zenith Core"]

# bg_top, bg_bottom, accent, accent2 ; style id ; 8 brick colours (as hex)
const DATA: Array = [
	{"top": "0b1030", "bot": "0a3a4e", "a1": "35e8c8", "a2": "9a6cff", "style": 0, "bricks": ["35e8c8", "4aa8ff", "8a7bff", "e46bff", "ff6bb0", "ffd166", "7be07b", "5fd0ff"]},
	{"top": "250a0f", "bot": "5a1a0c", "a1": "ff7a2f", "a2": "ffc23f", "style": 1, "bricks": ["ff5a3c", "ff8a2f", "ffc23f", "ff3c6e", "e0482f", "ffa86b", "c23a3a", "ffd98a"]},
	{"top": "06210f", "bot": "0b4a3a", "a1": "6bffb0", "a2": "d6ff6b", "style": 2, "bricks": ["6bffb0", "b5ff6b", "3be0a0", "7bd6ff", "ffe66b", "ff9ad0", "9affd6", "c8ff9a"]},
	{"top": "03102a", "bot": "062a6a", "a1": "4a9bff", "a2": "5cf2e0", "style": 3, "bricks": ["4a9bff", "5cf2e0", "7a7bff", "2bc4ff", "a06bff", "63ffc2", "3a6fe0", "8ad8ff"]},
	{"top": "2a1a06", "bot": "6a4a14", "a1": "ffd166", "a2": "ff9a4a", "style": 4, "bricks": ["ffd166", "ffb347", "f0e0a0", "e8a050", "ffe9a8", "d9a441", "ffc87a", "fff0c0"]},
	{"top": "081a30", "bot": "2a5a86", "a1": "bfeaff", "a2": "7ad0ff", "style": 5, "bricks": ["bfeaff", "7ad0ff", "a0b8ff", "d8f4ff", "86e0ee", "c0a8ff", "9ad0ff", "e8fbff"]},
	{"top": "10041c", "bot": "2a0a4a", "a1": "ff3cf0", "a2": "3cf0ff", "style": 6, "bricks": ["ff3cf0", "3cf0ff", "a63cff", "ff3c9a", "3c9aff", "d86bff", "6bffe6", "ff6bd0"]},
	{"top": "10102a", "bot": "2a2a5a", "a1": "ffe83c", "a2": "6b9aff", "style": 7, "bricks": ["ffe83c", "6b9aff", "9ad0ff", "ffd23c", "b06bff", "6bf0ff", "ffb03c", "e0e8ff"]},
	{"top": "2a0a1e", "bot": "5a1a3a", "a1": "ff6ba0", "a2": "ffa84a", "style": 8, "bricks": ["ff6ba0", "ffa84a", "ff4a6a", "ffd06b", "e86bff", "ff8a6b", "ffb0d0", "ff5a3c"]},
	{"top": "0a0a14", "bot": "1a1830", "a1": "ffffff", "a2": "ffd166", "style": 9, "bricks": ["ff5a7a", "ffb04a", "ffe84a", "6bffa0", "4acaff", "9a7bff", "ff7be0", "ffffff"]},
]

static func get_theme(sector: int) -> Dictionary:
	var d: Dictionary = DATA[clampi(sector, 0, 9)]
	var cols: Array[Color] = []
	for h in d["bricks"]:
		cols.append(Color(h))
	return {
		"name": NAMES[clampi(sector, 0, 9)],
		"top": Color(d["top"]), "bot": Color(d["bot"]), "a1": Color(d["a1"]), "a2": Color(d["a2"]),
		"style": int(d["style"]), "bricks": cols,
	}
