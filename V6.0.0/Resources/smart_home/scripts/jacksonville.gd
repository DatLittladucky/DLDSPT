extends RefCounted
## Where the house is, and what that means for its clock, sun and weather.
## Times are local, written as if local time were UTC, unless a function says otherwise.

const NAME := "Jacksonville, FL"
const LATITUDE := 30.33
const LONGITUDE := -81.66
## Usual highs and lows by month, in degrees Fahrenheit.
const HIGHS := [65, 69, 74, 80, 86, 90, 92, 91, 88, 81, 73, 67]
const LOWS := [43, 46, 51, 57, 65, 71, 74, 74, 71, 62, 51, 45]


## Eastern time, with daylight saving from the second Sunday in March to the first in November.
static func hours_from_utc(utc: float) -> int:
	var year: int = Time.get_datetime_dict_from_unix_time(int(utc)).year
	var summer := utc >= _sunday(year, 3, 2) + 7 * 3600 and utc < _sunday(year, 11, 1) + 6 * 3600
	return -4 if summer else -5


static func _sunday(year: int, month: int, which: int) -> float:
	var first := Time.get_unix_time_from_datetime_dict({"year": year, "month": month, "day": 1, "hour": 0, "minute": 0, "second": 0})
	var weekday: int = Time.get_datetime_dict_from_unix_time(first).weekday  # 0 is Sunday
	return first + ((7 - weekday) % 7 + 7 * (which - 1)) * 86400.0


## Declination in radians and the equation of time in minutes (NOAA's formulas).
static func _solar(utc: float) -> Vector2:
	var date := Time.get_datetime_dict_from_unix_time(int(utc))
	var day := int((utc - Time.get_unix_time_from_datetime_dict({"year": date.year, "month": 1, "day": 1, "hour": 0, "minute": 0, "second": 0})) / 86400.0)
	var g: float = TAU / 365.0 * (day + (date.hour - 12) / 24.0)
	var equation := 229.18 * (0.000075 + 0.001868 * cos(g) - 0.032077 * sin(g) - 0.014615 * cos(2 * g) - 0.040849 * sin(2 * g))
	var decline := 0.006918 - 0.399912 * cos(g) + 0.070257 * sin(g) - 0.006758 * cos(2 * g) + 0.000907 * sin(2 * g) - 0.002697 * cos(3 * g) + 0.00148 * sin(3 * g)
	return Vector2(decline, equation)


static func _utc(local: float) -> float:
	return local - hours_from_utc(local + 5 * 3600.0) * 3600.0


## The direction of the sun: +X is east, +Y up and +Z south.
static func sun(local: float) -> Vector3:
	var utc := _utc(local)
	var solar := _solar(utc)
	var minutes := fposmod(utc, 86400.0) / 60.0 + solar.y + 4.0 * LONGITUDE
	var turn := deg_to_rad(fposmod(minutes, 1440.0) / 4.0 - 180.0)
	var lat := deg_to_rad(LATITUDE)
	var east := -cos(solar.x) * sin(turn)
	var north := sin(solar.x) * cos(lat) - cos(solar.x) * cos(turn) * sin(lat)
	var up := sin(solar.x) * sin(lat) + cos(solar.x) * cos(lat) * cos(turn)
	return Vector3(east, up, -north)


static func sunrise_and_sunset(local: float) -> Array:
	var midnight := local - fposmod(local, 86400.0)
	var noonish := _utc(midnight + 43200.0)
	var solar := _solar(noonish)
	var noon := 720.0 - 4.0 * LONGITUDE - solar.y + 60.0 * hours_from_utc(noonish)
	var lat := deg_to_rad(LATITUDE)
	var half := 4.0 * rad_to_deg(acos(cos(deg_to_rad(90.833)) / (cos(lat) * cos(solar.x)) - tan(lat) * tan(solar.x)))
	return [midnight + (noon - half) * 60.0, midnight + (noon + half) * 60.0]


## A number for this time of year, between the monthly values.
static func _through_the_year(months: Array, local: float) -> float:
	var date := Time.get_datetime_dict_from_unix_time(int(local))
	var place: float = date.month - 1 + (date.day - 15) / 30.0
	var month := floori(place)
	return lerpf(months[posmod(month, 12)], months[posmod(month + 1, 12)], place - month)


## Coolest around sunrise, warmest mid-afternoon, in clear weather.
static func temperature(local: float) -> float:
	var high := _through_the_year(HIGHS, local)
	var low := _through_the_year(LOWS, local)
	var hour := fposmod(local, 86400.0) / 3600.0
	var warmth: float
	if hour >= 6.0 and hour < 15.0:
		warmth = 0.5 - 0.5 * cos((hour - 6.0) / 9.0 * PI)
	else:
		warmth = 0.5 + 0.5 * cos(fposmod(hour - 15.0, 24.0) / 15.0 * PI)
	return lerpf(low, high, warmth)


## How likely each kind of weather is. Summer afternoons bring thunderstorms, winter mornings fog. It never snows.
static func odds(local: float) -> Dictionary:
	var month: int = Time.get_datetime_dict_from_unix_time(int(local)).month
	var hour := fposmod(local, 86400.0) / 3600.0
	var summer := month >= 6 and month <= 9
	var odds := {"clear": 55.0, "cloudy": 30.0, "rain": 8.0, "storm": 1.0}
	if summer and hour >= 13.0 and hour < 20.0:
		odds = {"clear": 30.0, "cloudy": 30.0, "rain": 15.0, "storm": 25.0}
	if (month >= 11 or month <= 3) and hour >= 3.0 and hour < 9.0:
		odds.fog = 15.0
	return odds
