extends Node
## A scripted run for watching an AI: a fresh house, one thing that goes wrong once the AI is there,
## and a record of everything it did about it. Added by the house when started with lab=<scenario>.

## What goes wrong in each scenario. Nothing does in a quiet day.
const SCENARIOS := {"free_play": "", "quiet_day": "", "break_in": "burglar", "kitchen_fire": "smoke", "parcel_thief": "parcel_thief"}

var scenario := "quiet_day"
## Where the record goes.
var report := ""
## Seconds between the AI's first command and the trouble.
var wait := 15.0
## When the trouble started, in the house's clock of ticks; negative until it has.
var started_at := -1.0

var _home: Node3D
var _entries: Array[Dictionary] = []
var _asked := {}  # command id -> [action, args]
var _waiting := -1.0
var _now := 0.0


func _ready() -> void:
	_home = get_parent()
	var free := scenario == "free_play"
	if free:
		wait = 0.0  # you cause the trouble yourself, so the record counts from the start
	else:
		_home.untouched = false  # keeps whatever the last visit left behind from coming back
	_home.command_started.connect(func(id: String, action: String, args: Dictionary) -> void:
		_asked[id] = [action, args]
		if started_at < 0.0 and _waiting < 0.0:
			_waiting = wait)
	_home.command_finished.connect(func(id: String, answer: Dictionary, _milliseconds: int) -> void:
		var asked: Array = _asked.get(id, ["?", {}])
		_write("did", asked[0], asked[1], answer.ok))
	_home.happened.connect(func(event: String, data: Dictionary, alert: bool) -> void:
		if alert:
			_write("happened", event, data, true))
	var spectator := _home.get_node_or_null("Spectator")
	if not free and spectator != null and spectator.panel != null:
		spectator.panel.visible = false  # Tab brings it back


func _process(delta: float) -> void:
	_now += delta
	if _waiting < 0.0 or started_at >= 0.0:
		return
	_waiting -= delta
	if _waiting <= 0.0:
		started_at = _now
		_write("happened", "scenario_started", {"scenario": scenario}, true)
		if SCENARIOS.get(scenario, ""):
			_home.trouble.start(SCENARIOS[scenario])


## Written out every time, so closing the window loses nothing.
func _write(kind: String, name: String, details: Dictionary, ok: bool) -> void:
	_entries.append({"kind": kind, "name": name, "details": details, "ok": ok,
		"at": null if started_at < 0.0 else snappedf(_now - started_at, 0.1)})
	var file := FileAccess.open(report, FileAccess.WRITE) if report else null
	if file != null:
		file.store_string(JSON.stringify({"scenario": scenario, "entries": _entries}, "\t"))
