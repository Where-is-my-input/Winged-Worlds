extends SceneTree
## The line between two games: WimiLagProxy with one of its PROFILES.
## `-- <profile> <host port> <own port> <file that ends it>`


func _initialize() -> void:
	go()


func go() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var proxy := WimiLagProxy.new()
	print(proxy.start(args[2].to_int(), args[1].to_int(), WimiLagProxy.PROFILES[args[0]]))
	while not FileAccess.file_exists(args[3]):
		await create_timer(0.3).timeout
	proxy.stop()
	quit()
