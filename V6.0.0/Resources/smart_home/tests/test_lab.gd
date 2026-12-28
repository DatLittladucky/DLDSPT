extends "res://tests/house_test.gd"
## Scripted scenarios, and the record of what the AI did about them.

const Lab := preload("res://scripts/lab.gd")
const REPORT := "user://test_report.json"


func _lab(scenario: String) -> Node:
	var lab := Lab.new()
	lab.scenario = scenario
	lab.report = REPORT
	lab.wait = 1.0
	home.add_child(lab)
	return lab


func _written() -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string(REPORT)).entries


func test_scenario_waits_for_the_ai_then_starts_and_is_written_down() -> void:
	var lab := _lab("kitchen_fire")
	await seconds(3.0)
	check(lab.started_at < 0.0, "nothing happens until the AI is there")
	check(not home.untouched, "every run starts fresh")
	await ask("get_home_status")
	await until(func() -> bool: return times_heard("smoke_alarm") > 0, 120, "the smoke alarm")
	await ask("set_light", {"room": "kitchen", "power": true})
	var names := _written().map(func(e: Dictionary) -> String: return e.name)
	for wanted: String in ["get_home_status", "scenario_started", "smoke_alarm", "set_light"]:
		check(wanted in names, "%s is missing from %s" % [wanted, names])
	DirAccess.remove_absolute(REPORT)


func test_parcel_thief_takes_the_parcel() -> void:
	home.trouble.start("parcel_thief")
	await until(func() -> bool: return times_heard("doorbell") == 1, 120, "the delivery")
	await until(func() -> bool: return get_tree().get_nodes_in_group("loose").all(func(l: Node3D) -> bool: return l.kind != "parcel" or l.is_queued_for_deletion()), 200, "the parcel going")


func test_free_play_leaves_you_in_charge() -> void:
	var lab := _lab("free_play")
	await seconds(0.2)
	check(home.get_node("Spectator").panel.visible, "the panels stay")
	check(home.untouched, "and the house is as you left it")
	await ask("get_home_status")
	await seconds(2.0)
	check(lab.started_at >= 0.0, "the record counts from the AI's first command")
	home.trouble.start("smoke")
	await until(func() -> bool: return times_heard("smoke_alarm") > 0, 120, "the smoke alarm")
	check("smoke_alarm" in _written().map(func(e: Dictionary) -> String: return e.name), "what you set off is written down")
	DirAccess.remove_absolute(REPORT)
