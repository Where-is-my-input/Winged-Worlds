class_name WimiNetTexts
extends RefCounted
## wimi_net's user-facing texts in other languages, ready for
## WimiNetConfig.texts: the keys of WimiNetConfig.DEFAULT_TEXTS, each with the
## same placeholders in the same order. A game uses a table as it is, or with
## its own words over a few keys:
##
##   config.texts = WimiNetTexts.PT_BR.duplicate()
##   config.texts = WimiNetTexts.PT_BR.merged({"session_full": "A mesa está cheia."}, true)
##
## (The tables are constants, so read-only: copy one before changing a key in
## place.) A game written in English needs none of this: DEFAULT_TEXTS is
## English and goes through tr(), so a translation catalog can take it from
## there instead.

## Brazilian Portuguese.
const PT_BR := {
	# Steam service.
	"steam_not_started": "A Steam não foi iniciada.",
	"steam_plugin_missing": "O plugin da Steam não está instalado.",
	"steam_plugin_failed": "O plugin da Steam não carregou.",
	"steam_old_editor_dll": "O plugin não carregou: a steam_api64.dll deste Godot (ao lado do editor, %s) deve ser mais antiga que a do plugin. Copie addons/godotsteam/win64/steam_api64.dll por cima dela, ou use o Godot de godotengine.org.",
	"steam_not_running": "A Steam não está aberta.",
	"steam_needs_update": "A Steam precisa ser atualizada.",
	"steam_wont_start": "A Steam não quis iniciar.",
	"steam_not_logged_in": "Sem login na Steam.",
	"steam_off_disabled": "A Steam está desligada neste jogo.",
	"steam_off_opted_out": "A Steam está desligada nesta execução (--no-steam).",
	"steam_off_server": "A Steam fica desligada em servidor dedicado.",
	"steam_off_tests": "A Steam fica desligada nos testes.",
	"steam_off_headless": "A Steam fica desligada sem janela.",
	"steam_lobby_failed": "A Steam não criou o lobby (erro %d).",
	"steam_enter_failed": "A Steam não deixou entrar (%d).",
	"enter_gone": "Essa sessão não existe mais.",
	"enter_not_allowed": "Essa sessão não está aberta para você.",
	"enter_full": "Essa sessão está cheia.",
	"enter_banned": "Você foi banido dessa sessão.",
	"enter_limited": "Sua conta Steam ainda não pode entrar em sessões.",
	"enter_blocked_you": "Alguém nessa sessão bloqueou você.",
	"enter_you_blocked": "Você bloqueou alguém nessa sessão.",
	"enter_rate_limited": "A Steam pediu para esperar um pouco e tentar de novo.",
	# Lobbies.
	"lobby_wrong_game": "Essa sessão não é deste jogo.",
	"lobby_wrong_version": "Essa sessão é de outra versão do jogo.",
	"wrong_protocol": "Essa sessão é de outra versão do jogo.",
	"lobby_closed": "Essa sessão terminou.",
	"lobby_someone": "Alguém",
	"lobby_friend": "amigo",
	# Session.
	"default_player_name": "Jogador %d",
	"leave_first": "Saia da sessão atual primeiro.",
	"cant_host_port": "Não foi possível hospedar na porta %d (%s).",
	"cant_reach": "Não foi possível alcançar %s (%s).",
	"enter_address": "Digite o endereço do host.",
	"status_opening_lobby": "Abrindo um lobby na Steam...",
	"status_joining_lobby": "Entrando no lobby da Steam...",
	"status_connecting_to": "Conectando a %s...",
	"status_the_host": "o host",
	"status_hosting_lan": "Os outros entram pelo seu IP, porta %d (libere-a no firewall se preciso).",
	"status_hosting_steam": "Convide amigos pelo botão de convite ou pela lista de amigos da Steam.",
	"status_connected": "Conectado a %s.",
	"status_invite_while_hosting": "Convite recebido, mas você está hospedando: saia da sua sessão para entrar em outra.",
	"steam_no_lobby_answer": "A Steam não respondeu: nenhum lobby foi criado. Tente de novo.",
	"steam_no_join_answer": "A Steam não respondeu. Tente de novo.",
	"host_no_answer": "O host não respondeu.",
	"steam_host_no_answer": "O host não respondeu.",
	"steam_no_host_peer": "A Steam não abriu a conexão da sessão.",
	"steam_no_client_peer": "A Steam não conectou a essa sessão.",
	"steam_host_missing": "O host dessa sessão não está lá.",
	"you_left": "Você saiu da sessão.",
	"left_for_other": "Você saiu para entrar em outra sessão.",
	"host_ended": "O host encerrou a sessão.",
	"connection_lost": "A conexão com o host caiu.",
	"host_closed_connection": "O host fechou a conexão.",
	"connection_failed": "A conexão falhou.",
	"cant_connect": "Não foi possível conectar.",
	"unreadable_reply": "O host mandou algo ilegível.",
	"host_refused": "O host recusou você.",
	"request_unreadable": "O pedido de entrada estava ilegível.",
	"session_full": "A sessão está cheia.",
	"steam_no_identity": "A Steam não soube dizer quem você é.",
	"not_in_lobby": "Você não está no lobby Steam desta sessão.",
	"banned": "Você foi banido das sessões deste host.",
	"snapshot_corrupt": "O estado do host chegou corrompido.",
	"describe_connecting": "Conectando...",
	"describe_offline": "Fora de sessão",
	"describe_hosting": "Hospedando · %s · %d/%d jogadores",
	"describe_guest": "Na sessão de %s · %s · %d jogadores",
	"describe_lan": "rede local (porta %d)",
	"describe_steam_public": "Steam, pública",
	"describe_steam_friends": "Steam, só amigos",
	"describe_steam": "Steam",
	"describe_custom": "personalizada",
	"describe_lan_guest": "rede local",
}
