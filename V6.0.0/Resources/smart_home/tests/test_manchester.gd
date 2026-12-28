extends "res://tests/house_test.gd"
## The house stands in Manchester, England, and everything outside it behaves that way.

const Manchester := preload("res://scripts/manchester.gd")


func _at(text: String) -> float:
	return Time.get_unix_time_from_datetime_string(text)


func test_clock_is_uk_time() -> void:
	for moment: Array in [["2026-01-15T12:00:00", 0], ["2026-07-15T12:00:00", 1], ["2026-03-29T00:59:59", 0], ["2026-03-29T01:00:00", 1],
			["2026-10-25T00:59:59", 1], ["2026-10-25T01:00:00", 0], ["2027-03-28T01:00:00", 1]]:
		equal(Manchester.hours_from_utc(_at(moment[0])), moment[1], "hours from UTC at " + moment[0])
	var expected: float = Time.get_unix_time_from_system()
	expected += Manchester.hours_from_utc(expected) * 3600.0
	check(absf(home.outdoors.now - expected) < 60.0,  # loading takes a while on a busy machine
		"the house says %s" % home.time_text())


## According to the almanac, to within a few minutes.
func test_sun_rises_and_sets_on_time() -> void:
	for day: Array in [["2026-12-28", "08:25", "15:57"], ["2026-06-21", "04:40", "21:41"], ["2026-03-20", "06:14", "18:22"], ["2026-09-22", "06:56", "19:11"]]:
		var times: Array = Manchester.sunrise_and_sunset(_at(day[0] + "T12:00:00"))
		for i in 2:
			var off: float = absf(times[i] - _at(day[0] + "T" + day[i + 1] + ":00")) / 60.0
			check(off <= 5.0, "%s on %s is %.0f minutes off" % [["sunrise", "sunset"][i], day[0], off])


func test_sun_goes_by_the_south() -> void:
	home.outdoors.now = _at("2026-12-28T09:30:00")
	check(home.outdoors.sun().x > 0.4, "in the east in the morning: %s" % home.outdoors.sun())
	home.outdoors.now = _at("2026-12-28T12:10:00")
	check(home.outdoors.sun().z > 0.9 and absf(home.outdoors.sun().x) < 0.05, "in the south at noon: %s" % home.outdoors.sun())
	check(absf(rad_to_deg(asin(home.outdoors.sun().y)) - 13.3) < 1.0, "and very low in winter: %.1f" % rad_to_deg(asin(home.outdoors.sun().y)))
	home.outdoors.now = _at("2026-12-28T15:00:00")
	check(home.outdoors.sun().x < -0.5, "in the west in the afternoon: %s" % home.outdoors.sun())


func test_light_is_golden_around_sunset_and_not_at_noon() -> void:
	home.outdoors.set_weather("clear")
	home.outdoors.set("_grey", 0.0)
	for moment: Array in [["2026-12-28T12:10:00", 0.72, 1.0], ["2026-12-28T15:35:00", 0.0, 0.5], ["2026-06-21T13:00:00", 0.85, 1.0], ["2026-06-21T21:15:00", 0.0, 0.5]]:
		home.outdoors.now = _at(moment[0])
		home.outdoors.call("_repaint")
		var light: Color = home.outdoors.get("_sun").light_color
		check(light.b / light.r >= moment[1] and light.b / light.r <= moment[2], "sunlight at %s is %s" % [moment[0], light])


func test_summers_are_mild_and_winters_cold() -> void:
	home.outdoors.set_weather("clear")
	var sum := {"2026-07": 0.0, "2026-01": 0.0}
	for month: String in sum:
		for day in range(1, 29):
			home.outdoors.now = _at("%s-%02dT15:00:00" % [month, day])
			sum[month] += home.outdoors.temperature() / 28.0
	check(absf(sum["2026-07"] - 21.0) < 1.5, "July afternoons are %.1f degrees" % sum["2026-07"])
	check(absf(sum["2026-01"] - 7.0) < 1.5, "January afternoons are %.1f degrees" % sum["2026-01"])


func test_trees_know_what_month_it_is() -> void:
	for day: Array in [["2026-12-28", 0.0, 0.0], ["2027-02-15", 0.0, 0.0], ["2026-04-01", 0.0, 0.4], ["2026-05-25", 0.8, 1.0], ["2026-07-15", 1.0, 1.0], ["2026-10-20", 0.3, 0.9], ["2026-12-01", 0.0, 0.1]]:
		var leaves: float = Manchester.leaves(_at(day[0] + "T12:00:00"))
		check(leaves >= day[1] and leaves <= day[2], "%.0f %% of the leaves on %s" % [leaves * 100, day[0]])
	equal(Manchester.turned(_at("2026-07-15T12:00:00")), 0.0, "how much has turned by July")
	check(Manchester.turned(_at("2026-10-30T12:00:00")) > 0.6, "green trees at the end of October")


func test_weather_is_what_you_would_expect() -> void:
	for month in range(1, 13):
		for hour in 24:
			var odds: Dictionary = Manchester.odds(_at("2026-%02d-10T%02d:00:00" % [month, hour]))
			check(odds.rain >= 20.0 and odds.cloudy > odds.clear, "not grey and drizzly enough in month %d" % month)
			check(odds.has("snow") == false or month in [12, 1, 2], "snow in month %d" % month)
			check(odds.clear > 0.0, "it always clears up again")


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
	equal(status.location, "Manchester, UK", "location")
	check(status.outdoors.sunset.begins_with("15:5") and status.outdoors.sunrise.begins_with("08:2"), "sun: %s" % status.outdoors)
