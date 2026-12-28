extends Logger
## Hears every error. Godot prints them and carries on, so a test could go wrong without anybody noticing.

var _heard: Array[String] = []
var _one_at_a_time := Mutex.new()


func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _notify: bool, error_type: int, _traces: Array[ScriptBacktrace]) -> void:
	if error_type == ERROR_TYPE_WARNING:
		return
	_one_at_a_time.lock()
	_heard.append("%s (%s:%d)" % [rationale if rationale else code, file, line])
	_one_at_a_time.unlock()


## The errors since you last asked.
func errors() -> Array[String]:
	_one_at_a_time.lock()
	var all := _heard
	_heard = []
	_one_at_a_time.unlock()
	return all
