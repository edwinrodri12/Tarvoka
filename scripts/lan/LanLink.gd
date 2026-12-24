extends RefCounted

# Whole dictionaries over one TCP connection. Each frame is: bytes that
# follow, size once unpacked, packed data. Never carries objects.
const HEAD := 8
const MOST_IN := 1 << 21
var _peer: StreamPeerTCP
var _input := PackedByteArray()
var _output := PackedByteArray()
var _limit := MOST_IN # What the other side may send, unpacked.
var broken := false
var _prompt := false # Small orders leave at once, not grouped.

func _init(peer: StreamPeerTCP, limit: int = MOST_IN) -> void:
	_peer = peer
	_limit = limit

func open() -> bool:
	return not broken and _peer.get_status() == StreamPeerTCP.STATUS_CONNECTED

func send(message: Dictionary) -> void:
	var raw := var_to_bytes(message)
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var head := PackedByteArray()
	head.resize(HEAD)
	head.encode_u32(0,packed.size())
	head.encode_u32(4,raw.size())
	_output.append_array(head)
	_output.append_array(packed)

# Moves bytes both ways and returns the complete messages received.
func poll() -> Array:
	var messages: Array = []
	if broken:
		return messages
	if _peer.poll() != OK:
		broken = true
		return messages
	var status := _peer.get_status()
	if status == StreamPeerTCP.STATUS_CONNECTING:
		return messages
	if status != StreamPeerTCP.STATUS_CONNECTED:
		broken = true
		return messages
	if not _prompt:
		_prompt = true
		_peer.set_no_delay(true)
	var waiting := _peer.get_available_bytes()
	if waiting > 0:
		var packet := _peer.get_data(mini(waiting,_limit+HEAD))
		if packet[0] != OK:
			broken = true
			return messages
		_input.append_array(packet[1])
	while _input.size() >= HEAD:
		var size := _input.decode_u32(0)
		var unpacked := _input.decode_u32(4)
		if size <= 0 or unpacked <= 0 or size > _limit+1024 or unpacked > _limit:
			broken = true
			break
		if _input.size() < HEAD+size:
			break
		var raw := _input.slice(HEAD,HEAD+size).decompress(unpacked,FileAccess.COMPRESSION_ZSTD)
		_input = _input.slice(HEAD+size)
		var message: Variant = bytes_to_var(raw) if raw.size() == unpacked else null
		if not message is Dictionary:
			broken = true
			break
		messages.append(message)
	# Last: whoever has just left cannot be written to, but said goodbye.
	if not _output.is_empty() and not broken:
		var sent := _peer.put_partial_data(_output)
		if sent[0] != OK:
			broken = true
			return messages
		_output = _output.slice(int(sent[1]))
	return messages

func close() -> void:
	broken = true
	_peer.disconnect_from_host()