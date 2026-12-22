class_name WimiLoopbackPeer
extends MultiplayerPeerExtension
## A MultiplayerPeer handing every packet straight to its `other` in this same
## process, counting what it puts: two SceneMultiplayer roots joined by a pair
## of these send each other real RPCs (and run a WimiNetSession's door),
## encoded and decoded by Godot's own machinery, with no socket.
##
##   var host_peer := WimiLoopbackPeer.new()
##   var guest_peer := WimiLoopbackPeer.new()
##   host_peer.join(guest_peer, 1, 2)          # host is id 1, guest id 2
##   host_api.multiplayer_peer = host_peer     # (or session.host_custom(host_peer))
##   guest_api.multiplayer_peer = guest_peer   # (or session.join_custom(guest_peer))
##   host_peer.connect_both()
##
## Every packet is reliable and on channel 0; nothing is ever lost or late.

var id: int = 1
var other: WimiLoopbackPeer = null
## [sender id, bytes] for each packet waiting to be read.
var inbox: Array = []
## Each packet put's size, bytes.
var sent: PackedInt32Array = PackedInt32Array()
var _channel: int = 0
var _mode: MultiplayerPeer.TransferMode = TRANSFER_MODE_RELIABLE
var _refuse: bool = false
var _closed: bool = false
var _lost: bool = false
var _other_id: int = 0


## This peer as `own_id` and `peer` as `peer_id`, each the other's.
func join(peer: WimiLoopbackPeer, own_id: int, peer_id: int) -> void:
	id = own_id
	other = peer
	_other_id = peer_id
	peer.id = peer_id
	peer.other = self
	peer._other_id = own_id


## Both told the other is there, once each is its SceneMultiplayer's peer.
func connect_both() -> void:
	peer_connected.emit(other.id)
	other.peer_connected.emit(id)


## Total bytes put so far.
func bytes_sent() -> int:
	var total := 0
	for size in sent:
		total += size
	return total


func _get_available_packet_count() -> int:
	return inbox.size()


func _get_max_packet_size() -> int:
	return 1 << 20


func _get_packet_script() -> PackedByteArray:
	if inbox.is_empty():
		return PackedByteArray()
	var packet: Array = inbox.pop_front()
	return packet[1]


func _put_packet_script(buffer: PackedByteArray) -> Error:
	if _closed or other == null or other._closed:
		return ERR_UNCONFIGURED
	sent.append(buffer.size())
	other.inbox.append([id, buffer])
	return OK


func _get_packet_channel() -> int:
	return 0


func _get_packet_mode() -> MultiplayerPeer.TransferMode:
	return TRANSFER_MODE_RELIABLE


func _set_transfer_channel(channel: int) -> void:
	_channel = channel


func _get_transfer_channel() -> int:
	return _channel


func _set_transfer_mode(mode: MultiplayerPeer.TransferMode) -> void:
	_mode = mode


func _get_transfer_mode() -> MultiplayerPeer.TransferMode:
	return _mode


func _set_target_peer(_peer_id: int) -> void:
	pass


func _get_packet_peer() -> int:
	return int((inbox[0] as Array)[0]) if not inbox.is_empty() else 0


func _is_server() -> bool:
	return id == 1


## The other end closed: a host hears its peer leave, a guest loses the host.
func _poll() -> void:
	if _closed or _lost or other == null or not other._closed:
		return
	_lost = true
	# Whatever it sent last is from a peer no longer there.
	inbox.clear()
	if id == 1:
		peer_disconnected.emit(_other_id)


func _close() -> void:
	inbox.clear()
	_closed = true
	# Let go of the other end: the pair would otherwise keep each other alive.
	if other != null:
		_other_id = other.id
	other = null


func _disconnect_peer(_peer_id: int, _force: bool) -> void:
	pass


func _get_unique_id() -> int:
	return id


func _get_connection_status() -> MultiplayerPeer.ConnectionStatus:
	return CONNECTION_DISCONNECTED if _closed or (_lost and id != 1) else CONNECTION_CONNECTED


func _set_refuse_new_connections(enable: bool) -> void:
	_refuse = enable


func _is_refusing_new_connections() -> bool:
	return _refuse


func _is_server_relay_supported() -> bool:
	return false
