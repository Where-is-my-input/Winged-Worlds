extends WimiTestCase
## Shared helpers for the session suites (not a suite itself): sessions in
## their own branches, each with its own SceneMultiplayer as two game
## instances would have, free localhost ports, and a clean-up that closes
## every socket.

var _branches: Array[Node] = []


func after_each() -> void:
	for branch in _branches:
		var net := branch.get_node_or_null("Net") as WimiNetSession
		if net != null:
			net.leave_session()
	await frames(2)
	for branch in _branches:
		if is_instance_valid(branch):
			var path := branch.get_path()
			branch.free()
			tree.set_multiplayer(null, path)
	_branches.clear()
	WimiFakeSteam.reset_world()
	await frames(1)


## A config for tests: short timeouts so failures come quickly.
func make_config(protocol: int = 7) -> WimiNetConfig:
	var config := WimiNetConfig.new()
	config.game_tag = "WimiNetTest"
	config.protocol_version = protocol
	config.max_players = 4
	config.enet_connect_timeout = 3.0
	config.steam_member_wait = 0.5
	config.refusal_linger = 0.3
	return config


## A WimiNetSession named "Net" in its own branch `label` (so RPC paths match
## between sides), with its own SceneMultiplayer. `prepare` runs on it before
## it enters the tree (set config, fake Steam, hooks there).
func make_side(label: String, config: WimiNetConfig = null, prepare: Callable = Callable(),
		script: GDScript = null) -> WimiNetSession:
	var branch := Node.new()
	branch.name = label
	tree.root.add_child(branch)
	tree.set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	var net: WimiNetSession = script.new() if script != null else WimiNetSession.new()
	net.name = "Net"
	net.config = config if config != null else make_config()
	net.fallback_name = label
	if prepare.is_valid():
		prepare.call(net)
	branch.add_child(net)
	_branches.append(branch)
	return net


## A localhost UDP port nothing in this process is bound to right now.
func free_port() -> int:
	var base := 20000 + int((OS.get_process_id() * 131 + (Time.get_ticks_usec() >> 3)) % 30000)
	for i in 300:
		var port := base + i
		var udp := PacketPeerUDP.new()
		var ok := udp.bind(port, "127.0.0.1") == OK
		udp.close()
		if ok:
			return port
	return base


## Host and guest in session over localhost ENet, the guest on the roster.
func connected_pair(host_config: WimiNetConfig = null, guest_config: WimiNetConfig = null,
		host_prepare: Callable = Callable(), guest_prepare: Callable = Callable()) -> Array[WimiNetSession]:
	var port := free_port()
	var host := make_side("PairHost", host_config, host_prepare)
	host.host_lan(port, "127.0.0.1")
	check(host.is_host(), "the host is hosting")
	var guest := make_side("PairGuest", guest_config, guest_prepare)
	guest.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return guest.is_guest() and guest.players.size() == 2), "the guest is in")
	check(await wait_until(func() -> bool: return host.players.size() == 2), "the host has the guest")
	var out: Array[WimiNetSession] = [host, guest]
	return out


## Records every emission of `sig` (its arguments as an Array).
func record(sig: Signal) -> Array:
	var count := 0
	for s: Dictionary in sig.get_object().get_signal_list():
		if s["name"] == sig.get_name():
			count = (s["args"] as Array).size()
	var seen: Array = []
	sig.connect(func(a: Variant = null, b: Variant = null, c: Variant = null, d: Variant = null) -> void:
		seen.append([a, b, c, d].slice(0, count)))
	return seen
