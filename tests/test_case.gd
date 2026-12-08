class_name TestCase
extends RefCounted
## Minimal assertion helper base class for the headless test runner.

var failures: Array[String] = []
var assertions: int = 0
var current: String = ""

func ok(cond: bool, msg: String = "") -> void:
	assertions += 1
	if not cond:
		failures.append("%s: %s" % [current, msg])

func eq(a: Variant, b: Variant, msg: String = "") -> void:
	assertions += 1
	if a != b:
		failures.append("%s: %s (got %s, expected %s)" % [current, msg, str(a), str(b)])

func near(a: float, b: float, eps: float, msg: String = "") -> void:
	assertions += 1
	if absf(a - b) > eps:
		failures.append("%s: %s (got %f, expected %f +-%f)" % [current, msg, a, b, eps])

func fail(msg: String) -> void:
	assertions += 1
	failures.append("%s: %s" % [current, msg])
