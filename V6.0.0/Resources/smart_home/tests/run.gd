extends Node
## Runs every test_* function in this folder's test_* scripts, each against a house of its own.
## Faster than real time:  godot --headless --fixed-fps 60 --path simulation res://tests/run.tscn -- [names...]
## Give the start of names, such as test_doors or test_doors.test_lock, to run only those.
## A test during which any script has an error fails too.

const Ear := preload("res://tests/ear.gd")


func _ready() -> void:
	var ear := Ear.new()
	OS.add_logger(ear)
	var wanted := OS.get_cmdline_user_args()
	var failed := 0
	for file in DirAccess.get_files_at("res://tests"):
		if not file.begins_with("test_") or not file.ends_with(".gd"):
			continue
		if not Array(wanted).any(func(part: String) -> bool: return part.begins_with(file.get_basename())) and wanted:
			continue
		var script: GDScript = load("res://tests/" + file)
		if script == null or not script.can_instantiate():
			print("FAIL ", file, " doesn't load")
			failed += 1
			continue
		for method in script.get_script_method_list():
			var title := "%s.%s" % [file.get_basename(), method.name]
			if not method.name.begins_with("test_") or not _is_wanted(title, wanted):
				continue
			var test: Node = script.new()
			add_child(test)
			await test.prepare()
			var started := Time.get_ticks_msec()
			await test.call(method.name)
			var took := Time.get_ticks_msec() - started
			var problems: Array[String] = test.problems
			Engine.time_scale = 1.0
			test.queue_free()
			await get_tree().process_frame
			await get_tree().process_frame
			problems.append_array(ear.errors())
			for problem in problems:
				print("      ", problem)
			print("%s %s (%d ms)" % ["FAIL" if problems else "ok  ", title, took])
			failed += 1 if problems else 0
	OS.remove_logger(ear)
	print("DONE, %d failed" % failed)
	get_tree().quit(1 if failed else 0)


func _is_wanted(title: String, wanted: PackedStringArray) -> bool:
	for part in wanted:
		if title.begins_with(part):
			return true
	return wanted.is_empty()
