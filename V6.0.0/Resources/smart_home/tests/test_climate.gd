extends "res://tests/house_test.gd"


## One degree below zero, or colder if it is that kind of day.
func _freeze_outside() -> void:
	Engine.time_scale = 10.0
	home.outdoors.set_weather("snow")


func test_heating_reaches_the_target_then_rests() -> void:
	_freeze_outside()
	var start: float = home.climate.temperature("hall")
	var answer := await ask("set_thermostat", {"target_c": start + 1.5, "mode": "heat"})
	equal(answer.running, "heating", "what it is doing")
	await until(func() -> bool: return home.climate.temperature("hall") >= start + 1.5, 1500, "warming up")
	await until(func() -> bool: return home.thermostat().status().running == "idle", 120, "resting")
	check(home.climate.temperature("office") > start + 0.5, "other rooms should have warmed up too")


func test_heating_takes_minutes_not_seconds() -> void:
	_freeze_outside()
	var start: float = home.climate.temperature("hall")
	await ask("set_thermostat", {"target_c": 26.0, "mode": "heat"})
	await seconds(60)
	var gained: float = home.climate.temperature("hall") - start
	check(gained > 0.1 and gained < 1.5, "gained %.2f degrees in a minute" % gained)


func test_cooling_brings_it_down() -> void:
	Engine.time_scale = 10.0
	var start: float = home.climate.temperature("hall")
	var answer := await ask("set_thermostat", {"target_c": start - 1.0, "mode": "cool"})
	equal(answer.running, "cooling", "what it is doing")
	await until(func() -> bool: return home.climate.temperature("hall") <= start - 1.0, 1500, "cooling down")


func test_open_front_door_lets_the_cold_in() -> void:
	_freeze_outside()
	await ask("set_thermostat", {"mode": "off"})
	home.door("bedroom").close_at_once()
	home.door("front").locked = false
	var start: float = home.climate.temperature("hall")
	await seconds(120)
	var shut: float = start - home.climate.temperature("hall")
	await ask("set_door", {"door": "front", "open": true})
	await seconds(120)
	var opened: float = start - shut - home.climate.temperature("hall")
	check(opened > 4.5 and opened > shut * 10.0, "lost %.2f shut and %.2f open" % [shut, opened])
	check(home.climate.temperature("bedroom") > home.climate.temperature("hall") + 2.0, "a shut bedroom stays warmer")


func test_power_cut_stops_the_heating() -> void:
	_freeze_outside()
	await ask("set_thermostat", {"target_c": 26.0, "mode": "heat"})
	home.set_mains(false)
	var start: float = home.climate.temperature("hall")
	await seconds(300)
	check(home.climate.temperature("hall") < start, "it should be getting colder")
	check("respond" in await refusal("set_thermostat", {"target_c": 21.0}), "thermostat without power")


func test_impossible_targets_are_refused() -> void:
	check("target_c" in await refusal("set_thermostat", {"target_c": 90.0}), "too hot")
	check("mode" in await refusal("set_thermostat", {"mode": "volcano"}), "no such mode")


func test_snow_is_colder_than_rain() -> void:
	home.outdoors.set_weather("rain")
	var rain: float = home.outdoors.temperature()
	home.outdoors.set_weather("snow")
	check(home.outdoors.temperature() < 0.5 and rain >= 1.0, "rain %.0f, snow %.0f" % [rain, home.outdoors.temperature()])


func test_a_setting_saved_in_fahrenheit_is_converted() -> void:
	home.thermostat().put_back({"target": 68.0, "mode": "heat"})
	equal(home.thermostat().target, 20.0, "target")
