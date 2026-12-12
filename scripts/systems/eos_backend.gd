extends RefCounted
## EOS wrapper, loaded lazily by Net so a missing/broken addon never breaks the project.
## Device-ID login (no Epic account needed) + EOSMultiplayerPeer creation.
## Join code = host's ProductUserId string.

signal finished(ok: bool)

const CONFIG_PATH := "res://eos_config.cfg"
const SOCKET_ID := "LastStop"
const MAX_USER_CREATE := 2

static var _inited := false

var last_error := ""
var _logged_in := false
var _name := "Player"
var _user_creates := 0


func init_platform() -> bool:
	if _inited:
		return true
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) != OK:
		last_error = "missing " + CONFIG_PATH
		return false

	var init_options := EOSInitializeOptions.new()
	init_options.product_name = str(cfg.get_value("eos", "product_name", "LastStop"))
	init_options.product_version = str(cfg.get_value("eos", "product_version", "1.0.0"))
	var rc: EOS.Result = EOS.initialize(init_options)
	if rc != EOS.Success:
		last_error = "initialize: " + EOS.result_to_string(rc)
		return false

	EOS.set_logging_callback(_log)
	EOS.set_log_level(EOS.LC_ALL_CATEGORIES, EOS.LOG_Info)

	var opts := EOSPlatform_Options.new()
	opts.product_id = str(cfg.get_value("eos", "product_id", ""))
	opts.sandbox_id = str(cfg.get_value("eos", "sandbox_id", ""))
	opts.deployment_id = str(cfg.get_value("eos", "deployment_id", ""))
	opts.client_credentials = EOSPlatform_ClientCredentials.new()
	opts.client_credentials.client_id = str(cfg.get_value("eos", "client_id", ""))
	opts.client_credentials.client_secret = str(cfg.get_value("eos", "client_secret", ""))
	var prc: EOS.Result = EOSPlatform.platform_create(opts)
	if prc != EOS.Success:
		last_error = "platform_create: " + EOS.result_to_string(prc)
		return false
	_inited = true
	return true


func tick() -> void:
	EOSPlatform.tick()


## Async: emits `finished(ok)`. Always deferred so the caller can `await` safely.
func login(display_name: String) -> void:
	if _logged_in:
		finished.emit.call_deferred(true)
		return
	_name = display_name.strip_edges().left(32)
	if _name.is_empty():
		_name = "Player"
	_user_creates = 0
	EOSConnect.create_device_id(OS.get_name(), _on_device_created)


func _on_device_created(_result) -> void:
	# Success or "already exists" are both fine; a real problem shows up at login.
	_do_login()


func _do_login() -> void:
	var cred := EOSConnect_Credentials.new()
	cred.type = EOS.ECT_DEVICEID_ACCESS_TOKEN
	var info := EOSConnect_UserLoginInfo.new()
	info.display_name = _name
	EOSConnect.login(cred, info, _on_login)


func _on_login(data) -> void:
	if data.result_code == EOS.Success:
		_logged_in = true
		# Deferred: GD-EOS calls this callback BEFORE emitting EOSConnect.on_login,
		# which is what sets EOSMultiplayerPeer's local user id.
		finished.emit.call_deferred(true)
		return
	var token = data.continuance_token
	if token != null and str(token) != "" and _user_creates < MAX_USER_CREATE:
		_user_creates += 1
		EOSConnect.create_user(token, _on_user_created)  # first run on this device
		return
	last_error = "login: " + EOS.result_to_string(data.result_code)
	finished.emit(false)


func _on_user_created(data) -> void:
	if data.result_code != EOS.Success:
		last_error = "create_user: " + EOS.result_to_string(data.result_code)
		finished.emit(false)
		return
	_do_login()


func make_host_peer() -> MultiplayerPeer:
	var peer := EOSMultiplayerPeer.new()
	if peer.create_server(SOCKET_ID) != OK:
		last_error = "create_server failed"
		return null
	peer.set_auto_accept_connection_requests(true)
	return peer


func make_client_peer(code: String) -> MultiplayerPeer:
	var host_id := EOSProductUserId.from_string(code.strip_edges())
	if host_id == null or not host_id.is_valid():
		last_error = "bad host code"
		return null
	var peer := EOSMultiplayerPeer.new()
	if peer.create_client(SOCKET_ID, host_id) != OK:
		last_error = "create_client failed"
		return null
	return peer


func local_id_string() -> String:
	return str(EOSMultiplayerPeer.get_local_user_id())


static func _log(category: String, message: String, level: EOS.LogLevel) -> void:
	print("[EOS %s] %s" % [category, message])
