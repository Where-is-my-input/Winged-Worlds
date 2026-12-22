class_name WimiShiftedIdPeer
extends MultiplayerPeerExtension
## A client MultiplayerPeer that reports another unique id than the one its
## host knows it by, for tests: it wraps a real client peer (ENet, a
## WimiLoopbackPeer, a WimiFakeSteam one) and passes every packet through
## untouched, but get_unique_id() answers `reported_id`. The host still sees
## the wrapped peer's own id and files the player under it.
##
## That is what Steam did in Understand's 2026-12-03 playtest: the joiner's own
## multiplayer.get_unique_id() was not the id the host had filed it under, so a
## game that trusted it found no avatar or role of its own. A WimiNetSession
## guest is told its id in the host's welcome (my_id()); a game asks my_id(),
## never multiplayer.get_unique_id().
##
##   var inner := ENetMultiplayerPeer.new()
##   inner.create_client("127.0.0.1", port)
##   guest.join_custom(WimiShiftedIdPeer.new(inner, inner.get_unique_id() + 1000))
##
## WimiFakeSteam.shift_ids makes its Steam client peers these.

var inner: MultiplayerPeer = null
var reported_id: int = 0


func _init(wrapped: MultiplayerPeer = null, fake_id: int = 0) -> void:
	inner = wrapped
	reported_id = fake_id
	if inner != null:
		inner.peer_connected.connect(func(id: int) -> void: peer_connected.emit(id))
		inner.peer_disconnected.connect(func(id: int) -> void: peer_disconnected.emit(id))


func _get_unique_id() -> int:
	return reported_id


func _is_server() -> bool:
	return false


func _poll() -> void:
	inner.poll()


func _close() -> void:
	inner.close()


func _disconnect_peer(peer_id: int, force: bool) -> void:
	inner.disconnect_peer(peer_id, force)


func _get_connection_status() -> MultiplayerPeer.ConnectionStatus:
	return inner.get_connection_status()


func _get_available_packet_count() -> int:
	return inner.get_available_packet_count()


func _get_max_packet_size() -> int:
	return 1 << 24


func _get_packet_script() -> PackedByteArray:
	return inner.get_packet()


func _put_packet_script(buffer: PackedByteArray) -> Error:
	return inner.put_packet(buffer)


func _get_packet_peer() -> int:
	return inner.get_packet_peer()


func _get_packet_channel() -> int:
	return inner.get_packet_channel()


func _get_packet_mode() -> MultiplayerPeer.TransferMode:
	return inner.get_packet_mode()


func _set_target_peer(peer_id: int) -> void:
	inner.set_target_peer(peer_id)


func _set_transfer_channel(channel: int) -> void:
	inner.transfer_channel = channel


func _get_transfer_channel() -> int:
	return inner.transfer_channel


func _set_transfer_mode(mode: MultiplayerPeer.TransferMode) -> void:
	inner.transfer_mode = mode


func _get_transfer_mode() -> MultiplayerPeer.TransferMode:
	return inner.transfer_mode


func _set_refuse_new_connections(enable: bool) -> void:
	inner.refuse_new_connections = enable


func _is_refusing_new_connections() -> bool:
	return inner.refuse_new_connections


func _is_server_relay_supported() -> bool:
	return inner.is_server_relay_supported()
