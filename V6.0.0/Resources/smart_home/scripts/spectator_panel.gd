extends CanvasLayer
## The panels over your view: what Claude is doing, what goes on in the house, and buttons to meddle with it.

const Navigation := preload("res://scripts/navigation.gd")
const PALE := Color("e9eef3")
const GREY := Color("98a5b3")
const GREEN := Color("4cc2a8")
const AMBER := Color("f0b34a")
const RED := Color("ff7d6e")
const MOST_ROWS := 60
const MOST_EVENTS := 40
const SPEEDS := {"1×": 1.0, "5×": 5.0, "20×": 20.0}
const KEYS := "WASD fly, Q and E down and up, right mouse look\nClick to use, drag to move, wheel to turn\nF walk through the house, Tab hide panels"

var home: Node3D
var spectator: Node3D

var _left: Control
var _dot: Panel
var _connection: Label
var _clock: Label
var _air: Label
var _time: HSlider
var _choosing_time := false
var _weather := {}      # weather -> its button
var _speeds := {}       # speed -> its button
var _graphics := {}     # quality -> its button
var _commands: VBoxContainer
var _events: VBoxContainer
var _running := {}      # command id -> its row
var _hint: Label
var _crosshair: Label


func _ready() -> void:
	var screen := Control.new()
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.theme = _make_theme()
	add_child(screen)
	_left = _panel(screen, 0.0, 268)
	_build_controls(_left)
	_build_monitor(_panel(screen, 1.0, 372))
	_hint = _text(screen, "", 14, PALE)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.position.y -= 18
	_hint.add_theme_constant_override("outline_size", 6)
	_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	_crosshair = _text(screen, "+", 22, Color(1, 1, 1, 0.8))
	_crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	home.command_started.connect(_on_command_started)
	home.command_finished.connect(_on_command_finished)
	home.happened.connect(_on_happened)
	if home.link:
		home.link.connection_changed.connect(_show_connection)
	_show_connection(home.link != null and home.link.connected)


# ---------- building blocks ----------
func _make_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 13
	theme.set_color("font_color", "Label", PALE)
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		var color := GREEN.darkened(0.35) if "pressed" in state else Color(1, 1, 1, 0.16 if state == "hover" else 0.08)
		theme.set_stylebox(state, "Button", _box(color, 6, 5))
	theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	theme.set_constant("separation", "VBoxContainer", 6)
	theme.set_constant("h_separation", "GridContainer", 6)
	theme.set_constant("v_separation", "GridContainer", 6)
	return theme


func _box(color: Color, radius: int, margin: int) -> StyleBoxFlat:
	var look := StyleBoxFlat.new()
	look.bg_color = color
	look.set_corner_radius_all(radius)
	look.set_content_margin_all(margin)
	return look


## A panel along the left (0) or right (1) edge of the window.
func _panel(screen: Control, side: float, width: float) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(Color(0.06, 0.08, 0.11, 0.84), 12, 14))
	panel.anchor_left = side
	panel.anchor_right = side
	panel.anchor_bottom = side  # the right one fills the height, the left one is as tall as it needs to be
	panel.offset_left = 14.0 if side == 0.0 else -14.0 - width
	panel.offset_right = 14.0 + width if side == 0.0 else -14.0
	panel.offset_top = 14.0
	panel.offset_bottom = -14.0 * side
	screen.add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	return column


func _text(parent: Control, text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if parent:
		parent.add_child(label)
	return label


func _heading(parent: Control, text: String) -> void:
	var gap := Control.new()
	gap.custom_minimum_size.y = 2
	parent.add_child(gap)
	_text(parent, text, 12, GREY)


func _circle(parent: Control, color: Color) -> Panel:
	var dot := Panel.new()
	dot.custom_minimum_size = Vector2(9, 9)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.add_theme_stylebox_override("panel", _box(color, 5, 0))
	parent.add_child(dot)
	return dot


## A grid of buttons. `titles` maps what to hand to `pressed` to what the button says.
func _buttons(parent: Control, columns: int, titles: Dictionary, pressed: Callable) -> Dictionary:
	var grid := GridContainer.new()
	grid.columns = columns
	parent.add_child(grid)
	var made := {}
	for what: Variant in titles:
		var button := Button.new()
		button.text = titles[what]
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(pressed.bind(what))
		grid.add_child(button)
		made[what] = button
	return made


func _scroll(parent: Control, share: float) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = share
	scroll.focus_mode = Control.FOCUS_NONE
	parent.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	return rows


# ---------- meddling ----------
func _build_controls(column: VBoxContainer) -> void:
	_text(column, "Home", 16, PALE)
	var line := HBoxContainer.new()
	column.add_child(line)
	_dot = _circle(line, GREY)
	_connection = _text(line, "", 13, GREY)
	_clock = _text(column, "", 30, PALE)
	_air = _text(column, "", 13, GREY)
	_time = HSlider.new()
	_time.max_value = 24.0
	_time.step = 0.25
	_time.focus_mode = Control.FOCUS_NONE
	_time.drag_started.connect(func() -> void: _choosing_time = true)
	_time.drag_ended.connect(func(_changed: bool) -> void:
		_choosing_time = false
		set_time(_time.value))
	column.add_child(_time)
	var speeds := {}
	for title: String in SPEEDS:
		speeds[SPEEDS[title]] = title
	_speeds = _buttons(column, 3, speeds, set_speed)
	_heading(column, "Weather")
	var weathers := {}
	for weather: String in home.outdoors.WEATHERS:
		weathers[weather] = weather.capitalize()
	_weather = _buttons(column, 3, weathers, func(weather: String) -> void: home.outdoors.set_weather(weather))
	_buttons(column, 1, {"local": "Local weather"}, func(_which: String) -> void: home.outdoors.leave_weather_alone())
	_heading(column, "Add")
	_buttons(column, 3, {"person": "Person", "dog": "Dog", "cat": "Cat"}, _add_guest)
	_buttons(column, 4, {"ball": "Ball", "bone": "Bone", "sock": "Sock", "parcel": "Parcel"}, _add_thing)
	_heading(column, "Make something happen")
	_buttons(column, 2, home.trouble.KINDS, home.trouble.start)
	_heading(column, "Window graphics (cameras stay sharp)")
	_graphics = _buttons(column, 2, {"low": "Low", "high": "High"}, spectator.set_quality)
	_heading(column, KEYS)
	for button: Button in _weather.values() + _speeds.values() + _graphics.values():
		button.toggle_mode = true


func set_time(hour: float) -> void:
	home.outdoors.set_hour(minf(hour, 23.99))


## Let time pass faster, in more but not much bigger steps, so nothing jumps through walls.
func set_speed(times: float) -> void:
	Engine.time_scale = times
	Engine.physics_ticks_per_second = int(60 * clampf(times / 2.0, 1.0, 6.0))
	Engine.max_physics_steps_per_frame = int(8 * clampf(times / 2.0, 1.0, 6.0))


func _add_guest(kind: String) -> void:
	var who := Navigation.PERSON if kind == "person" else Navigation.ROBOT
	home.welcome(kind, "Guest" if kind == "person" else kind.capitalize(), home.navigation.closest(spectator.focus(), who))


func _add_thing(kind: String) -> void:
	home.drop(kind, spectator.focus() + Vector3(0, 0.5, 0))


# ---------- watching ----------
func _build_monitor(column: VBoxContainer) -> void:
	_text(column, "What Claude does", 16, PALE)
	_commands = _scroll(column, 3.0)
	_heading(column, "What happens in the house")
	_events = _scroll(column, 1.0)


func connection_text() -> String:
	return _connection.text


func log_rows() -> Array[Node]:
	return _commands.get_children().filter(func(row: Node) -> bool: return not row.is_queued_for_deletion())


func _show_connection(connected: bool) -> void:
	_connection.text = "Claude is connected" if connected else "Waiting for Claude"
	_dot.get_theme_stylebox("panel").bg_color = GREEN if connected else GREY


func _on_command_started(id: String, action: String, args: Dictionary) -> void:
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", _box(Color(1, 1, 1, 0.05), 8, 8))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 3)
	row.add_child(column)
	var line := HBoxContainer.new()
	column.add_child(line)
	row.set_meta("dot", _circle(line, AMBER))
	_text(line, action.replace("_", " "), 14, PALE).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.set_meta("took", _text(line, "", 12, GREY))
	if args:
		_wrapped(column, _in_short(args), GREY)
	row.set_meta("column", column)
	_running[id] = row
	_add_row(_commands, row, MOST_ROWS)


func _on_command_finished(id: String, answer: Dictionary, milliseconds: int) -> void:
	var row: Control = _running.get(id)
	_running.erase(id)
	if not is_instance_valid(row):
		return
	row.get_meta("dot").get_theme_stylebox("panel").bg_color = GREEN if answer.ok else RED
	row.get_meta("took").text = "%.1f s" % (milliseconds / 1000.0)
	if not answer.ok:
		_wrapped(row.get_meta("column"), answer.error, RED)
	elif not answer.has("picture"):
		var outcome := _wrapped(row.get_meta("column"), _in_short(answer.result), GREEN.darkened(0.1))
		outcome.max_lines_visible = 2
		outcome.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	else:
		var small: Image = answer.picture.duplicate()
		small.resize(512, 288, Image.INTERPOLATE_BILINEAR)
		var frame := TextureRect.new()
		frame.texture = ImageTexture.create_from_image(small)
		frame.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
		frame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		frame.custom_minimum_size.y = 180
		row.get_meta("column").add_child(frame)
	_keep_up(_commands)


func _on_happened(event: String, data: Dictionary, alert: bool) -> void:
	var details := data.values().filter(func(value: Variant) -> bool: return value is String).map(func(value: String) -> String: return value.replace("_", " "))
	var row := _text(null, "%s  %s%s" % [home.time_text().right(8), event.replace("_", " "), ": " + ", ".join(details) if details else ""],
		12, AMBER if alert else GREY)
	_add_row(_events, row, MOST_EVENTS)


func _wrapped(parent: Control, text: String, color: Color) -> Label:
	var label := _text(parent, text, 12, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


## Data as a person would jot it down.
func _in_short(data: Variant) -> String:
	if data is Array:
		return ", ".join(data.map(_in_short))
	if data is Dictionary:
		return ", ".join(data.keys().map(func(key: String) -> String: return "%s: %s" % [key.replace("_", " "), _in_short(data[key])]))
	return str(data).replace("_", " ")


func _add_row(rows: VBoxContainer, row: Control, most: int) -> void:
	rows.add_child(row)
	while rows.get_child_count() > most:
		rows.get_child(0).free()
	_keep_up(rows)


## Scroll to the newest row, once it has found its size.
func _keep_up(rows: VBoxContainer) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(rows):
		rows.get_parent().scroll_vertical = 1000000


func _process(_delta: float) -> void:
	_left.get_parent().visible = not spectator.walking
	_crosshair.visible = spectator.walking
	_hint.text = spectator.hand.hint()
	if spectator.walking and not _hint.text:
		_hint.text = "WASD walk, Shift hurry, click to use, hold to carry, F to fly again"
	var time: String = home.time_text()
	_clock.text = time.substr(11, 5)
	_air.text = "%s, %d° outside" % [time.left(10), roundi(home.outdoors.temperature())]
	if home.climate:
		_air.text += ", %d° in the hall" % roundi(home.climate.temperature("hall"))
	if not _choosing_time:
		_time.set_value_no_signal(home.outdoors.hour())
	for weather: String in _weather:
		_weather[weather].set_pressed_no_signal(home.outdoors.weather == weather)
	for name: String in _graphics:
		_graphics[name].set_pressed_no_signal(spectator.quality == name)
	for speed: float in _speeds:
		_speeds[speed].set_pressed_no_signal(Engine.time_scale == speed)
