extends RefCounted
# Development-only loopback transport. One newline-delimited JSON request
# per connection. Not HTTP/TLS; never bind this prototype to a public IP.
const Gateway = preload("res://scripts/online/LocalMatchGatewayV1.gd")
const MAX_PEERS := 8
const DEADLINE_MS := 5000
const MAX_REPLY_BYTES := 262144
var _server := TCPServer.new()
var _gateway = null
var _peers: Array = []

func start(gateway, port: int) -> bool:
    if _server.is_listening() or gateway == null or port < 1024 or port > 65535:
        return false
    if _server.listen(port, "127.0.0.1") != OK:
        return false
    _gateway = gateway
    return true

func stop() -> void:
    for entry in _peers:
        entry["peer"].disconnect_from_host()
    _peers.clear()
    _server.stop()
    _gateway = null

func tick() -> void:
    if not _server.is_listening():
        return
    var now := Time.get_ticks_msec()
    # Bound work per tick even if local processes repeatedly connect.
    for i in range(MAX_PEERS):
        if not _server.is_connection_available():
            break
        var peer := _server.take_connection()
        if peer == null:
            break
        if _peers.size() >= MAX_PEERS:
            peer.disconnect_from_host()
            continue
        _peers.append({"peer":peer,"input":PackedByteArray(),"output":PackedByteArray(),
            "offset":0,"deadline":now+DEADLINE_MS})
    for i in range(_peers.size()-1,-1,-1):
        if not _advance(_peers[i],now):
            _peers[i]["peer"].disconnect_from_host()
            _peers.remove_at(i)

func _advance(entry: Dictionary, now: int) -> bool:
    var peer: StreamPeerTCP = entry["peer"]
    if peer.poll() != OK or peer.get_status() != StreamPeerTCP.STATUS_CONNECTED or now >= entry["deadline"]:
        return false
    var output: PackedByteArray = entry["output"]
    if output.is_empty():
        var available := peer.get_available_bytes()
        if available <= 0:
            return true
        var input: PackedByteArray = entry["input"]
        if available > Gateway.MAX_REQUEST_BYTES + 1 - input.size():
            return false
        var packet := peer.get_data(available)
        if packet[0] != OK:
            return false
        input.append_array(packet[1])
        entry["input"] = input
        var newline := input.find(10)
        if newline < 0:
            return true
        if newline != input.size()-1:
            return false
        var raw := input.slice(0,newline).get_string_from_utf8()
        # Reject invalid UTF-8 instead of silently normalizing it.
        if raw.to_utf8_buffer() != input.slice(0,newline):
            return false
        var reply: Dictionary = _gateway.request(raw)
        output = (JSON.stringify(reply, "", true) + "\n").to_utf8_buffer()
        if output.size() > MAX_REPLY_BYTES:
            return false
        entry["output"] = output
    var offset: int = entry["offset"]
    var written := peer.put_partial_data(output.slice(offset))
    if written[0] != OK:
        return false
    entry["offset"] = offset + int(written[1])
    # Do not close before the entire reply is accepted by the socket.
    return entry["offset"] < output.size()
