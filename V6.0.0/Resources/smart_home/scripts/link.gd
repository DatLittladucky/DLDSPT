extends Node
## Keeps a WebSocket open to the Python bridge: takes commands in, sends answers, pictures and events out.

const PROTOCOL := 1
const RETRY_SECONDS := 1.0
const BIGGEST_MESSAGE := 16 * 1024 * 1024
const MOST_UNSENT := 500

signal connection_changed(connected: bool)

var connected := false
var _home: Node
var _url := "ws://127.0.0.1:%s" % (OS.get_environment("CNS_HOME_PORT") if OS.has_environment("CNS_HOME_PORT") else "8765")
var _socket: WebSocketPeer
var _retry_in := 0.0
var _said_hello := false
var _unsent: Array[Dictionary] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_home = get_parent()
	_home.happened.connect(_on_happened)


func _process(delta: float) -> void:
	if _socket == null:
		_retry_in -= delta
		if _retry_in <= 0.0:
			_retry_in = RETRY_SECONDS
			_connect()
		return
	_socket.poll()
	match _socket.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			if not _said_hello:
				_said_hello = true
				_send({"type": "hello", "protocol": PROTOCOL, "untouched": _home.untouched})
			while _socket != null and _socket.get_available_packet_count() > 0:
				var packet := _socket.get_packet()
				if _socket.was_string_packet():
					_receive(packet.get_string_from_utf8())
		WebSocketPeer.STATE_CLOSED:
			_socket = null
			if connected:
				connected = false
				connection_changed.emit(false)


func _connect() -> void:
	_socket = WebSocketPeer.new()
	_socket.inbound_buffer_size = BIGGEST_MESSAGE
	_socket.outbound_buffer_size = BIGGEST_MESSAGE
	_said_hello = false
	if _socket.connect_to_url(_url) != OK:
		_socket = null


func _send(message: Dictionary) -> void:
	if _socket != null and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_socket.send_text(JSON.stringify(message))


func _receive(text: String) -> void:
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return
	var message: Dictionary = json.data
	if message.get("type") == "welcome":
		if message.get("restore") is Dictionary:
			_home.restore(message.restore)
		connected = true
		connection_changed.emit(true)
		for event in _unsent:
			_send(event)
		_unsent.clear()
	elif message.has("action"):
		_run(message)


## Runs alongside any other commands: each one answers when it is done.
func _run(message: Dictionary) -> void:
	var asked_by := _socket
	var answer: Dictionary = await _home.execute(message)
	if _socket != asked_by:
		return  # the connection this came from is gone, and so is whoever was waiting
	var jpeg: PackedByteArray = answer.get("jpeg", PackedByteArray())
	answer.erase("jpeg")
	answer.id = message.get("id")
	if jpeg.is_empty():
		answer.type = "result"
		_send(answer)
	else:
		# Picture: 4-byte big-endian header length, JSON header, then the JPEG itself.
		var header := JSON.stringify(answer).to_utf8_buffer()
		var size := StreamPeerBuffer.new()
		size.big_endian = true
		size.put_u32(header.size())
		_socket.send(size.data_array + header + jpeg, WebSocketPeer.WRITE_MODE_BINARY)


func _on_happened(event: String, data: Dictionary, alert: bool) -> void:
	var message := {"type": "event", "event": event, "data": data, "alert": alert, "time": _home.time_text()}
	if connected:
		_send(message)
	else:
		_unsent.append(message)
		if _unsent.size() > MOST_UNSENT:
			_unsent.pop_front()


## Hand over what should still be there the next time the house opens.
## Returns whether anybody was there to take it.
func save(state: Dictionary) -> bool:
	if connected:
		_send({"type": "state", "state": state})
	return connected
