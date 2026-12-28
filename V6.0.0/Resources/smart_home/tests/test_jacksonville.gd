extends "res://tests/house_test.gd"
## The house stands in Jacksonville, Florida, and everything outside it behaves that way.

const Jacksonville := preload("res://scripts/jacksonville.gd")


func _at(text: String) -> float:
	return Time.get_unix_time_from_datetime_string(text)


func test_clock_is_eastern_time() -> void:
	for moment: Array in [["2026-01-15T12:00:00", -5], ["2026-07-15T12:00:00", -4], ["2026-03-08T06:59:59", -5], ["2026-03-08T07:00:00", -4],
			["2026-11-01T05:59:59", -4], ["2026-11-01T06:00:00", -5], ["2027-03-14T07:00:00", -4]]:
		equal(Jacksonville.hours_from_utc(_at(moment[0])), moment[1], "hours from UTC at " + moment[0])
	var expected: float = Time.get_unix_time_from_system()
	expected += Jacksonville.hours_from_utc(expected) * 3600.0
	check(absf(home.outdoors.now - expected) < 60.0,  # loading takes a while on a busy machine
		"the house says %s" % home.time_text())


## According to the almanac, to within a few minutes.
func test_sun_rises_and_sets_on_time() -> void:
	for day: Array in [["2026-12-28", "07:21", "17:33"], ["2026-06-21", "06:25", "20:31"], ["2026-03-20", "07:30", "19:38"], ["2026-09-22", "07:12", "19:21"]]:
		var times: Array = Jacksonville.sunrise_and_sunset(_at(day[0] + "T12:00:00"))
		for i in 2:
			var off: float = absf(times[i] - _at(day[0] + "T" + day[i + 1] + ":00")) / 60.0
			check(off <= 5.0, "%s on %s is %.0f minutes off" % [["sunrise", "sunset"][i], day[0], off])


func test_sun_goes_by_the_south() -> void:
	home.outdoors.now = _at("2026-12-28T08:30:00")
	check(home.outdoors.sun().x > 0.5, "in the east in the morning: %s" % home.outdoors.sun())
	home.outdoors.now = _at("2026-12-28T12:28:00")
	check(home.outdoors.sun().z > 0.5 and absf(home.outdoors.sun().x) < 0.05, "in the south at noon: %s" % home.outdoors.sun())
	check(absf(rad_to_deg(asin(home.outdoors.sun().y)) - 36.4) < 1.0, "and not very high in winter: %.1f" % rad_to_deg(asin(home.outdoors.sun().y)))
	home.outdoors.now = _at("2026-12-28T17:00:00")
	check(home.outdoors.sun().x < -0.5, "in the west in the evening: %s" % home.outdoors.sun())


func test_summers_are_hot_and_winters_mild() -> void:
	home.outdoors.set_weather("clear")
	var sum := {"2026-07": 0.0, "2026-01": 0.0}
	for month: String in sum:
		for day in range(1, 29):
			home.outdoors.now = _at("%s-%02dT15:00:00" % [month, day])
			sum[month] += home.outdoors.temperature() / 28.0
	check(absf(sum["2026-07"] - 92.0) < 3.0, "July afternoons are %.0f degrees" % sum["2026-07"])
	check(absf(sum["2026-01"] - 65.0) < 4.0, "January afternoons are %.0f degrees" % sum["2026-01"])
	home.outdoors.now = _at("2026-01-10T05:00:00")
	var night: float = home.outdoors.temperature()
	home.outdoors.now = _at("2026-01-10T15:00:00")
	check(home.outdoors.temperature() > night + 12.0, "a winter night is %.0f, and the day %.0f" % [night, home.outdoors.temperature()])


func test_weather_is_what_you_would_expect() -> void:
	var storms := {"summer afternoon": 0.0, "winter afternoon": 0.0}
	for month in range(1, 13):
		for hour in 24:
			var odds: Dictionary = Jacksonville.odds(_at("2026-%02d-10T%02d:00:00" % [month, hour]))
			check(not odds.has("snow"), "snow by itself in month %d" % month)
			check(odds.clear > 0.0, "it always clears up again")
	storms["summer afternoon"] = Jacksonville.odds(_at("2026-07-10T16:00:00")).get("storm", 0.0)
	storms["winter afternoon"] = Jacksonville.odds(_at("2026-01-10T16:00:00")).get("storm", 0.0)
	check(storms["summer afternoon"] > 5.0 * storms["winter afternoon"], "storms: %s" % storms)


func test_weather_changes_by_itself_until_somebody_picks_it() -> void:
	home.outdoors.now = _at("2026-07-10T14:00:00")
	var seen := {}
	for i in 60:
		home.outdoors.wait_for_change(0.0)
		await get_tree().process_frame
		seen[home.outdoors.weather] = true
	check(seen.size() >= 3 and not seen.has("snow"), "seen: %s" % [seen.keys()])
	home.outdoors.set_weather("snow")
	home.outdoors.wait_for_change(0.0)
	await get_tree().process_frame
	equal(home.outdoors.weather, "snow", "what somebody picked")
	home.outdoors.leave_weather_alone()
	home.outdoors.wait_for_change(0.0)
	await get_tree().process_frame
	check(home.outdoors.weather != "snow", "it should have gone back to local weather")


func test_house_knows_where_it_is() -> void:
	home.outdoors.now = _at("2026-12-28T12:00:00")
	var status := await ask("get_home_status")
	equal(status.location, "Jacksonville, FL", "location")
	check(status.outdoors.sunset.begins_with("17:3") and status.outdoors.sunrise.begins_with("07:2"), "sun: %s" % status.outdoors)
