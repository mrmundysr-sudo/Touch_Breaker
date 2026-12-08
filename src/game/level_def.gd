class_name LevelDef
extends RefCounted
## Compact level description. Brick layout is two parallel character grids (12 columns).
##
## kinds:  '.' empty  '1' normal  '2' tough(2 hits)  '3' steel(3)  '4' armor(4)  '#' unbreakable
##         'g' glass  'c' crystal  'x' explosive  'p' gift (guaranteed power-up)
## colors: '0'..'7' palette index (ignored for empty cells)

var index: int = 0               ## 0-based global level index
var sector: int = 0              ## 0..9
var number: int = 1              ## 1..10 inside the sector
var title: String = ""
var kinds: Array[String] = []
var colors: Array[String] = []
var obstacles: Array = []        ## Array of Dictionary (see BreakerSim)
var boss: Dictionary = {}        ## empty = no boss
var ball_speed: float = 420.0    ## reference px/s
var drop_rate: float = 0.10
var seed_value: int = 1

func rows() -> int:
	return kinds.size()

func is_boss() -> bool:
	return not boss.is_empty()

func count_destroyable() -> int:
	var n := 0
	for row in kinds:
		for ch in row:
			if ch != "." and ch != "#":
				n += 1
	return n

func label() -> String:
	return "%d-%d" % [sector + 1, number]
